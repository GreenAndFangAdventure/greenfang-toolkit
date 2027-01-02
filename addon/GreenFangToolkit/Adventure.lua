-- Adventure (GF-002-B, spec docs/spec/GF-002_adventure-tickets_v1.0.md):
-- adventure tickets (a leader looking for people) and worker tickets (a
-- player waiting to be found), matching, applications, invitations,
-- admission, waitlist and refill. Synced on its own ledger prefix GFTKA
-- (0.11.x never registers it: nothing reaches them, nothing breaks).
--
-- Records (R-9.1): everyone writes only their own part.
--   T  (author = leader)  the leader's adventure tickets and decisions
--   W  (author = worker)  the worker's one worker ticket
--   A  (author = worker)  the worker's actions on tickets (apply, withdraw, accept/refuse an invitation)
-- Adventure.view() replays every event of a ticket in a fixed order (server
-- time, then GUID byte order, then event kind), so the result never depends
-- on the order the records arrived in (R-9.1).

local _, ns = ...
local str = ns.str

local Adv = {}
ns.Adventure = Adv

Adv.PREFIX = "GFTKA"
Adv.VERSION = 1
Adv.MAX_TICKETS = 20           -- R-9.4, per leader
Adv.OFFLINE_CLOSE = 15 * 60    -- R-4.7 / R-4.8
Adv.KEEP_CLOSED = 86400        -- R-4.9 / R-9.4
Adv.WORKER_TTL = 86400         -- R-5.3
Adv.MAX_SLOTS = 5              -- R-16.1 (0.13.0: 1-5 slots on tickets and worker tickets)
Adv.SLACK = 1800               -- R-16.6: a slot without a length is its start +-30 minutes
Adv.UNFINISHED_AFTER = 86400   -- R-16.17: formed, no 完成: ends 24 h after the slot
Adv.LOG_DAYS, Adv.LOG_MAX = 30, 50 -- R-16.19
Adv.AUTO_BEFORE, Adv.AUTO_NO_LENGTH = 3600, 4 * 3600 -- R-16.24: from 60 min before; no length = 4 h
Adv.AUTO_SHARE = 0.6 -- R-16.22: 60% of the set size, rounded up, at least 2
Adv.FINAL_DUE = 3600 -- R-17.2: ❗ for the leader when the earliest slot is this close and nothing is finalized
Adv.KEEP_EXPIRED = 86400 -- R-17.5 / R-17.10: 過期 tickets and closed worker tickets stay 1 day
Adv.MAX_QUESTS = 5             -- R-4.1
Adv.NOTE_MAX = 40              -- R-4.4 / R-10.2
Adv.REMIND = { 3600, 900 }     -- R-7.1
Adv.FUTURE_DAYS = 14           -- R-4.2
Adv.ROLES = { "t", "h", "d" }
Adv.TAGS = { quest = 1, farm = 2, slow = 4, fast = 8, voice = 16 } -- R-4.4

local function S() return ns.Share end
local function b36(n) return S().b36(n) end
local function unb36(s) return S().unb36(s) end
local function now() return S().serverNow() end
local esc = function(v) return ns.Ledger.esc(v) end
local unesc = function(v) return ns.Ledger.unesc(v) end
-- GF-013: tell the background event record (Events.lua) after my writes. Never
-- changes what happens here; a failure there is swallowed.
local function events(fn, ...)
    local E = ns.Events
    if E and type(E[fn]) == "function" then pcall(E[fn], ...) end
end

---------------------------------------------------------------------------
-- Encoding (pure)
---------------------------------------------------------------------------

local NUM = { ver = true, cr = true, s = true, e = true, rt = true, rh = true, rd = true, sz = true, tg = true,
    sa = true, mc = true, at = true, ex = true, lv = true, ap = true, ed = true, -- ed: GF-002-G, last edit
    -- GF-002-H: fx finalized slot id, fa finalized at, fm formed at, su my slot choice changed at.
    fx = true, fa = true, fm = true, su = true,
    -- GF-002-H v1.1a: dt auto completion detected at (R-16.24), qc my quest log count (R-16.29).
    dt = true, qc = true,
    -- GF-002-I (R-17.3, R-17.7): fp party seen together (leader T / member A), fb stepped
    -- back from 成團 at, bk stepped back from 成行 at, ff kept 成團 (the step back from 成行).
    fp = true, fb = true, bk = true, ff = true,
    -- GF-016-T (upload-api v1.6 §3.11 item 3): rv = the ticket's revision, +1 each time the
    -- leader's ticket really changes; its log records carry the same number (one sequence).
    rv = true }

function Adv.encodeEntry(e)
    local keys = {}
    for k in pairs(e) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do
        local v = e[k]
        if v ~= nil and v ~= "" then
            if NUM[k] then
                if type(v) == "number" and v >= 0 then out[#out + 1] = k .. "=" .. b36(v) end
            else
                out[#out + 1] = k .. "=" .. esc(v)
            end
        end
    end
    return table.concat(out, ",")
end

-- GF-FIX-A (review 高-5, 中-13): numbers from someone else's entry are
-- checked here, so a broken or hostile entry can never size a loop or reach
-- date(): any number past NUM_MAX (2100-01-01, every time field is a server
-- time or a length) and any head count outside COUNT_MAX makes the whole
-- entry invalid (the record is refused, nothing is clamped).
Adv.NUM_MAX = 4102444800
Adv.COUNT_MAX = { rt = 40, rh = 40, rd = 40, sz = 40 }
Adv.SLOT_MAX_D = 7 * 86400     -- longest slot length (seconds) taken from an entry
-- GF-073-A: a head count I write, kept inside COUNT_MAX (0 .. 40, whole numbers):
-- one number past it would make every reader refuse my whole record (above).
-- nil stays nil (the reader's defaults 1 1 3 / 5, as before).
function Adv.cleanCount(n, k)
    n = tonumber(n)
    if not n then return nil end
    return math.max(0, math.min(Adv.COUNT_MAX[k] or 40, math.floor(n)))
end
function Adv.decodeEntry(s)
    local e = {}
    for field in str(s):gmatch("[^,]+") do
        local k, v = field:match("^(%w+)=(.*)$")
        if not k then return nil end
        if NUM[k] then
            local n = unb36(v)
            if not n or n > Adv.NUM_MAX then return nil end
            local cap = Adv.COUNT_MAX[k]
            if cap and n > cap then return nil end
            e[k] = n
        else
            e[k] = unesc(v)
        end
    end
    return e
end

function Adv.encodeList(list)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = Adv.encodeEntry(e) end
    return table.concat(out, "/")
end

function Adv.decodeList(s)
    local list = {}
    if str(s) == "" then return list end
    for part in str(s):gmatch("[^/]+") do
        local e = Adv.decodeEntry(part)
        if not e or not e.id then return nil end
        list[#list + 1] = e
    end
    return list
end

local function splitDots(s)
    local out = {}
    for x in str(s):gmatch("[^%.]+") do out[#out + 1] = x end
    return out
end
Adv.splitDots = splitDots

-- Slots "n" (now) or "s-e" pairs joined by "_" (base 36 server times).
function Adv.encodeSlots(slots)
    local out = {}
    for _, sl in ipairs(slots or {}) do
        if sl.now then out[#out + 1] = "n" else out[#out + 1] = b36(sl.s) .. "-" .. b36(sl.e) end
    end
    return table.concat(out, "_")
end
function Adv.decodeSlots(s)
    local out = {}
    for part in str(s):gmatch("[^_]+") do
        if part == "n" then out[#out + 1] = { now = true }
        else
            local a, b = part:match("^([0-9a-z]+)%-([0-9a-z]+)$")
            a, b = a and unb36(a), b and unb36(b)
            -- GF-FIX-A (review 中-13): never past Adv.NUM_MAX.
            if a and b and b > a and b <= Adv.NUM_MAX then out[#out + 1] = { s = a, e = b } end
        end
    end
    return out
end

-- GF-002-H (R-16.1 - R-16.4): numbered slots "1-<s>-<d>-<a>_2n-<s>--" : id 1-5,
-- "n" = 現在 (s = when it was set), d = the length in seconds or empty (none),
-- a = when the slot was added by an edit (signups older than that do not count).
-- New fields (ts on tickets, sv on worker tickets): 0.12.x ignores them and
-- reads tm / s / e and sl, which keep the main slot (Adv.legacyTime).
function Adv.encodeTimes(slots)
    local out = {}
    for _, sl in ipairs(slots or {}) do
        out[#out + 1] = tostring(sl.id) .. (sl.now and "n" or "") .. "-" .. b36(sl.s or 0) .. "-"
            .. (sl.d and sl.d > 0 and b36(sl.d) or "") .. "-" .. (sl.a and b36(sl.a) or "")
    end
    return table.concat(out, "_")
end
local function sortSlots(list)
    table.sort(list, function(x, y)
        if x.now ~= y.now then return x.now == true end
        if (x.s or 0) ~= (y.s or 0) then return (x.s or 0) < (y.s or 0) end
        return x.id < y.id
    end)
    return list
end
Adv.sortSlots = sortSlots
function Adv.decodeTimes(s)
    local out, seen = {}, {}
    for part in str(s):gmatch("[^_]+") do
        local id, n, a, d, add = part:match("^([1-5])(n?)%-([0-9a-z]+)%-([0-9a-z]*)%-([0-9a-z]*)$")
        id = tonumber(id)
        -- GF-FIX-A (review 中-13): a slot whose start, length or edit time is
        -- past Adv.NUM_MAX (or a length over SLOT_MAX_D) is dropped.
        local sv, dv, av = unb36(a), d ~= "" and unb36(d) or nil, add ~= "" and unb36(add) or nil
        local sane = sv and sv <= Adv.NUM_MAX and (not dv or dv <= Adv.SLOT_MAX_D)
            and (not av or av <= Adv.NUM_MAX)
        if id and sane and not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, now = n == "n" or nil, s = sv, d = dv, a = av }
        end
    end
    return sortSlots(out)
end
-- Slot ids "13" <-> { 1, 3 } / set.
function Adv.encodeIds(ids)
    local list = {}
    for _, i in ipairs(ids or {}) do if tonumber(i) and i >= 1 and i <= 5 then list[#list + 1] = i end end
    table.sort(list)
    local out, last = {}, nil
    for _, i in ipairs(list) do if i ~= last then out[#out + 1] = tostring(i); last = i end end
    return table.concat(out)
end
function Adv.decodeIds(s)
    if s == nil or s == "" then return nil end
    local set = {}
    for c in tostring(s):gmatch("[1-5]") do set[tonumber(c)] = true end
    return set
end
-- Invited slots "a:13;b:2" (GF-002-H, R-16.5) and the members at 完成 "a:t;b:d".
function Adv.encodePairs(map)
    local keys = {}
    for k in pairs(map or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = k .. ":" .. map[k] end
    return table.concat(out, ";")
end
function Adv.decodePairs(s)
    local out = {}
    for part in str(s):gmatch("[^;]+") do
        local k, v = part:match("^([^:]+):(.*)$")
        if k then out[k] = v end
    end
    return out
end

-- A slot's window (R-16.6): with a length [s, s + d]; without one the start
-- +-30 minutes; 現在 without a length is "around now" while it lasts.
function Adv.window(sl, t)
    t = t or now()
    if sl.now and not sl.d then return t - Adv.SLACK, t + Adv.SLACK end
    if sl.e and not sl.d and sl.s then return sl.s, sl.e end -- 0.12.x shape { s, e }
    if sl.now and not sl.s then return t - Adv.SLACK, t + Adv.SLACK end
    if sl.d then return sl.s, sl.s + sl.d end
    return sl.s - Adv.SLACK, sl.s + Adv.SLACK
end
-- When the slot is over (for closing): nil = 現在 without a length (never by time).
function Adv.slotEnd(sl)
    if sl.now and not sl.d then return nil end
    if sl.d then return sl.s + sl.d end
    return sl.s + Adv.SLACK
end
-- R-16.24: auto completion is checked from 60 minutes before the slot to its end
-- (4 hours after the start without a length).
function Adv.autoWindow(sl)
    local s = sl.s or 0
    return s - Adv.AUTO_BEFORE, s + (sl.d or Adv.AUTO_NO_LENGTH)
end
-- R-16.22: how many accepted people (the leader counts) must be in the party.
function Adv.autoNeeded(v)
    local size = v.roles and ((v.roles.t or 0) + (v.roles.h or 0) + (v.roles.d or 0)) or (v.size or 5)
    return math.max(2, math.ceil(size * Adv.AUTO_SHARE - 1e-9))
end

-- Old (0.12.x) single time -> one slot.
function Adv.slotsFromLegacy(tm, s, e, cr)
    if (tm or "n") == "n" then
        local base = cr or s
        return { { id = 1, now = true, s = base, d = (e and base and e > base) and (e - base) or nil } }
    end
    if s then return { { id = 1, s = s, d = (e and e > s) and (e - s) or nil } } end
    return {}
end
-- GF-FIX-D (review 低-24): the day of a server time on the player's clock
-- (as the page shows it), not the UTC day (Taiwan: before 08:00 was the day before).
function Adv.localDay(t)
    local tn = ns.now()
    local skew = (ns.num((ns.call(GetServerTime))) or tn) - tn
    local okD, d = pcall(date, "*t", t - skew)
    if okD and type(d) == "table" and d.year and d.yday then return d.year * 1000 + d.yday end
    return math.floor(t / 86400)
end

-- The single time 0.12.x reads (tm / s / e) from the main slot.
function Adv.legacyTime(slots, fx, t)
    local main
    for _, sl in ipairs(slots) do if sl.id == fx then main = sl end end
    main = main or slots[1]
    if not main then return "n", nil, nil end
    if main.now then return "n", nil, main.d and (main.s + main.d) or nil end
    local tm = Adv.localDay(main.s) == Adv.localDay(t or now()) and "t" or "f"
    return tm, main.s, main.s + (main.d or 3600)
end

-- Decisions "a:k:t;a:p:t;a:i:t" (kick, approve, invite) <-> list.
function Adv.encodeDecisions(list)
    local out = {}
    for _, d in ipairs(list or {}) do out[#out + 1] = d.a .. ":" .. d.k .. ":" .. b36(d.t) end
    return table.concat(out, ";")
end
-- GF-056-A: withAdd = also the leader's "m" (團長加的, GF-054-A §5.8). Without it
-- the answer is what 0.16.66 reads (k / p / i only: an "m" is dropped, never
-- taken for an invitation), which the website upload keeps using.
function Adv.decodeDecisions(s, withAdd)
    local out = {}
    for part in str(s):gmatch("[^;]+") do
        local a, k, t = part:match("^([^:]+):(%a):([0-9a-z]+)$")
        t = t and unb36(t)
        if a and t and (k == "k" or k == "p" or k == "i" or (withAdd and k == "m")) then out[#out + 1] = { a = a, k = k, t = t } end
    end
    return out
end
-- GF-056-A (§5.8): the role of each person the leader added, "a:t;b:hb" (mr):
-- t / h / d, then "b" = 團長放在候補 (never refilled by itself). Anything else is dropped.
function Adv.decodeAddRoles(s)
    local out = {}
    for a, v in pairs(Adv.decodePairs(s)) do
        local r, b = tostring(v):match("^([thd])(b?)$")
        if r then out[a] = { role = r, bench = b == "b" or nil } end
    end
    return out
end
function Adv.encodeAddRoles(map)
    local out = {}
    for a, x in pairs(map or {}) do out[a] = x.role .. (x.bench and "b" or "") end
    local s = Adv.encodePairs(out)
    return s ~= "" and s or nil
end

-- Quest levels on a ticket (in-game only, not uploaded): "216:24;217:s" (s = scaling).
Adv.QUEST_SLACK = 3
function Adv.encodeQuestLevels(qs, log)
    if not log then return nil end
    local out = {}
    for _, q in ipairs(qs or {}) do
        local info = log[tonumber(q) or q]
        if info then
            if info.scaling then out[#out + 1] = tostring(q) .. ":s"
            elseif info.level and info.level > 0 then out[#out + 1] = tostring(q) .. ":" .. info.level end
        end
    end
    return #out > 0 and table.concat(out, ";") or nil
end
function Adv.decodeQuestLevels(s)
    if not s or s == "" then return nil end
    local out = {}
    for id, lv in tostring(s):gmatch("(%d+):([%ds]+)") do out[tonumber(id)] = lv == "s" and "s" or tonumber(lv) end
    return out
end

-- R-16.28 / R-16.29: quest names on a ticket or worker ticket, in-game only
-- (never uploaded; the site gets quest IDs): "216:name;217:name".
function Adv.encodeQuestNames(qs, log)
    if not log then return nil end
    local out = {}
    for _, q in ipairs(qs or {}) do
        local info = log[tonumber(q) or q]
        if info and info.title and info.title ~= "" then
            out[#out + 1] = tostring(q) .. ":" .. Adv.cleanNote(info.title):gsub("[;:]", " ")
        end
    end
    return #out > 0 and table.concat(out, ";") or nil
end
function Adv.decodeQuestNames(s)
    local out = {}
    for id, name in str(s):gmatch("(%d+):([^;]*)") do
        name = Adv.shownText(name) -- GF-FIX-D (review 中-3)
        if name ~= "" then out[tonumber(id)] = name end
    end
    return out
end

-- GF-002-J (R-17.20 / R-17.21): zone names on tickets (zn) and worker tickets (zs, qz):
-- in-game only, never uploaded; ";" joins a list (zone names never carry one).
function Adv.cleanZone(z)
    z = Adv.cleanNote(z):gsub(";", " ")
    return z ~= "" and z or nil
end
function Adv.encodeZones(list)
    local out, seen = {}, {}
    for _, z in ipairs(list or {}) do
        z = Adv.cleanZone(z)
        if z and not seen[z] then seen[z] = true; out[#out + 1] = z end
    end
    return #out > 0 and table.concat(out, ";") or nil
end
function Adv.decodeZones(s)
    local out = {}
    for z in str(s):gmatch("[^;]+") do
        z = Adv.shownText(z) -- GF-FIX-D (review 中-3)
        if z ~= "" then out[#out + 1] = z end
    end
    return out
end
-- The zones of these quests in my log (R-17.21: what a worker ticket's quests are about).
function Adv.questZones(qs, log)
    local out, seen = {}, {}
    for _, q in ipairs(qs or {}) do
        local info = log and log[tonumber(q) or q]
        local z = info and Adv.cleanZone(info.zone)
        if z and not seen[z] then seen[z] = true; out[#out + 1] = z end
    end
    return out
end
-- The group / elite quests among these (R-17.22: they rank first): "216.217".
function Adv.encodeGroupQuests(qs, log)
    local out = {}
    for _, q in ipairs(qs or {}) do
        local id = tonumber(q)
        local info = log and id and log[id]
        if info and Adv.isGroupQuest(id, info) then out[#out + 1] = tostring(id) end
    end
    return #out > 0 and table.concat(out, ".") or nil
end

-- GF-FIX-D (review 中-3): text another member wrote (a note, quest and zone
-- names), before it is kept in a view or shown: no "|" sequences (|T textures,
-- |H links, |c colours), no control characters, at most NOTE_MAX characters
-- (the field contract: R-10.2). My own writing is unchanged (cleanNote).
function Adv.shownText(s)
    return Adv.cleanNote(ns.cleanText(s, Adv.NOTE_MAX * 4))
end

-- R-10.2: one short line: no control characters or line breaks, at most 40 characters.
function Adv.cleanNote(s)
    -- Explicit byte tests (as Share.lua): control bytes 0-31 and 127 become spaces.
    s = str(s):gsub(".", function(c) local b = c:byte(); if b < 32 or b == 127 then return " " end end)
    s = s:gsub("  +", " "):gsub("^ ", ""):gsub(" $", "")
    local out, n, i = {}, 0, 1
    while i <= #s and n < Adv.NOTE_MAX do
        local b = s:byte(i)
        local len = b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4
        out[#out + 1] = s:sub(i, i + len - 1)
        n = n + 1
        i = i + len
    end
    return table.concat(out)
end

---------------------------------------------------------------------------
-- Ledger
---------------------------------------------------------------------------

local function validAuthor(a)
    return type(a) == "string" and a ~= "" and not a:find("[~%.]") and S().memberFor(a) ~= nil
end
local function validValue(_, g, v)
    if #v > 12000 then return false end
    local list = Adv.decodeList(v)
    if not list then return false end
    if g == "W" and #list > 1 then return false end
    if g == "T" and #list > Adv.MAX_TICKETS then return false end
    return true
end

local cache = { version = -1 }
local here -- the dungeon codes I am in (Adv.onEnterWorld), R-16.16 / R-16.22
Adv.ledger = ns.Ledger.new({
    id = "adventure", prefix = Adv.PREFIX, burst = 6, refill = 0.5, loginDelay = 35,
    validAuthor = validAuthor, validGroup = function(g) return g == "T" or g == "W" or g == "A" end,
    validValue = validValue, selfAuthor = function() return S().selfAuthor() end,
    changeDelay = 1, -- GF-001-D25 (was 2): out within about a second; clicks within it are one message
    onChange = function() cache.version = -1; if Adv.onChanged then Adv.onChanged() end; Adv.changed() end,
    mergeSelf = function(g, v) return Adv.mergeSelf(g, v) end,
})
local led = Adv.ledger
-- GF-014-02: more than one listener (Adv.onChanged stays the page's own): WorkerMatch.
local changeHooks = {}
function Adv.onChange(fn) changeHooks[#changeHooks + 1] = fn end
function Adv.changed() for _, fn in ipairs(changeHooks) do pcall(fn) end end

local function listOf(a, g)
    local rec = a and led:get(a, g)
    return rec and Adv.decodeList(rec.v) or {}
end
Adv.listOf = listOf

---------------------------------------------------------------------------
-- Guild roster: online and level (R-9.3); offline since when (R-4.7)
---------------------------------------------------------------------------

local offlineSince = {} -- [author] = server time we first saw them offline this session
function Adv.member(a) return S().memberFor(a) end
function Adv.isOnline(a)
    if a == S().selfAuthor() then return true end
    local m = S().memberFor(a)
    return m ~= nil and m.online == true
end
-- Update from the roster (called on every check); returns seconds offline or nil.
function Adv.offlineFor(a, t)
    t = t or now()
    if Adv.isOnline(a) then offlineSince[a] = nil; return nil end
    if not offlineSince[a] then offlineSince[a] = t - (Adv.lastOnlineFloor(a) or 0) end
    return t - offlineSince[a]
end

-- GF-031-A (GF-REVIEW-13 R13-33): someone already offline when this computer
-- first looks counts from the guild roster's 「上次上線」 (whole hours: never more
-- than they really were away), so a member who logged in late does not keep a
-- leader's ticket open for hours longer than everyone else. Seconds or nil
-- (no such call in this client, or under an hour). Read once per person, the
-- first time they are seen offline (one pass over the roster for the GUIDs).
local rosterRow
function Adv.lastOnlineFloor(a)
    if type(GetGuildRosterLastOnline) ~= "function" or type(GetGuildRosterInfo) ~= "function" then return nil end
    local guid = S().guidOf(a)
    if not guid then return nil end
    local function guidAt(i)
        local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, g = pcall(GetGuildRosterInfo, i)
        return ok and g or nil
    end
    -- The roster's order changes (sorting, people coming online): a row is checked
    -- before it is used, and the rows are read again once when it moved.
    for pass = 1, 2 do
        if not rosterRow or pass == 2 then
            rosterRow = {}
            local n = tonumber((ns.call(GetNumGuildMembers))) or 0
            for i = 1, n do
                local g = guidAt(i)
                if type(g) == "string" then rosterRow[g] = i end
            end
        end
        if rosterRow[guid] and guidAt(rosterRow[guid]) == guid then break end
        if pass == 2 then return nil end
    end
    local i = rosterRow[guid]
    local ok, y, mo, d, h = pcall(GetGuildRosterLastOnline, i)
    if not ok then return nil end
    y, mo, d, h = tonumber(y) or 0, tonumber(mo) or 0, tonumber(d) or 0, tonumber(h) or 0
    local s = (((y * 365 + mo * 30 + d) * 24) + h) * 3600
    return s > 0 and s or nil
end
Adv.offlineSince = offlineSince

---------------------------------------------------------------------------
-- The ticket's view: replay (pure apart from the online lookup passed in)
---------------------------------------------------------------------------

local function guidLess(x, y) return ns.Orders.guidLess(S().guidOf(x), S().guidOf(y)) end
local KIND_ORDER = { apply = 1, accept = 2, approve = 3, invite = 4, refuse = 5, withdraw = 6, kick = 7,
    add = 3.5 } -- GF-056-A: 團長加入 right after 核准 (§5.8), before a 退出 of the same second

-- Seats still to fill: { t = n, h = n, d = n } or { any = n } for quest tickets.
function Adv.capacity(t)
    if t.ds and t.ds ~= "" then
        local cap = { t = t.rt or 1, h = t.rh or 1, d = t.rd or 3 }
        local lr = t.lr
        if lr and cap[lr] and cap[lr] > 0 then cap[lr] = cap[lr] - 1 end
        return cap
    end
    return { any = math.max(1, (t.sz or 5) - 1) }
end

-- GF-FIX-ADV (owner 0.16.48: 「成團後定位與人數顯示也不對」): the seat the leader
-- takes, which Adv.capacity leaves out (it counts the seats still to fill). The
-- row and the checklist show it taken: a 5-person ticket shows 5 seats, as the
-- 隊伍 check counts the leader too. "any" on a quest ticket; nil when the leader
-- has no role on a dungeon ticket (no seat was set aside).
function Adv.leaderSeat(v)
    if not (v and v.capacity) then return nil end
    if v.capacity.any then return "any" end
    local r = v.leaderRole
    if r and v.roles and (tonumber(v.roles[r]) or 0) > 0 then return r end
    return nil
end

-- t: the leader's ticket entry; leader: author; actions: { [worker] = { entries for this ticket } };
-- roleOf(worker) -> main, alt (from their worker ticket, else the action).
-- opts: { now, offline = seconds the leader has been offline or nil }.
function Adv.view(t, leader, actions, opts)
    opts = opts or {}
    -- GF-002-H: the slots (R-16.1); a 0.12.x ticket has one, from tm / s / e.
    local slots = (t.ts and t.ts ~= "") and Adv.decodeTimes(t.ts) or Adv.slotsFromLegacy(t.tm, t.s, t.e, t.cr)
    local byId = {}
    for _, sl in ipairs(slots) do byId[sl.id] = sl end
    local single = #slots == 1 and slots[1].id or nil
    local fx = byId[t.fx] and t.fx or nil
    if not fx and t.st == "g" and single then fx = single end -- 組隊 on a one-slot ticket fixes it
    local v = { id = t.id, leader = leader, src = t.src or "g", created = t.cr or 0, dungeon = t.ds ~= "" and t.ds or nil,
        quests = splitDots(t.qs), questLevels = Adv.decodeQuestLevels(t.ql), tags = t.tg or 0,
        note = (t.nt and t.nt ~= "") and Adv.shownText(t.nt) or t.nt, mode = t.md or "a", state = "open", members = {}, waitlist = {}, pending = {}, invited = {},
        kicked = {}, level = t.lv, leaderRole = t.lr, edited = t.ed, slots = slots, slotById = byId, workerGone = {},
        -- GF-021-B: who said no to an invitation (and when), and an 接受 that came
        -- after the leader took the invitation back (撤回邀請: the leader wins).
        refused = {}, lostAccept = {},
        -- GF-056-A: the people the leader added (團長加的) and who left by themselves after it.
        added = {}, selfLeft = {},
        questNames = Adv.decodeQuestNames(t.qn),
        -- GF-002-J (R-17.20, R-17.22): the zone of a quest ticket; its group / elite quests.
        zone = (t.zn and t.zn ~= "" and Adv.shownText(t.zn) ~= "") and Adv.shownText(t.zn) or nil, groupQuests = {},
        -- GF-002-G: roles / size as the leader set them (the editor starts from these).
        roles = t.ds ~= "" and { t = t.rt or 1, h = t.rh or 1, d = t.rd or 3 } or nil, size = t.sz,
        -- GF-035-D (contract §3): 不限定, and the people from outside the guild the leader took (xn).
        xg = t.xg == "1" or nil, external = Adv.decodeExternal(t.xn) }
    for _, q in ipairs(splitDots(t.qe)) do v.groupQuests[tonumber(q) or q] = true end
    local cap = Adv.capacity(t)
    v.capacity = {}
    for k, n in pairs(cap) do v.capacity[k] = n end
    -- R-16.4: a signup's slots, only those still on the ticket (and not added after the choice).
    local function slotsOf(e)
        local set = Adv.decodeIds(e.sx)
        if not set then return nil end -- 0.12.x: the one time (every slot)
        local out, any = {}, false
        local at = e.su or e.at or 0
        for id in pairs(set) do
            local sl = byId[id]
            if sl and not (sl.a and at < sl.a) then out[id] = true; any = true end
        end
        return out, any
    end
    -- Events.
    local events = {}
    -- GF-031-A (GF-REVIEW-13 R13-8, D-029): an invitation starts that person over.
    -- The leader can only invite someone who is not on the ticket (inviteCheck), so
    -- their own sign-ups from before it are from before a kick (one decision per
    -- worker: the "i" took the "k"'s place) or crossed it on the way. They count no
    -- more: the person answers the invitation (接受) and joins at that time.
    -- Nothing new on the wire (tk.decisions keeps one per worker).
    local invitedAt = {}
    local addRoles = Adv.decodeAddRoles(t.mr) -- GF-056-A
    local leaderDec = {} -- GF-060-A: the leader's one decision per person
    for _, d in ipairs(Adv.decodeDecisions(t.dc, true)) do
        leaderDec[d.a] = d.k
        if d.k == "m" then
            local ar = addRoles[d.a] or {}
            events[#events + 1] = { t = d.t, a = d.a, kind = "add", main = ar.role or "d", held = ar.bench }
            v.added[d.a] = { at = d.t, role = ar.role or "d", bench = ar.bench }
        else
            events[#events + 1] = { t = d.t, a = d.a, kind = d.k == "k" and "kick" or d.k == "p" and "approve" or "invite" }
        end
        if d.k == "i" then invitedAt[d.a] = d.t end
    end
    -- GF-060-A (GF-054-A §3.6, §5.8b): 團本管理者 adds (RMA, the newest counting
    -- entry per person; opts.managed). The leader's own decision wins: after a
    -- 移出 (k) a manager cannot add that person back (v.mgrBlocked), and a
    -- person the leader added (m) is the leader's. A manager's 移出 (x) only
    -- takes back the managers' add. Entries of someone no longer 團本管理者
    -- do not count (v.lapsed: the leader is told, and may keep them as theirs).
    v.managed, v.mgrBlocked, v.lapsed = {}, {}, {}
    local managed = opts.managed
    if managed and t.ds and t.ds ~= "" and ns.AdventureData.category(t.ds) == "raid" then
        for a, e in pairs(managed.use or {}) do
            if a ~= leader then
                local ld = leaderDec[a]
                if ld == "k" then
                    if e.k == "m" then v.mgrBlocked[a] = e end
                elseif ld ~= "m" and e.k == "m" then
                    events[#events + 1] = { t = e.t, a = a, kind = "add", main = e.r, held = e.b, by = e.by }
                    v.managed[a] = { at = e.t, role = e.r, bench = e.b, by = e.by }
                end
            end
        end
        for a, e in pairs(managed.lapsed or {}) do
            local ld = leaderDec[a]
            if a ~= leader and ld ~= "k" and ld ~= "m" then v.lapsed[a] = e end
        end
    end
    local roles = {}
    local detected = {} -- [a] = the earliest auto completion that author saw (R-16.24)
    local partySeen = {} -- [a] = when that author saw enough accepted people together (R-17.3)
    for a, list in pairs(actions or {}) do
        for _, e in ipairs(list) do
            -- GF-002-I (R-17.7): what was seen before a step back no longer counts.
            if e.dt and e.dt > (t.bk or 0) and (not detected[a] or e.dt < detected[a]) then detected[a] = e.dt end
            if e.fp and (not partySeen[a] or e.fp > partySeen[a]) then partySeen[a] = e.fp end
            local kind = ({ ap = "apply", wd = "withdraw", ia = "accept", ir = "refuse" })[e.ac]
            local sx, any = slotsOf(e)
            local gone = sx and not any -- every slot it named was removed (R-16.4)
            -- A withdrawn or refused entry keeps when it started (ap, ak), so the
            -- replay still knows the seat was taken in between (R-6.5 refill).
            local before = invitedAt[a]
            if (e.ac == "wd" or e.ac == "ir") and e.ap and e.ak and not gone and not (before and e.ap < before) then
                local start = ({ ap = "apply", ia = "accept" })[e.ak]
                if start then events[#events + 1] = { t = e.ap, a = a, kind = start, main = e.ro, alt = e.rb, sx = sx } end
            end
            if kind and e.at and not (gone and (kind == "apply" or kind == "accept"))
                and not (before and e.at < before and (kind == "apply" or kind == "accept")) then
                events[#events + 1] = { t = e.at, a = a, kind = kind, main = e.ro, alt = e.rb, sx = sx, wr = e.wr }
            end
        end
    end
    table.sort(events, function(x, y)
        if x.t ~= y.t then return x.t < y.t end
        if x.a ~= y.a then return guidLess(x.a, y.a) end
        return KIND_ORDER[x.kind] < KIND_ORDER[y.kind]
    end)
    local closedAt = (t.st == "x" or t.st == "c") and (t.sa or 0) or nil
    local departedAt = t.st == "g" and (t.sa or 0) or nil
    local seats = {}
    for k, n in pairs(cap) do seats[k] = n end
    local status = {} -- [a] = { s = "member"|"wait"|"pending", role, at, late }
    local invited = {}
    local chosen = {} -- [a] = slot set or nil (every slot)
    local quest = cap.any ~= nil
    local addedNow = {} -- GF-056-A: [a] = { at, signed } while their place came from 團長加入
    local fullAt
    local function free(role) return (seats[role] or 0) > 0 end
    local function noteFull(at)
        local left = 0
        for _, n in pairs(seats) do left = left + n end
        if left == 0 then fullAt = at end
    end
    -- R-16.9: with a finalized slot, only people who picked it take seats; the
    -- others wait after everyone who picked it (late) and are never refilled.
    local function covers(a)
        if not fx then return true end
        local sx = chosen[a]
        return sx == nil or sx[fx] == true
    end
    local function admit(a, e)
        local main, alt = e.main or roles[a] and roles[a].main, e.alt or roles[a] and roles[a].alt
        roles[a] = { main = main, alt = alt }
        if not covers(a) then status[a] = { s = "wait", at = e.t, late = true }; return end
        if quest then
            if free("any") then seats.any = seats.any - 1; status[a] = { s = "member", role = "any", at = e.t }
            else status[a] = { s = "wait", at = e.t } end
        elseif main and free(main) then seats[main] = seats[main] - 1; status[a] = { s = "member", role = main, at = e.t }
        elseif alt and alt ~= "" and free(alt) then seats[alt] = seats[alt] - 1; status[a] = { s = "member", role = alt, at = e.t }
        else status[a] = { s = "wait", at = e.t } end
        if status[a].s == "member" then noteFull(e.t) end
    end
    -- R-6.5: refill the freed seat from the waitlist: the first with that main
    -- role, else the first with it as the alternative role (by join time).
    local function refill(role, at)
        local list = {}
        for a, st in pairs(status) do if st.s == "wait" and not st.late and not st.held then list[#list + 1] = { a = a, at = st.at } end end
        table.sort(list, function(x, y) if x.at ~= y.at then return x.at < y.at end return guidLess(x.a, y.a) end)
        local pick
        for _, w in ipairs(list) do
            local r = roles[w.a] or {}
            if quest or r.main == role then pick = w.a; break end
        end
        if not pick and not quest then
            for _, w in ipairs(list) do if (roles[w.a] or {}).alt == role then pick = w.a; break end end
        end
        if pick then
            seats[role] = seats[role] - 1
            status[pick] = { s = "member", role = role, at = status[pick].at, refilled = at }
            noteFull(at)
        end
    end
    local function leave(a, at)
        local st = status[a]
        status[a] = nil
        addedNow[a] = nil
        if st and st.s == "member" then
            seats[st.role] = seats[st.role] + 1
            refill(st.role, at)
        end
    end
    for _, e in ipairs(events) do
        local open = not (closedAt and e.t > closedAt)
        local accepting = open and not (departedAt and e.t > departedAt)
        if e.kind == "apply" then
            if accepting and not status[e.a] then
                roles[e.a] = { main = e.main, alt = e.alt }
                chosen[e.a] = e.sx
                local consent = v.mode == "c" and (not t.mc or e.t >= t.mc)
                if consent and not invited[e.a] then status[e.a] = { s = "pending", at = e.t }
                else admit(e.a, e) end
                -- GF-031-A (R13-21): invited and signed up by themselves: on the ticket
                -- now, no longer shown 受邀請 (接受 would only move their time back).
                invited[e.a] = nil
            end
        elseif e.kind == "add" then
            -- GF-056-A (§3.6): the leader put them on the ticket (no toolkit needed).
            -- Signed up already (pending / waiting): approved and seated with the
            -- leader's role. Seated already: they keep their seat. Their own 撤回 /
            -- 退出 later still takes them off (KIND_ORDER: a 退出 of the same second too).
            if accepting then
                local st = status[e.a]
                invited[e.a] = nil
                v.selfLeft[e.a] = nil
                if not (st and st.s == "member") then
                    local signed = st ~= nil
                    status[e.a] = nil
                    roles[e.a] = { main = e.main, alt = nil }
                    if not signed then chosen[e.a] = nil end
                    if e.held then status[e.a] = { s = "wait", at = e.t, held = true }
                    else admit(e.a, { t = e.t, main = e.main }) end
                    addedNow[e.a] = { at = e.t, signed = signed, by = e.by }
                else
                    addedNow[e.a] = { at = e.t, signed = true, by = e.by }
                end
            end
        elseif e.kind == "approve" then
            if status[e.a] and status[e.a].s == "pending" then admit(e.a, { t = status[e.a].at, main = roles[e.a].main, alt = roles[e.a].alt }) end
        elseif e.kind == "invite" then
            if accepting and not status[e.a] then invited[e.a] = e.t; v.refused[e.a] = nil end
        elseif e.kind == "accept" then
            -- GF-021-B: no invitation (taken back before this 接受 arrived): it does not count.
            if accepting and not invited[e.a] and not status[e.a] then v.lostAccept[e.a] = e.t end
            if accepting and invited[e.a] and not status[e.a] then
                roles[e.a] = { main = e.main, alt = e.alt }
                chosen[e.a] = e.sx
                invited[e.a] = nil
                admit(e.a, e)
            end
        elseif e.kind == "refuse" then
            if invited[e.a] then v.refused[e.a] = e.t end
            invited[e.a] = nil
        elseif e.kind == "withdraw" then
            -- GF-002-I (R-17.9): withdrawn because the worker ticket expired: the leader is told.
            if status[e.a] and e.wr == "x" then v.workerGone[#v.workerGone + 1] = { a = e.a, at = e.t } end
            if status[e.a] and addedNow[e.a] and not addedNow[e.a].signed then
                v.selfLeft[e.a] = e.t -- GF-056-A
                if addedNow[e.a].by then v.selfLeftBy = v.selfLeftBy or {}; v.selfLeftBy[e.a] = addedNow[e.a].by end -- GF-060-A
            end
            if status[e.a] then leave(e.a, e.t) end
        elseif e.kind == "kick" then
            invited[e.a] = nil
            if status[e.a] then leave(e.a, e.t) end
            v.kicked[e.a] = e.t
        end
    end
    local function idList(set)
        if not set then return nil end
        local out = {}
        for _, sl in ipairs(slots) do if set[sl.id] then out[#out + 1] = sl.id end end
        return out
    end
    for a, st in pairs(status) do
        local row = { a = a, role = st.role, at = st.at, refilled = st.refilled, late = st.late,
            online = opts.online and opts.online(a), slots = idList(chosen[a]),
            main = roles[a] and roles[a].main or nil, -- GF-028-B: the role they asked for (the raid roster's bench)
            -- GF-056-A: 團長加的 (not when they had signed up themselves), and 團長放在候補.
            -- GF-060-A: mgr = the 團本管理者 who added them (then added is nil).
            added = (addedNow[a] and not addedNow[a].signed and not addedNow[a].by) or nil, addedAt = addedNow[a] and addedNow[a].at or nil,
            mgr = (addedNow[a] and not addedNow[a].signed and addedNow[a].by) or nil,
            held = st.held or nil }
        if st.s == "member" then v.members[#v.members + 1] = row
        elseif st.s == "wait" then v.waitlist[#v.waitlist + 1] = row
        else v.pending[#v.pending + 1] = row end
    end
    local ivSlots = Adv.decodePairs(t.iv)
    for a, at in pairs(invited) do
        local set = Adv.decodeIds(ivSlots[a])
        v.invited[#v.invited + 1] = { a = a, at = at, slots = idList(set) }
    end
    local function byAt(x, y)
        if (x.late or false) ~= (y.late or false) then return not x.late end
        if x.at ~= y.at then return x.at < y.at end
        return guidLess(x.a, y.a)
    end
    table.sort(v.members, byAt); table.sort(v.waitlist, byAt); table.sort(v.pending, byAt); table.sort(v.invited, byAt)
    v.seats = seats
    local left = 0
    for _, n in pairs(seats) do left = left + n end
    v.left = left
    -- R-16.7: signups per slot and role (members, waiting and pending).
    v.slotCounts = {}
    for _, sl in ipairs(slots) do
        local c = { t = 0, h = 0, d = 0, any = 0, total = 0 }
        for a, st in pairs(status) do
            local sx = chosen[a]
            if sx == nil or sx[sl.id] then
                local r = quest and "any" or (st.s == "member" and st.role) or (roles[a] and roles[a].main) or "d"
                c[r] = (c[r] or 0) + 1
                c.total = c.total + 1
            end
        end
        v.slotCounts[sl.id] = c
    end
    -- R-16.8: the finalized slot; a one-slot ticket is finalized by its first member.
    v.final, v.finalAt = fx, fx and (t.fa or (t.st == "g" and t.sa)) or nil
    if not v.final and single and #v.members > 0 then
        v.final = single
        local first
        for _, m in ipairs(v.members) do if not first or m.at < first then first = m.at end end
        v.finalAt = first
    end
    v.slot = (v.final and byId[v.final]) or (single and slots[1]) or nil
    -- The one time older code paths read (the main slot, else the first).
    local main = v.slot or slots[1]
    if main then
        if main.now then v.timeMode, v.start, v.finish = "n", nil, main.d and (main.s + main.d) or nil
        else
            v.timeMode = (t.tm == "f" or t.tm == "t") and t.tm or "f"
            v.start, v.finish = main.s, main.d and (main.s + main.d) or nil
        end
    else v.timeMode = "n" end
    -- State. GF-002-I (spec §17): 招募中 open -> 已定案 final -> 成團 formed -> 成行 done;
    -- ends: 過期 ended, 未成行 unfinished, 取消 cancel (R-4.7 / R-4.8 for the leader away).
    local tnow = opts.now or now()
    v.departed = t.st == "g" -- 0.13.x 組隊 (0.14.0 never writes it: 組隊 only invites, R-17.3)
    v.full = left == 0
    v.formedBack, v.doneBack = t.fb, t.bk
    -- R-17.3: 成團 by itself once finalized: the accepted seats full, or enough accepted
    -- people seen in one party (by the leader or a member, while finalized). Triggers
    -- from before a step back (fb) do not count; ff keeps 成團 after a step back from 成行.
    local trig, by
    local function consider(at, why)
        if at and at > (t.fb or 0) and (not trig or at < trig) then trig, by = at, why end
    end
    if left == 0 and fullAt then consider(fullAt, "full") end
    if v.departed then consider(t.sa, "group") end
    consider(t.ff, "kept")
    if v.final then
        local function seen(at) if at and at >= (v.finalAt or 0) then consider(at, "party") end end
        seen(t.fp)
        for _, m in ipairs(v.members) do seen(partySeen[m.a]) end
    end
    if t.st == "x" then
        v.state, v.closedAt, v.closeReason = (t.rs == "unfinished") and "unfinished" or (t.rs == "time") and "ended" or "cancel", t.sa, t.rs
    elseif t.st == "c" then v.state, v.closedAt = "done", t.sa
    else
        v.formed = v.final ~= nil and trig ~= nil
        if v.formed then
            v.state, v.formedBy = "formed", by
            v.formedAt = math.max(v.finalAt or 0, trig or 0)
            local base = (v.slot and Adv.slotEnd(v.slot)) or v.formedAt
            v.unfinishedAt = base + Adv.UNFINISHED_AFTER
            if tnow >= base + Adv.UNFINISHED_AFTER then
                v.state, v.closedAt, v.closeReason = "unfinished", base + Adv.UNFINISHED_AFTER, "unfinished"
            end
            if opts.offline then v.leaderOffline = true end
        else
            v.state = v.final and "final" or "open"
            -- Over when its slot is (the finalized one, else the last of them): 過期 (R-17.5).
            local over
            if v.slot then over = Adv.slotEnd(v.slot)
            else
                for _, sl in ipairs(slots) do
                    local e = Adv.slotEnd(sl)
                    if not e then over = nil; break end
                    if not over or e > over then over = e end
                end
            end
            v.overAt = over
            if over and tnow >= over then
                v.state, v.closedAt, v.closeReason = "ended", over, "time"
            elseif opts.offline then
                v.leaderOffline = true
                local started = false
                for _, sl in ipairs(v.slot and { v.slot } or slots) do
                    if sl.now or (sl.s and tnow >= sl.s) then started = true end
                end
                if started and opts.offline >= Adv.OFFLINE_CLOSE then
                    v.state, v.closedAt, v.closeReason = "cancel", tnow, "offline"
                end
            end
        end
    end
    -- R-16.22 - R-16.24: an accepted member (or the leader) saw it done inside the
    -- window: 成行 at once, 成團 too (owner: even without 組隊).
    if (t.st == "o" or t.st == "g") and v.slot and v.final then
        local from, to = Adv.autoWindow(v.slot)
        local autoAt
        for _, m in ipairs(v.members) do
            local at = detected[m.a]
            if at and at >= from and at <= to and (not autoAt or at < autoAt) then autoAt = at end
        end
        if autoAt then
            v.state, v.closedAt, v.closeReason, v.auto = "done", autoAt, "auto", true
            v.formed = true
            v.formedAt = (v.formedAt and v.formedAt <= autoAt) and v.formedAt or autoAt
        end
    end
    if t.st == "c" and t.dt then v.auto = true end
    if t.st == "c" or (t.st == "x" and t.rs == "unfinished") then v.formedAt = t.fm end
    v.closed = v.state == "cancel" or v.state == "done" or v.state == "ended" or v.state == "unfinished"
    return v
end

-- GF-031-A (GF-REVIEW-13 R13-10, D-029 防冒名「只擋明顯的」): a game ticket id is
-- "a" (0.12.0 before GF-002-B: "g") + Share.hash(leader) + "." + time + seq, the
-- same since the first version with tickets (Share.authorOf has not changed).
-- When two authors carry the same id, the one whose hash is in the id leads it;
-- an id nobody else carries is taken as before (website / Discord ids later).
function Adv.idOwner(id, a)
    if type(id) ~= "string" or type(a) ~= "string" then return false end
    local h = id:match("^[ag]([0-9a-z]+)%.")
    return h ~= nil and h == S().hash(a)
end

-- Every ticket: { [id] = view }, cached until the ledger changes or a minute passes.
function Adv.all()
    local t = now()
    local RWm = ns.RaidWish -- GF-060-A: 團本管理者 adds (RMA) are replayed with the tickets
    local addsKey = RWm and RWm.addsKey() or ""
    if cache.version == led.version and cache.addsKey == addsKey and cache.views and t - (cache.at or 0) < 60 then return cache.views end
    local managed = RWm and RWm.managedAdds() or {}
    local actionsBy = {}
    for _, a in ipairs(led:authors()) do
        for _, e in ipairs(listOf(a, "A")) do
            actionsBy[e.id] = actionsBy[e.id] or {}
            actionsBy[e.id][a] = actionsBy[e.id][a] or {}
            table.insert(actionsBy[e.id][a], e)
        end
    end
    local views = {}
    for _, a in ipairs(led:authors()) do
        local list = listOf(a, "T")
        local off = #list > 0 and Adv.offlineFor(a, t) or nil
        for _, e in ipairs(list) do
            -- GF-031-A (R13-10): two leaders with one id: the one the id names wins.
            local had = views[e.id]
            if not (had and Adv.idOwner(e.id, had.leader) and not Adv.idOwner(e.id, a)) then
                views[e.id] = Adv.view(e, a, actionsBy[e.id], { now = t, offline = off, online = Adv.isOnline, managed = managed[e.id] })
            end
        end
    end
    cache.version, cache.views, cache.at, cache.addsKey = led.version, views, t, addsKey
    return views
end
function Adv.get(id) return Adv.all()[id] end
-- GF-FIX-D (review 中-10, 低-26): workers() and rowsFor() are worked out once per
-- change and shared (the badge, the page, markSeen, WorkerMatch). A result is
-- kept only while nothing it reads changed: the ledger (led.version), the roster
-- (online, levels: Roster.version), what this computer keeps (seen, reopen,
-- deleted: Adv.touch()), my quest log and level, and the server second. Any
-- change makes the very next call work it out again: nothing waits.
local rowsCache, workersCache = {}, {}
local localRev = 0
Adv.rowsStats = { computed = 0, workers = 0 }
function Adv.touch() localRev = localRev + 1 end
function Adv.refresh() cache.version = -1; localRev = localRev + 1 end
local function rosterVersion() return ns.Roster and ns.Roster.version or 0 end

-- Worker tickets: { [author] = { entry, slots, dungeons set, quests set } }.
function Adv.workers()
    local t = now()
    local wc = workersCache
    if wc.out and wc.version == led.version and wc.roster == rosterVersion() and wc.rev == localRev and wc.at == t then
        return wc.out
    end
    Adv.rowsStats.workers = Adv.rowsStats.workers + 1
    local out = {}
    for _, a in ipairs(led:authors()) do
        local e = listOf(a, "W")[1]
        if e and e.st ~= "x" and (e.ex or 0) > t then
            local ds, qs, dl, ql = {}, {}, {}, {}
            for _, d in ipairs(splitDots(e.ds)) do ds[d] = true; dl[#dl + 1] = d end
            for _, q in ipairs(splitDots(e.qs)) do qs[tonumber(q) or q] = true; ql[#ql + 1] = tonumber(q) or q end
            -- GF-002-I (R-17.17): dungeonList / questList keep the order for the rows.
            -- GF-002-J (R-17.21): whole zones (zs) and the zones of the chosen quests (qz).
            local zl, zones, whole = Adv.decodeZones(e.zs), {}, {}
            for _, z in ipairs(zl) do zones[z] = true; whole[z] = true end
            for _, z in ipairs(Adv.decodeZones(e.qz)) do zones[z] = true end
            out[a] = { entry = e, slots = Adv.workerSlots(e), dungeons = ds, questNames = Adv.decodeQuestNames(e.qn), questCount = e.qc, quests = qs, allQuests = e.qa == "1",
                main = e.rm, alt = e.ra ~= "" and e.ra or nil, online = Adv.isOnline(a), dungeonList = dl, questList = ql,
                expires = e.ex, zoneList = zl, zones = zones, wholeZones = whole }
        end
    end
    wc.out, wc.version, wc.roster, wc.rev, wc.at = out, led.version, rosterVersion(), localRev, t
    return out
end

---------------------------------------------------------------------------
-- Matching (R-6.1, pure)
---------------------------------------------------------------------------

-- A worker ticket's slots: sv (GF-002-H) or the 0.12.x sl ("n" / "s-e").
function Adv.workerSlots(e)
    if e.sv and e.sv ~= "" then return Adv.decodeTimes(e.sv) end
    local out = {}
    for i, sl in ipairs(Adv.decodeSlots(e.sl)) do
        if sl.now then out[#out + 1] = { id = i, now = true, s = e.cr }
        else out[#out + 1] = { id = i, s = sl.s, d = sl.e - sl.s } end
    end
    return out
end

-- R-16.6: the ticket's slots (only the finalized one once there is one) that
-- overlap any of these slots. A slot without a length is its start +-30 min.
function Adv.overlapSlots(ticket, slots, t)
    t = t or now()
    local list = ticket.slots or Adv.slotsFromLegacy(ticket.timeMode, ticket.start, ticket.finish, ticket.created)
    if ticket.final then
        local only = {}
        for _, sl in ipairs(list) do if sl.id == ticket.final then only[1] = sl end end
        list = only
    end
    local out = {}
    for _, tsl in ipairs(list) do
        local a1, a2 = Adv.window(tsl, t)
        for _, sl in ipairs(slots or {}) do
            local b1, b2 = Adv.window(sl, t)
            if a1 < b2 and b1 < a2 then out[#out + 1] = tsl.id; break end
        end
    end
    return out
end
function Adv.timeOverlap(ticket, slots, t)
    return #Adv.overlapSlots(ticket, slots, t) > 0
end

-- R-6.1: destination, role, level, time. w = a worker (Adv.workers()[a]); level = the worker's level.
-- questLog: the worker's own quest set when they chose "all of my log" (nil for others: unknown, no match).
-- GF-002-J (R-17.21): does the worker share this quest? Picked, all of the log, or a
-- whole zone of it (questLog: the worker's own log; nil for others).
function Adv.shares(w, id, questLog)
    if w.quests[id] then return true end
    local info = questLog and questLog[id]
    if not info then return false end
    if w.allQuests then return true end
    local z = Adv.cleanZone(info.zone)
    return z ~= nil and w.wholeZones ~= nil and w.wholeZones[z] == true
end

-- R-17.22: how well a worker fits a ticket: 3 a shared group / elite quest, 2 a shared
-- quest, 1 the same zone (or the dungeon), 0 nothing.
function Adv.matchScore(v, w, questLog)
    local score = 0
    if v.dungeon and w.dungeons[v.dungeon] then score = 1 end
    if v.zone and w.zones and w.zones[v.zone] then score = 1 end
    for _, q in ipairs(v.quests) do
        local id = tonumber(q) or q
        if Adv.shares(w, id, questLog) then
            score = math.max(score, (v.groupQuests and v.groupQuests[id]) and 3 or 2)
        end
    end
    return score
end

function Adv.matches(v, w, level, questLog)
    if v.closed or v.departed then return false, "closed" end
    -- Destination. GF-002-J (R-17.22): the same zone matches too.
    local score = Adv.matchScore(v, w, questLog)
    if score == 0 then return false, "dest" end
    -- Role.
    if v.seats.any then
        if v.seats.any <= 0 then return false, "full" end
    else
        local need = function(r) return r and (v.seats[r] or 0) > 0 end
        if not (need(w.main) or need(w.alt)) then return false, "role" end
    end
    -- Level (R-6.1 point 3): dungeons by their range; quest tickets by the shared
    -- quests' levels (the leader's log). Scaling quests follow the character: never excluded.
    if v.dungeon and level and not ns.AdventureData.fits(v.dungeon, level) then return false, "level" end
    if not v.dungeon and level and v.questLevels then
        local anyFits, anyChecked = false, false
        for _, q in ipairs(v.quests) do
            local id = tonumber(q) or q
            if Adv.shares(w, id, questLog) then
                local ql = v.questLevels[id]
                if ql == nil or ql == "s" or level >= ql - Adv.QUEST_SLACK then anyFits = true end
                anyChecked = true
            end
        end
        if anyChecked and not anyFits then return false, "level" end
    end
    if not Adv.timeOverlap(v, w.slots) then return false, "time" end
    return true, nil, score
end

---------------------------------------------------------------------------
-- Writing my part
---------------------------------------------------------------------------

local function me() return S().selfAuthor() end
-- GF-016-T (T6): one revision sequence per ticket, kept by its leader. A ticket
-- whose contents differ from what my record holds gets rv + 1, once per save
-- (a caller that already raised it, before writing a log record, is left as is);
-- a new ticket starts at 1. Nothing changed: nothing raised. Only on my writes.
function Adv.stampRevisions(list, old)
    local before = {}
    for _, o in ipairs(old or {}) do before[o.id] = o end
    for _, e in ipairs(list) do
        local o = before[e.id]
        if not o then
            if not e.rv then e.rv = 1 end
        elseif e.rv == o.rv and Adv.encodeEntry(e) ~= Adv.encodeEntry(o) then
            e.rv = (o.rv or 0) + 1
        end
    end
end
-- The next revision of entry e (the caller writes a log record with it before saving).
local function bump(e) e.rv = (e.rv or 0) + 1; return e.rv end
Adv.bumpRevision = bump
local function save(g, list)
    if g == "T" then Adv.stampRevisions(list, listOf(me(), "T")) end
    local v = Adv.encodeList(list)
    if #v > 12000 then return false, "full" end
    local r = led:put(g, v)
    if r == "stored" or r == "same" then Adv.refresh(); return true end
    return false, r
end
local function findIn(list, id)
    for i, e in ipairs(list) do if e.id == id then return e, i end end
end

local seq = 0
function Adv.newId()
    local mine = {}
    for _, e in ipairs(listOf(me(), "T")) do mine[e.id] = true end
    local id
    repeat
        seq = seq + 1
        -- Contract (savedvariables §adventure): game tickets start with "a" (x/y: website/Discord).
        id = "a" .. S().hash(me()) .. "." .. b36(now()) .. b36(seq)
    until not mine[id]
    return id
end

-- Infer my role from my class (R-5.1; remembered once changed by hand).
local CLASS_ROLES = {
    WARRIOR = { "t", "d" }, PALADIN = { "h", "t" }, PRIEST = { "h", "d" }, DRUID = { "h", "t" },
    SHAMAN = { "h", "d" }, ROGUE = { "d" }, MAGE = { "d" }, WARLOCK = { "d" }, HUNTER = { "d" },
}
function Adv.defaultRoles(classToken)
    local r = CLASS_ROLES[str(classToken)] or { "d" }
    return r[1], r[2]
end
-- 0.16.0 (spec v2.0 §5.2, §9): my own roles for a new ticket or signup: the
-- 職工檔案 role settings (GF-010) when a main role is set, else the class
-- default. Always editable by hand; tickets already made keep their roles.
function Adv.myRoles(classToken)
    local P = ns.Profile
    if P and P.ticketRoles then
        local ok, main, alt = pcall(P.ticketRoles)
        if ok and main then return main, alt end
    end
    return Adv.defaultRoles(classToken)
end

-- GF-002-H (R-16.1 - R-16.4): the slots from a draft. o.slots = { { id, now, s, d } }
-- (d seconds or nil = no length; 0.12.x shapes { now } / { s, e } work too), or the
-- old single time (timeMode, start, finish). Editing keeps every slot's id; a new
-- slot gets the lowest free id and a = now (signups made before it do not count).
function Adv.cleanSlots(o, t, old)
    local input = o.slots
    if not input then
        if (o.timeMode or "n") == "n" then
            input = { { now = true, d = (o.finish and o.finish > t) and (o.finish - t) or nil } }
        else
            if not (o.start and o.finish and o.finish > o.start) then return nil, "bad-time" end
            input = { { s = o.start, d = o.finish - o.start } }
        end
    end
    if #input == 0 then return nil, "bad-time" end
    local oldById = {}
    for _, sl in ipairs(old or {}) do oldById[sl.id] = sl end
    local used, out, hasNow = {}, {}, false
    for _, sl in ipairs(input) do
        local id = tonumber(sl.id)
        if id and id >= 1 and id <= Adv.MAX_SLOTS and not used[id] then used[id] = true else sl._noId = true end
    end
    for _, sl in ipairs(input) do
        if #out >= Adv.MAX_SLOTS then break end
        local x = {}
        if sl.now then
            if not hasNow then
                hasNow = true
                x.now = true
                local o2 = sl.id and oldById[tonumber(sl.id)]
                x.s = (o2 and o2.now and o2.s) or sl.s or t
            end
        else
            if type(sl.s) ~= "number" then return nil, "bad-time" end
            if sl.s > t + Adv.FUTURE_DAYS * 86400 + 86400 then return nil, "too-far" end
            x.s = sl.s
        end
        if x.s then
            local d = sl.d or (sl.e and sl.s and sl.e - sl.s) or nil
            if d and d > 0 and d <= 86400 then x.d = d end
            if sl._noId then
                for k = 1, Adv.MAX_SLOTS do if not used[k] then used[k] = true; x.id = k; break end end
            else x.id = tonumber(sl.id) end
            sl._noId = nil
            if old then
                local before = oldById[x.id]
                if not before then x.a = t else x.a = before.a end
            end
            if x.id then out[#out + 1] = x end
        end
    end
    if #out == 0 then return nil, "bad-time" end
    return sortSlots(out)
end

-- R-4.1 – R-4.5. o = { dungeon, quests = { ids }, slots = { { id, now, s, d } } (or the old
-- timeMode = "n"|"t"|"f", start, finish), roles = { t, h, d }, size, tags, note, mode = "a"|"c", leaderRole }.
function Adv.open(o)
    -- GF-035-D (X2): without a guild, with 跨公會 on, the ticket is kept in db.xg.own.T.
    if Adv.xgNoGuild() then return Adv.xgOpenOwn(o) end
    local mine = listOf(me(), "T")
    local open = 0
    for _, e in ipairs(mine) do if e.st ~= "x" and e.st ~= "c" then open = open + 1 end end
    if open >= Adv.MAX_TICKETS then return nil, "too-many" end
    -- GF-031-A (GF-REVIEW-13 R13-34): the record holds at most MAX_TICKETS entries,
    -- ended ones (kept a day) included: the oldest ended ones leave early to make
    -- room (as the 1-day pruning would), so the new ticket is never refused for them.
    if #mine >= Adv.MAX_TICKETS then
        local ended = {}
        for i, e in ipairs(mine) do if e.st == "x" or e.st == "c" then ended[#ended + 1] = { i = i, sa = e.sa or 0 } end end
        table.sort(ended, function(x, y) if x.sa ~= y.sa then return x.sa < y.sa end return x.i < y.i end)
        local drop = {}
        for k = 1, #mine - Adv.MAX_TICKETS + 1 do if ended[k] then drop[ended[k].i] = true end end
        local kept = {}
        for i, e in ipairs(mine) do
            if drop[i] then Adv.part().reopen[e.id] = nil; Adv.markGone({ e.id }) else kept[#kept + 1] = e end
        end
        mine = kept
    end
    if not o.dungeon and not (o.quests and #o.quests > 0) and not Adv.cleanZone(o.zone) then return nil, "no-destination" end
    local t = now()
    local slots, why = Adv.cleanSlots(o, t)
    if not slots then return nil, why end
    local tm, s, fin = Adv.legacyTime(slots, nil, t)
    if not o.slots and o.timeMode then tm = o.timeMode end
    local qs = {}
    for i, q in ipairs(o.quests or {}) do if i <= Adv.MAX_QUESTS then qs[#qs + 1] = tostring(q) end end
    -- GF-035-D (contract §10.3): a 不限定 ticket's note must be one that may go outside.
    local xgField = Adv.xgScopeField(o)
    if xgField and not Adv.xgNoteOK(o.note) then return nil, "xg-note" end
    local e = {
        id = Adv.newId(), src = "g", ver = Adv.VERSION, cr = t, ds = o.dungeon or "", qs = table.concat(qs, "."),
        ql = Adv.encodeQuestLevels(qs, Adv.questLog()), qn = Adv.encodeQuestNames(qs, Adv.questLog()),
        zn = (not o.dungeon) and Adv.cleanZone(o.zone) or nil, qe = Adv.encodeGroupQuests(qs, Adv.questLog()),
        tm = tm, s = s, e = fin, ts = Adv.encodeTimes(slots),
        rt = Adv.cleanCount(o.roles and o.roles.t, "rt"), rh = Adv.cleanCount(o.roles and o.roles.h, "rh"),
        rd = Adv.cleanCount(o.roles and o.roles.d, "rd"),
        sz = (not o.dungeon) and Adv.cleanCount(o.size or 5, "sz") or nil, tg = o.tags or 0, nt = Adv.cleanNote(o.note),
        md = o.mode == "c" and "c" or "a", mc = o.mode == "c" and t or nil, lr = o.leaderRole,
        st = "o", sa = t, lv = ns.num(ns.call(UnitLevel, "player")),
        xg = xgField, -- GF-035-D: "1" = 不限定 (only with 跨公會 on; older versions keep it)
    }
    mine[#mine + 1] = e
    local ok, why2 = save("T", mine)
    if not ok then return nil, why2 end
    events("observeId", e.id) -- GF-013
    return e.id
end

-- The slots of my ticket entry.
local function entrySlots(e)
    return (e.ts and e.ts ~= "") and Adv.decodeTimes(e.ts) or Adv.slotsFromLegacy(e.tm, e.s, e.e, e.cr)
end
Adv.entrySlots = entrySlots

-- R-16.18: the members of a formed ticket (and me, the leader) with their role this time.
local function snapshot(e, v, t)
    local mb = {}
    for _, m in ipairs(v.members) do mb[m.a] = m.role or "any" end
    mb[me()] = (v.capacity.any and "any") or e.lr or "d"
    e.mb = Adv.encodePairs(mb)
    e.fm = v.formedAt or e.fm or t
    e.fx = v.final or e.fx
end

-- Leader actions: "cancel", "done" (成行, R-16.16), "depart", "mode" (arg "a"/"c"),
-- "finalize" (arg a slot id, R-16.8), "kick"/"approve"/"invite" (arg author; invite: extra = slot ids),
-- "uninvite" (GF-021-B 撤回邀請, arg author: only while they have not answered).
function Adv.leader(id, action, arg, extra)
    local mine = listOf(me(), "T")
    local e = findIn(mine, id)
    if not e then return false, "unknown" end
    local t = now()
    if action == "back" then
        -- GF-002-I (R-17.7): one step back: 成行 -> 成團 (its log record goes),
        -- 成團 -> 已定案, 已定案 -> 招募中 (the standbys of 定案 get their signups back).
        local v = Adv.get(id)
        if not v then return false, "unknown" end
        if v.state == "done" then
            -- GF-016-T (T3): the record stays, as revoked (at = the step back).
            local was = Adv.logRecord(e)
            e.st, e.sa, e.bk, e.ff, e.dt = "o", t, t, t, nil
            bump(e)
            if was then Adv.revokeLog(was, t, e.rv) else Adv.removeLog(id) end
        elseif v.state == "formed" then
            if e.st == "g" then e.st = "o" end
            e.sa, e.fb, e.ff, e.fp = t, t, nil, nil
        elseif v.state == "final" and #v.slots > 1 then
            e.fx, e.fa, e.fp = nil, nil, nil
            e.tm, e.s, e.e = Adv.legacyTime(entrySlots(e), nil, t)
        else return false, "back" end
        local okB, whyB = save("T", mine)
        if okB then events("observeId", id) end -- GF-013: the step back revokes
        return okB, whyB
    end
    if e.st == "x" or e.st == "c" then return false, "closed" end
    if action == "cancel" then e.st, e.sa, e.rs = "x", t, arg or "manual"
    elseif action == "done" then
        local v = Adv.get(id)
        if not (v and v.formed) then return false, "not-formed" end
        snapshot(e, v, t)
        e.st, e.sa = "c", t
        bump(e)
        Adv.addLog(e, "done")
    elseif action == "auto" then
        -- R-16.22 / R-16.23: detected here (the leader); 成團 and 成行 together.
        local v = Adv.get(id)
        if not v then return false, "unknown" end
        snapshot(e, v, t)
        e.fm = math.min(e.fm or t, t)
        e.st, e.sa, e.dt = "c", t, t
        bump(e)
        Adv.addLog(e, "done")
        -- GF-016: seen here, by the leader (Events.leaderEvidence); a copy of a
        -- member's detection (maintain) is not marked.
        events("markSelfDone", id, t)
    elseif action == "depart" then e.st, e.sa = "g", t
    elseif action == "finalize" then
        local slots = entrySlots(e)
        local found
        for _, sl in ipairs(slots) do if sl.id == arg then found = sl end end
        if not found then return false, "slot" end
        if e.ts == nil or e.ts == "" then e.ts = Adv.encodeTimes(slots) end
        e.fx, e.fa = arg, t
        e.tm, e.s, e.e = Adv.legacyTime(slots, arg, t)
    elseif action == "mode" then
        if arg == "c" and e.md ~= "c" then e.mc = t end
        if arg == "a" then e.mc = nil end
        e.md = arg == "c" and "c" or "a"
    elseif action == "uninvite" then
        -- GF-021-B (D-023): the invitation goes from dc and iv, as if it had never
        -- been sent (not a kick: no 被移出, nothing in kicked). Every version since
        -- 0.12 replays it the same. If their 接受 is still on its way, it no longer
        -- counts (the leader wins) and they are told 團長撤回了邀請.
        local v = Adv.get(id)
        if not Adv.invitedNow(v, arg) then return false, "not-invited" end
        local kept = {}
        for _, d in ipairs(Adv.decodeDecisions(e.dc, true)) do -- GF-056-A: an "m" stays
            if not (d.a == arg and d.k == "i") then kept[#kept + 1] = d
            else
                -- GF-031-A (R13-8): their own sign-up from before the invitation (they
                -- were kicked, then invited) must not count again once the invitation
                -- goes: the kick stays, at the invitation's time.
                for _, x in ipairs(listOf(arg, "A")) do
                    if x.id == id and (x.ac == "ap" or x.ac == "ia") and (x.at or 0) < d.t then
                        kept[#kept + 1] = { a = arg, k = "k", t = d.t }
                        break
                    end
                end
            end
        end
        e.dc = Adv.encodeDecisions(kept)
        local iv = Adv.decodePairs(e.iv)
        iv[arg] = nil
        e.iv = Adv.encodePairs(iv)
    elseif action == "kick" or action == "approve" or action == "invite" then
        if action == "invite" then
            -- GF-021-B (D-023 防騷擾): at most 剩餘座位 + 5 unanswered invitations.
            local v = Adv.get(id)
            if v and not Adv.invitedNow(v, arg) and Adv.inviteRoom(v) <= 0 then return false, "limit" end
        end
        local list = Adv.decodeDecisions(e.dc, true) -- GF-056-A: others' "m" stay
        local k = action == "kick" and "k" or action == "approve" and "p" or "i"
        local kept = {}
        -- Contract: one decision per worker (the last one); the game replays the same.
        for _, d in ipairs(list) do if d.a ~= arg then kept[#kept + 1] = d end end
        kept[#kept + 1] = { a = arg, k = k, t = t }
        e.dc = Adv.encodeDecisions(kept)
        Adv.pruneAddRoles(e) -- GF-056-A: mr only lists people with an "m"
        -- R-16.5: the slots an invitation is for (0.12.x ignores iv).
        local iv = Adv.decodePairs(e.iv)
        iv[arg] = (action == "invite" and extra and #extra > 0) and Adv.encodeIds(extra) or nil
        e.iv = Adv.encodePairs(iv)
    else return false, "action" end
    local okL, whyL = save("T", mine)
    if okL then events("observeId", id) end -- GF-013
    return okL, whyL
end

---------------------------------------------------------------------------
-- GF-021-B (D-023; research GF-021-A §5): 主動邀請 from my own ticket.
-- Three ways in: the guild roster, a typed name, 最近冒險夥伴 (GF-021-C: the
-- partner book comes later; Adv.recentPartners is its empty place). One wire
-- format: the leader's dc "i" and iv, as since 0.12 (nothing new on the wire).
-- 撤回 before an answer takes the "i" out again (Adv.leader "uninvite").
-- Has this person the toolkit (§5.2)?
--   yes   heard their toolkit data within 14 days: only the invitation
--   maybe a guild member, nothing heard for 14 days: the invitation and a ready whisper
--   no    not in the guild: only the ready whisper (冒險單只限公會成員)
-- The whisper is only put in the chat box: the player presses Enter (or ESC).
-- Nothing here runs by itself: every step is a click (no event, no timer, nothing each frame).
---------------------------------------------------------------------------
Adv.INVITE_EXTRA = 5             -- unanswered invitations: at most the open seats + 5
Adv.TOOLKIT_FRESH = 14 * 86400   -- §5.2: toolkit data this recent = has the toolkit
Adv.INVITE_WHY = {
    unknown = "找不到這個名字",
    ["not-member"] = "冒險單只限公會成員",
    self = "這是你自己",
    closed = "只有招募中或已定案的冒險單可以邀請",
    invited = "已經邀請了，等對方回應",
    already = "已經在這張冒險單上",
    limit = "未回應的邀請太多了，請先撤回幾個",
    ambiguous = "有好幾位會友叫這個名字，請打完整名字（名字 姓氏）",
}
Adv.REACH_NAME = { yes = "有裝工具箱", maybe = "不確定有沒有裝工具箱", no = "不是公會成員" }
Adv.ROLE_WORD = { t = "坦克", h = "補師", d = "輸出" }
Adv.WHISPER_MAX = 240 -- bytes; the game's chat line takes 255

function Adv.invitedNow(v, a)
    for _, i in ipairs(v and v.invited or {}) do if i.a == a then return i end end
    return nil
end
function Adv.onTicket(v, a)
    if v and v.leader == a then return true end
    for _, list in ipairs({ v and v.members or {}, v and v.waitlist or {}, v and v.pending or {} }) do
        for _, x in ipairs(list) do if x.a == a then return true end end
    end
    return false
end
function Adv.inviteLimit(v) return (v and v.left or 0) + Adv.INVITE_EXTRA end
function Adv.inviteRoom(v) return Adv.inviteLimit(v) - #(v and v.invited or {}) end
-- 招募中 or 已定案, mine.
function Adv.canInviteTo(v)
    return v ~= nil and v.leader == me() and not v.closed and not v.departed
        and (v.state == "open" or v.state == "final")
end

-- A guild member by name. Forever names are 「名字 姓氏」 (the roster: 「名字 姓氏-伺服器」).
-- Best match first: the full name, the name without the server, then only the
-- 名字 (the first word). Returns member, author; or nil, nil, the names that
-- matched when more than one did (GF-021-B review: ask for the whole name).
function Adv.findMember(name)
    name = str(name):match("^%s*(.-)%s*$")
    if name == "" then return nil end
    local snap = ns.Roster and ns.Roster.current and ns.Roster.current()
    if not (snap and snap.members) then return nil end
    local key = ns.keyName(name)
    local hasRealm = name:find("-", 1, true) ~= nil
    local tiers = { {}, {}, {} } -- full, without the server, 名字 only
    for _, m in ipairs(snap.members) do
        local a = m.guid and S().authorOf(m.guid)
        if a then
            local short = ns.keyName(ns.shortName(m.name))
            if ns.keyName(m.name) == key then tiers[1][#tiers[1] + 1] = { m, a }
            elseif not hasRealm and short == key then tiers[2][#tiers[2] + 1] = { m, a }
            elseif not hasRealm and not key:find("%s") and short:match("^(%S+)%s") == key then
                tiers[3][#tiers[3] + 1] = { m, a }
            end
        end
    end
    for _, list in ipairs(tiers) do
        if #list == 1 then return list[1][1], list[1][2] end
        if #list > 1 then
            local names = {}
            for _, x in ipairs(list) do names[#names + 1] = ns.shortName(x[1].name) end
            table.sort(names)
            return nil, nil, names
        end
    end
    return nil
end

-- When we last heard this author's toolkit (server time, or nil): their shared
-- records (by them, not passed on by someone else) or their adventure records.
function Adv.toolkitSeen(a)
    local newest
    local function see(at) if type(at) == "number" and (not newest or at > newest) then newest = at end end
    local recs = S().records and S().records(a)
    local skew = (ns.num((ns.call(GetServerTime))) or ns.now()) - ns.now()
    for _, r in pairs(type(recs) == "table" and recs or {}) do
        if type(r) == "table" then
            see(r.t)
            if r.heardAt and (r.fromAuthor == nil or r.fromAuthor == a) then see(r.heardAt + skew) end
        end
    end
    for _, g in ipairs({ "T", "W", "A" }) do
        local r = led:get(a, g)
        if r then see(r.t) end
    end
    return newest
end
function Adv.reach(a, t)
    if not (a and S().memberFor(a)) then return "no" end
    if a == me() then return "yes" end
    local seen = Adv.toolkitSeen(a)
    if seen and (t or now()) - seen <= Adv.TOOLKIT_FRESH then return "yes" end
    return "maybe"
end

-- What inviting who (a name, or { a = author }) to my ticket v would do:
-- { a, member, name, reach, can (send the invitation), whisper (open one),
--   why (Adv.INVITE_WHY key when it cannot), refused (they said no at) }.
function Adv.inviteCheck(v, who, t)
    local out = {}
    local m, a
    if type(who) == "table" then
        a = who.a
        m = a and S().memberFor(a)
        out.name = (m and m.name) or who.name
    else
        out.name = str(who):match("^%s*(.-)%s*$")
        local same
        m, a, same = Adv.findMember(out.name)
        if m then out.name = m.name end
        if same then out.why, out.same = "ambiguous", same; return out end
    end
    out.a, out.member = a, m
    if not out.name or out.name == "" then out.why = "unknown"; return out end
    if a and a == me() then out.why = "self"; return out end
    if not Adv.canInviteTo(v) then out.why = "closed"; return out end
    if not m then out.reach, out.why, out.whisper = "no", "not-member", true; return out end
    out.reach = Adv.reach(a, t)
    if Adv.invitedNow(v, a) then out.why = "invited"; return out end
    if Adv.onTicket(v, a) then out.why = "already"; return out end
    out.whisper = out.reach ~= "yes"
    if Adv.inviteRoom(v) <= 0 then out.why = "limit"; return out end
    out.can = true
    out.refused = v.refused and v.refused[a] or nil
    return out
end

local function plainText(s)
    return (tostring(s or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end
local function cutUtf8(s, n)
    if #s <= n then return s end
    s = s:sub(1, n)
    return (s:gsub("[\192-\255][\128-\191]*$", ""))
end
-- §5.2: 「嗨！我開了「死亡礦井 今晚 21:00」的冒險單，缺補師，要一起嗎？」 from
-- the ticket (destination, time, the open seats). No link, no addon code.
function Adv.inviteWhisperText(v)
    local U = ns.AdventureUI
    local dest = plainText((U and U.destText) and U.destText(v) or (v.dungeon or v.zone or ""))
    if dest == "" then dest = "冒險" end
    local when = ""
    local sl = v.slot or (v.slots and v.slots[1])
    if sl and U and U.slotText then
        when = plainText(U.slotText(sl))
        if not v.slot and #v.slots > 1 then when = when .. string.format(" 等 %d 個時段", #v.slots) end
    end
    local need = {}
    local seats = v.seats or {}
    if seats.any then
        if seats.any > 0 then need[#need + 1] = string.format("還缺 %d 人", seats.any) end
    else
        for _, r in ipairs(Adv.ROLES) do
            local n = seats[r] or 0
            if n == 1 then need[#need + 1] = Adv.ROLE_WORD[r]
            elseif n > 1 then need[#need + 1] = string.format("%s %d 位", Adv.ROLE_WORD[r], n) end
        end
        if #need > 0 then need[1] = "缺" .. need[1] end
    end
    local tail = (#need > 0 and (table.concat(need, "、") .. "，") or "") .. "要一起嗎？"
    local function build(d, w) return "嗨！我開了「" .. d .. (w ~= "" and (" " .. w) or "") .. "」的冒險單，" .. tail end
    local text = build(dest, when)
    if #text > Adv.WHISPER_MAX then text = build(dest, "") end
    if #text > Adv.WHISPER_MAX then text = build(cutUtf8(dest, Adv.WHISPER_MAX - #build("", "")), "") end
    return text
end

-- The name to whisper: a guild member's best form (Share.whisperName), else as typed.
function Adv.whisperTarget(c)
    local name = str(c and c.name)
    if c and c.member and S().whisperName then name = S().whisperName(name) or name end
    return name
end
-- Open a whisper to name with text in the box; never sends it (the player
-- presses Enter). GF-021-B review: Forever names have a space (「名字 姓氏」), so
-- the game's SendTellWithMessage first (as OrdersUI.whisperOther); 「/w 名字 句子」
-- only for a name without a space (the game would cut it at the space); last,
-- only the whisper box (no sentence). Returns true and "text" / "name", or false.
local function chatFn(modern, legacy)
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil[modern]) == "function" then return ChatFrameUtil[modern] end
    if type(_G[legacy]) == "function" then return _G[legacy] end
    return nil
end
Adv.lastWhisper = nil
function Adv.openWhisper(name, text)
    name, text = str(name):match("^%s*(.-)%s*$"), str(text)
    if name == "" then return false end
    Adv.lastWhisper = { name = name, text = text }
    local withText = chatFn("SendTellWithMessage", "ChatFrame_SendTellWithMessage")
    if withText and pcall(withText, name, text) then return true, "text" end
    if not name:find("%s") then
        local open = chatFn("OpenChat", "ChatFrame_OpenChat")
        if open and pcall(open, "/w " .. name .. " " .. text) then return true, "text" end
    end
    local tell = chatFn("SendTell", "ChatFrame_SendTell")
    if tell and pcall(tell, name) then return true, "name" end
    return false
end
-- What to say after Adv.openWhisper (plain words for the owner).
Adv.WHISPER_SAY = {
    text = "密語已打好，請自己按 Enter 送出（按 ESC 不送）",
    name = "已打開密語框，但沒辦法幫你填好句子，請自己打字後按 Enter",
    fail = "這個遊戲版本打不開密語框，請自己用 /w 加名字密語對方",
}

-- Invite after Adv.inviteCheck (the UI asks first when c.refused): the
-- invitation (yes / maybe), and the ready whisper (maybe / no).
-- slots: the slot ids (nil: the finalized one, else every slot).
function Adv.invitePerson(v, c, slots)
    local res = {}
    if not c then return res end
    if c.can then
        if not slots then
            slots = {}
            if v.final then slots[1] = v.final
            elseif #(v.slots or {}) > 1 then for _, sl in ipairs(v.slots) do slots[#slots + 1] = sl.id end end
            if #slots == 0 then slots = nil end
        end
        local okI, why = Adv.leader(v.id, "invite", c.a, slots)
        res.invited, res.why = okI, why
        if not okI then return res end
    end
    if c.whisper and (c.can or c.why == "not-member") then
        local okW, how = Adv.openWhisper(Adv.whisperTarget(c), Adv.inviteWhisperText(v))
        res.whisper, res.whisperHow = okW, okW and how or "fail"
    end
    return res
end

---------------------------------------------------------------------------
-- GF-056-A (GF-054-A §3.6, §5.8 batch 1-0): the leader adds people to the
-- roster of their own raid ticket by hand (the people need no toolkit).
-- On the wire: the leader's dc gets an "m" (one decision per person, as
-- before: an "m" takes a "k"'s place and a "k" an "m"'s), and mr their role
-- ("a:h", "b" = 團長放在候補). 0.16.66 drops the "m" (Adv.decodeDecisions)
-- and keeps mr as text: those people are not on the ticket there (said once
-- before the first add). Only the leader of the ticket adds (團本管理者 is 1A).
-- Undo: 移出; 復原 takes back the last ADD_UNDO_MAX adds / changes / removals
-- of this login, one at a time (each puts that person's decision and role back).
---------------------------------------------------------------------------
Adv.ADD_UNDO_MAX = 30
Adv.ADD_MAX = 40 -- people with an "m" on one ticket (the largest raid)
Adv.ADD_BIG = 10000 -- bytes of my T: past this the window says to clear ended tickets (the cap is 12,000)
Adv.ADD_WHY = {
    unknown = "找不到這個名字",
    ["not-member"] = "只能加公會名冊上的人",
    self = "這是你自己",
    closed = "這張團本單已經結束，不能加人",
    raid = "只有團本單可以加人",
    mine = "只有開這張單的團長可以加人",
    already = "已經在這張單上",
    many = "這張單加的人已經到上限",
    role = "職責要是坦、補或輸出",
    ["not-added"] = "這個人不是團長加的",
    full = "團長的冒險單資料太多，請先清掉結束的單",
}
Adv.addUndo = {} -- [ticket id] = { { a, dec, mr } } (this login)

-- mr keeps only people with an "m" in dc.
function Adv.pruneAddRoles(e)
    local roles = Adv.decodeAddRoles(e.mr)
    local has = {}
    for _, d in ipairs(Adv.decodeDecisions(e.dc, true)) do if d.k == "m" then has[d.a] = true end end
    for a in pairs(roles) do if not has[a] then roles[a] = nil end end
    e.mr = Adv.encodeAddRoles(roles)
end

function Adv.isRaidTicket(v)
    return v ~= nil and v.dungeon ~= nil and ns.AdventureData.category(v.dungeon) == "raid"
end
-- Why I cannot add to v now (an ADD_WHY key), or nil.
function Adv.addBlocked(v)
    if not v then return "unknown" end
    if v.leader ~= me() then return "mine" end
    if not Adv.isRaidTicket(v) then return "raid" end
    if v.closed or v.departed then return "closed" end -- 招募中, 已定案 and 成團 (a raid fills its bench late)
    return nil
end
function Adv.canAddTo(v) return Adv.addBlocked(v) == nil end

-- Where a is on v: "m" seated, "w" waiting, "p" pending, "i" invited, or nil.
function Adv.placeOn(v, a)
    for _, x in ipairs(v and v.members or {}) do if x.a == a then return "m", x end end
    for _, x in ipairs(v and v.waitlist or {}) do if x.a == a then return "w", x end end
    for _, x in ipairs(v and v.pending or {}) do if x.a == a then return "p", x end end
    if Adv.invitedNow(v, a) then return "i" end
    return nil
end

-- The role to suggest for a (職責定位, else 輸出).
function Adv.addRoleFor(a)
    local guid = a and S().guidOf(a)
    local P = ns.Profile
    if guid and P and P.ticketRoles then
        local ok, main = pcall(P.ticketRoles, guid)
        if ok and (main == "t" or main == "h" or main == "d") then return main end
    end
    return "d"
end

-- What adding a (author) to v would do: { a, member, name, can, why, place
-- ("w" / "p" / "i": they signed up or were invited: 核准入座), reach, left
-- (they left by themselves after an earlier add), role }.
function Adv.addCheck(v, a)
    local out = { a = a }
    local m = a and S().memberFor(a)
    out.member, out.name = m, m and m.name or nil
    out.why = Adv.addBlocked(v)
    if out.why then return out end
    if not m then out.why = a and "not-member" or "unknown"; return out end
    if a == me() then out.why = "self"; return out end
    local place = Adv.placeOn(v, a)
    if place == "m" then out.why = "already"; return out end
    local n = 0
    for _ in pairs(v.added or {}) do n = n + 1 end
    if n >= Adv.ADD_MAX and not (v.added or {})[a] then out.why = "many"; return out end
    out.place, out.reach, out.left = place, Adv.reach(a), v.selfLeft and v.selfLeft[a] or nil
    out.role = Adv.addRoleFor(a)
    out.can = true
    return out
end

-- One person's decision (dc) and mr on my ticket id: fn(dec, mr) returns the new
-- ones (dec nil = none). Saved once; the old ones go on the 復原 list unless noUndo.
local function setDecision(id, a, fn, noUndo)
    local mine = listOf(me(), "T")
    local e = findIn(mine, id)
    if not e then return false, "unknown" end
    local list = Adv.decodeDecisions(e.dc, true)
    local roles = Adv.decodeAddRoles(e.mr)
    local prev
    for _, d in ipairs(list) do if d.a == a then prev = d end end
    local prevMr = roles[a]
    local dec, mr = fn(prev, prevMr)
    local kept = {}
    for _, d in ipairs(list) do if d.a ~= a then kept[#kept + 1] = d end end
    if dec then kept[#kept + 1] = { a = a, k = dec.k, t = dec.t } end
    e.dc = Adv.encodeDecisions(kept)
    roles[a] = mr
    e.mr = Adv.encodeAddRoles(roles)
    Adv.pruneAddRoles(e)
    if dec and dec.k ~= "i" then
        local iv = Adv.decodePairs(e.iv)
        iv[a] = nil
        e.iv = Adv.encodePairs(iv)
    end
    local ok, why = save("T", mine)
    if not ok then return false, why end
    events("observeId", id) -- GF-013
    if not noUndo then
        local st = Adv.addUndo[id] or {}
        Adv.addUndo[id] = st
        st[#st + 1] = { a = a, dec = prev and { k = prev.k, t = prev.t } or nil, mr = prevMr }
        while #st > Adv.ADD_UNDO_MAX do table.remove(st, 1) end
    end
    return true
end

-- Add a to my raid ticket id with role (t / h / d); bench = 放候補 (never refilled by itself).
function Adv.leaderAdd(id, a, role, bench)
    if not (role == "t" or role == "h" or role == "d") then return false, "role" end
    local c = Adv.addCheck(Adv.get(id), a)
    if not c.can then return false, c.why end
    local t = now()
    return setDecision(id, a, function() return { k = "m", t = t }, { role = role, bench = bench and true or nil } end)
end

-- Change a person I added: change = { role = "t"|"h"|"d" } and / or { bench = true|false }.
-- The add keeps its time (their own 退出 after it still counts).
function Adv.leaderAddChange(id, a, change)
    local v = Adv.get(id)
    local why = Adv.addBlocked(v)
    if why then return false, why end
    if not (v.added and v.added[a]) then return false, "not-added" end
    if change.role and not (change.role == "t" or change.role == "h" or change.role == "d") then return false, "role" end
    return setDecision(id, a, function(dec, mr)
        if not (dec and dec.k == "m") then return dec, mr end
        local x = { role = change.role or (mr and mr.role) or "d", bench = mr and mr.bench or nil }
        if change.bench ~= nil then x.bench = change.bench and true or nil end
        return dec, x
    end)
end

-- 移出 a person I added: a kick, as the ticket's own 移出 (their "m" goes).
function Adv.leaderAddRemove(id, a)
    local v = Adv.get(id)
    local why = Adv.addBlocked(v)
    if why then return false, why end
    if not (v.added and v.added[a]) then return false, "not-added" end
    local t = now()
    return setDecision(id, a, function() return { k = "k", t = t }, nil end)
end

function Adv.canAddUndo(id) return Adv.addUndo[id] ~= nil and #Adv.addUndo[id] > 0 end
-- 復原: the last add / change / removal on ticket id comes back as it was.
function Adv.addUndoLast(id)
    local st = Adv.addUndo[id]
    if not st or #st == 0 then return false, "none" end
    local v = Adv.get(id)
    local why = Adv.addBlocked(v)
    if why then return false, why end
    local x = st[#st]
    local ok, w = setDecision(id, x.a, function() return x.dec, x.mr end, true)
    if ok then table.remove(st) end
    return ok, w, x.a
end

---------------------------------------------------------------------------
-- GF-060-A (GF-054-A §3.6, §5.8b, batch 1A; owner §8 第 7、8 題): a 團本管理者
-- (RaidWish.Rank, RMS) adds guild members to any leader's raid ticket. The
-- adds are the manager's own GFTKS record (RMA1..RMA4), replayed with the
-- ticket on every computer (Adv.view, opts.managed); the leader's own
-- decisions win (after the leader's 移出 a manager cannot add them back:
-- "kicked"). A manager changes or takes out only people managers added.
-- 復原: the last ADD_UNDO_MAX steps of this login, per ticket. The leader's
-- side: 「改成我加的」 (the person becomes 團長加的, an "m" in dc) and 移出
-- (a kick through the same 復原 list as GF-056-A).
---------------------------------------------------------------------------
Adv.MGR_WHY = {
    manager = "只有團本管理者可以在別人的團本單加人",
    kicked = "團長已移出，請跟團長確認",
    ["not-managed"] = "這個人不是團本管理者加的",
    leader = "這是你自己的單，用團長加人",
}
for k, v in pairs(Adv.MGR_WHY) do Adv.ADD_WHY[k] = Adv.ADD_WHY[k] or v end
Adv.mgrUndo = {} -- [ticket id] = { { a, prev } } (this login)

local function RWm() return ns.RaidWish end
-- Why I cannot add to someone else's raid ticket v as 團本管理者 (an ADD_WHY key), or nil.
function Adv.mgrBlocked(v)
    if not v then return "unknown" end
    if v.leader == me() then return "leader" end
    if not Adv.isRaidTicket(v) then return "raid" end
    if v.closed or v.departed then return "closed" end
    if not (RWm() and RWm().Rank.isManager()) then return "manager" end
    return nil
end
function Adv.canMgrAdd(v) return Adv.mgrBlocked(v) == nil end

function Adv.mgrAddCheck(v, a)
    local out = { a = a }
    local m = a and S().memberFor(a)
    out.member, out.name = m, m and m.name or nil
    out.why = Adv.mgrBlocked(v)
    if out.why then return out end
    if not m then out.why = a and "not-member" or "unknown"; return out end
    if a == me() then out.why = "self"; return out end
    if a == v.leader then out.why = "already"; return out end
    if v.mgrBlocked and v.mgrBlocked[a] or v.kicked[a] then out.why = "kicked"; return out end
    local place = Adv.placeOn(v, a)
    if place == "m" or (v.added and v.added[a]) then out.why = "already"; return out end
    local n = 0
    for _ in pairs(v.managed or {}) do n = n + 1 end
    if n >= Adv.ADD_MAX and not (v.managed or {})[a] then out.why = "many"; return out end
    out.place, out.reach, out.left = place, Adv.reach(a), v.selfLeft and v.selfLeft[a] or nil
    out.role = Adv.addRoleFor(a)
    out.can = true
    return out
end

local function mgrWrite(id, a, e)
    local prev = RWm().myAdd(id, a)
    local st = Adv.mgrUndo[id] or {}
    Adv.mgrUndo[id] = st
    st[#st + 1] = { a = a, prev = prev and { k = prev.k, r = prev.r, b = prev.b, t = prev.t } or nil }
    while #st > Adv.ADD_UNDO_MAX do table.remove(st, 1) end
    RWm().setAdd(id, a, e)
    events("observeId", id)
    return true
end

function Adv.mgrAdd(id, a, role, bench)
    if not (role == "t" or role == "h" or role == "d") then return false, "role" end
    local c = Adv.mgrAddCheck(Adv.get(id), a)
    if not c.can then return false, c.why end
    return mgrWrite(id, a, { k = "m", r = role, b = bench and true or nil })
end

-- A person a manager added (v.managed): change = { role } and / or { bench }. The
-- add keeps its time (their own 退出 after it still counts): my own entry keeps
-- its t; another manager's is replaced one second after theirs.
function Adv.mgrChange(id, a, change)
    local v = Adv.get(id)
    local why = Adv.mgrBlocked(v)
    if why then return false, why end
    local x = v.managed and v.managed[a]
    if not x then return false, "not-managed" end
    if change.role and not (change.role == "t" or change.role == "h" or change.role == "d") then return false, "role" end
    local b = x.bench
    if change.bench ~= nil then b = change.bench and true or nil end
    local keep = x.by == me() and x.at or (x.at + 1)
    return mgrWrite(id, a, { k = "m", r = change.role or x.role, b = b, keepT = keep })
end

function Adv.mgrRemove(id, a)
    local v = Adv.get(id)
    local why = Adv.mgrBlocked(v)
    if why then return false, why end
    local x = v.managed and v.managed[a]
    if not x then return false, "not-managed" end
    return mgrWrite(id, a, { k = "x", r = x.role, keepT = math.max(now(), x.at + 1) })
end

function Adv.canMgrUndo(id) return Adv.mgrUndo[id] ~= nil and #Adv.mgrUndo[id] > 0 end
function Adv.mgrUndoLast(id)
    local st = Adv.mgrUndo[id]
    if not st or #st == 0 then return false, "none" end
    local why = Adv.mgrBlocked(Adv.get(id))
    if why then return false, why end
    local x = table.remove(st)
    RWm().setAdd(id, x.a, x.prev and { k = x.prev.k, r = x.prev.r, b = x.prev.b, keepT = x.prev.t } or nil)
    return true, nil, x.a
end

-- The leader: keep a person a manager added (still counting, or lapsed) as 團長加的.
function Adv.leaderAdopt(id, a)
    local v = Adv.get(id)
    local why = Adv.addBlocked(v)
    if why then return false, why end
    local x = (v.managed and v.managed[a]) or (v.lapsed and v.lapsed[a])
    if not x then return false, "not-managed" end
    local role = x.role or x.r or "d"
    local bench = x.bench
    if bench == nil then bench = x.b end
    local t = now()
    return setDecision(id, a, function() return { k = "m", t = t }, { role = role, bench = bench and true or nil } end)
end
-- The leader takes out a person a manager added (a kick; 復原 takes it back).
function Adv.leaderRemoveManaged(id, a)
    local v = Adv.get(id)
    local why = Adv.addBlocked(v)
    if why then return false, why end
    if not (v.managed and v.managed[a]) then return false, "not-managed" end
    local t = now()
    return setDecision(id, a, function(dec, mr) return { k = "k", t = t }, nil end)
end
-- { [manager] = { people } } of entries that stopped counting (the leader's notice).
function Adv.lapsedBy(v)
    local out = {}
    for a, e in pairs(v and v.lapsed or {}) do
        out[e.by] = out[e.by] or {}
        table.insert(out[e.by], a)
    end
    return out
end

-- How full my T record is (bytes; the cap is 12,000).
function Adv.myTicketBytes()
    local rec = led:get(me(), "T")
    return rec and #rec.v or 0
end

-- GF-021-C fills this (最近冒險夥伴, guild members first); empty until then.
function Adv.recentPartners() return {} end

-- GF-002-G (owner: 「已建立冒險單要可編輯」): change my open ticket. Admitted
-- people stay; the view replays every application against the new seats,
-- so with fewer seats the latest ones (by application time) become waiting.
-- ed = the edit time: members and waiting people get a ❗ (Adv.attention).
-- GF-002-H: slots keep their ids (R-16.4); a removed slot takes its signups along,
-- and a removed finalized slot is no longer finalized.
function Adv.editTicket(id, o)
    local mine = listOf(me(), "T")
    local e = findIn(mine, id)
    if not e then return false, "unknown" end
    if e.st == "x" or e.st == "c" then return false, "closed" end
    if not o.dungeon and not (o.quests and #o.quests > 0) and not Adv.cleanZone(o.zone) then return false, "no-destination" end
    local t = now()
    local slots, why = Adv.cleanSlots(o, t, entrySlots(e))
    if not slots then return false, why end
    local qs = {}
    for i, q in ipairs(o.quests or {}) do if i <= Adv.MAX_QUESTS then qs[#qs + 1] = tostring(q) end end
    e.ds, e.qs = o.dungeon or "", table.concat(qs, ".")
    e.ql = Adv.encodeQuestLevels(qs, Adv.questLog()) or e.ql
    e.qn = Adv.encodeQuestNames(qs, Adv.questLog()) or (#qs > 0 and e.qn or nil)
    e.zn = (not o.dungeon) and Adv.cleanZone(o.zone) or nil
    e.qe = Adv.encodeGroupQuests(qs, Adv.questLog()) or (#qs > 0 and e.qe or nil)
    local keep = false
    for _, sl in ipairs(slots) do if sl.id == e.fx then keep = true end end
    if not keep then e.fx, e.fa = nil, nil end
    e.ts = Adv.encodeTimes(slots)
    e.tm, e.s, e.e = Adv.legacyTime(slots, e.fx, t)
    if not o.slots and o.timeMode then e.tm = o.timeMode end
    e.rt, e.rh, e.rd = Adv.cleanCount(o.roles and o.roles.t, "rt"), Adv.cleanCount(o.roles and o.roles.h, "rh"),
        Adv.cleanCount(o.roles and o.roles.d, "rd") -- GF-073-A
    e.sz = (not o.dungeon) and Adv.cleanCount(o.size or 5, "sz") or nil
    e.tg = o.tags or 0
    e.nt = Adv.cleanNote(o.note)
    local mode = o.mode == "c" and "c" or "a"
    if mode == "c" and e.md ~= "c" then e.mc = t end
    if mode == "a" then e.mc = nil end
    e.md = mode
    e.ed = t
    if o.scope ~= nil and Adv.xgOn() then e.xg = Adv.xgScopeField(o) end -- GF-035-D
    if e.xg == "1" and Adv.xgOn() and not Adv.xgNoteOK(o.note) then return false, "xg-note" end
    return save("T", mine)
end

-- Worker actions on ticket id: "apply", "withdraw", "accept" (an invitation), "refuse".
-- GF-002-H (R-16.5): slots = the slot ids I can make (apply; default: the finalized
-- one, else every slot; accept: the invited ones). Applying again while in
-- with fewer slots keeps my place; with a new slot it counts from now.
function Adv.worker(id, action, slots)
    local list = listOf(me(), "A")
    local e = findIn(list, id)
    local code = ({ apply = "ap", withdraw = "wd", accept = "ia", refuse = "ir" })[action]
    if not code then return false, "action" end
    local v = Adv.get(id)
    if (action == "apply" or action == "accept") and (not v or v.closed or v.departed) then return false, "closed" end
    local w = listOf(me(), "W")[1]
    local main, alt
    if w then main, alt = w.rm, w.ra end
    if not main then
        local _, token = ns.call(UnitClass, "player")
        main, alt = Adv.myRoles(token)
    end
    local t = now()
    local sx
    if code == "ap" or code == "ia" then
        sx = slots
        if not sx and code == "ia" then
            for _, i in ipairs(v.invited) do if i.a == me() then sx = i.slots end end
        end
        if not sx then
            sx = {}
            if v.final then sx[1] = v.final else for _, sl in ipairs(v.slots) do sx[#sx + 1] = sl.id end end
        end
        if #sx == 0 then return false, "slots" end
        if e and code == "ap" and (e.ac == "ap" or e.ac == "ia") then
            -- Dropping slots keeps my place; adding one puts me at the back (nobody
            -- who already had a seat for that slot loses it to an older signup).
            local before = Adv.decodeIds(e.sx)
            local added = false
            for _, i in ipairs(sx) do if before and not before[i] then added = true end end
            e.sx, e.su = Adv.encodeIds(sx), t
            if not added then
                local okS, whyS = save("A", list)
                if okS then events("observeId", id) end -- GF-013
                return okS, whyS
            end
        end
    end
    if not e then e = { id = id }; list[#list + 1] = e end
    if code == "ap" or code == "ia" then e.ap, e.ak, e.sx, e.su = t, code, Adv.encodeIds(sx), t
    elseif not (e.ac == "ap" or e.ac == "ia") then e.ap, e.ak = nil, nil end -- nothing to withdraw from
    e.ac, e.at, e.ro, e.rb = code, t, main, alt or ""
    local okW, whyW = save("A", list)
    if okW then events("observeId", id) end -- GF-013
    return okW, whyW
end

-- R-5.1 – R-5.4: my worker ticket. o = { dungeons = {ids}, quests = {ids}, allQuests, main, alt, slots, hours }.
-- GF-002-H: up to 5 slots { id, now, s, d } (sv); sl keeps the 0.12.x shape.
function Adv.setWorker(o)
    local prevW = listOf(me(), "W")[1] -- GF-013: a new worker ticket is a new order
    if not o then
        local okN, whyN = save("W", {})
        if okN then events("onWorkerSaved", prevW, nil) end
        return okN, whyN
    end
    local t = now()
    local slots = Adv.cleanSlots({ slots = (o.slots and #o.slots > 0) and o.slots or { { now = true } } }, t)
        or { { id = 1, now = true, s = t } }
    local legacy = {}
    for _, sl in ipairs(slots) do
        if sl.now then legacy[#legacy + 1] = { now = true }
        else legacy[#legacy + 1] = { s = sl.s, e = sl.s + (sl.d or 3600) } end
    end
    local qs = {}
    for _, q in ipairs(o.quests or {}) do qs[#qs + 1] = tostring(q) end
    local e = { id = "w", cr = t, ds = table.concat(o.dungeons or {}, "."), qs = table.concat(qs, "."),
        qa = o.allQuests and "1" or nil, rm = o.main or "d", ra = o.alt or "", sl = Adv.encodeSlots(legacy),
        qn = Adv.encodeQuestNames(qs, Adv.questLog()), qc = o.allQuests and Adv.questCount() or nil,
        -- GF-002-J (R-17.21): whole zones, and the zones of the chosen quests (in-game only).
        zs = Adv.encodeZones(o.zones), qz = Adv.encodeZones(Adv.questZones(qs, Adv.questLog())),
        sv = Adv.encodeTimes(slots), ex = t + (o.hours or 24) * 3600, st = "o", sa = t }
    local okW, whyW = save("W", { e })
    if okW then events("onWorkerSaved", prevW, e) end -- GF-013
    return okW, whyW
end

-- R-5.4: removing my worker ticket also withdraws my open applications.
function Adv.removeWorker()
    local acts = listOf(me(), "A")
    local t = now()
    for _, e in ipairs(acts) do if e.ac == "ap" or e.ac == "ia" then e.ap, e.ak = e.at, e.ac; e.ac, e.at = "wd", t end end
    save("A", acts)
    local okR, whyR = save("W", {})
    if okR then events("onWorkerSaved", nil, nil) end -- GF-013: the order ends
    return okR, whyR
end

-- GF-002-I (R-17.9): is this worker ticket over? 24 hours (ex), or every slot ended
-- (a 現在 slot without a length only ends with ex).
function Adv.workerOver(e, t)
    t = t or now()
    if (e.ex or 0) <= t then return true end
    local slots = Adv.workerSlots(e)
    if #slots == 0 then return false end
    for _, sl in ipairs(slots) do
        local fin = Adv.slotEnd(sl)
        if not fin or fin > t then return false end
    end
    return true
end

-- R-17.9: withdraw my signups that are still waiting (pending or on a waitlist), with a
-- reason the leader sees (wr = "x": the worker ticket expired). Seats I hold stay mine.
function Adv.withdrawWaiting(reason)
    local my = me()
    local acts = listOf(my, "A")
    local t = now()
    local n = 0
    for _, e in ipairs(acts) do
        if e.ac == "ap" or e.ac == "ia" then
            local v = Adv.get(e.id)
            local waiting = false
            for _, list in ipairs(v and { v.pending, v.waitlist } or {}) do
                for _, x in ipairs(list) do if x.a == my then waiting = true end end
            end
            if waiting and not v.closed then
                e.ap, e.ak = e.ap or e.at, e.ac
                e.ac, e.at, e.wr = "wd", t, reason
                n = n + 1
            end
        end
    end
    if n > 0 then save("A", acts) end
    return n
end

function Adv.myWorker()
    local e = listOf(me(), "W")[1]
    if not e then return nil end
    local ds, qs = {}, {}
    for _, d in ipairs(splitDots(e.ds)) do ds[#ds + 1] = d end
    for _, q in ipairs(splitDots(e.qs)) do qs[#qs + 1] = tonumber(q) or q end
    return { dungeons = ds, quests = qs, allQuests = e.qa == "1", main = e.rm, alt = e.ra ~= "" and e.ra or nil,
        slots = Adv.workerSlots(e), expires = e.ex, questNames = Adv.decodeQuestNames(e.qn), questCount = e.qc,
        zones = Adv.decodeZones(e.zs), -- GF-002-J (R-17.21): whole zones
        -- GF-002-I (R-17.10): 已結案, kept 1 day for 重開 (nobody else sees it).
        closed = e.st == "x" or nil, closedAt = e.st == "x" and e.sa or nil }
end

-- R-5.2: edit one piece and keep the rest.
function Adv.editWorker(change)
    local w = Adv.myWorker() or { dungeons = {}, quests = {}, slots = { { now = true } } }
    change(w)
    w.hours = math.max(1, math.floor(((w.expires or (now() + 86400)) - now()) / 3600 + 0.5))
    return Adv.setWorker(w)
end

-- R-5.2: quests that left my log (done, abandoned) are removed from my worker ticket.
-- GF-002-I (R-17.18, spec §17.6): so are quests whose objectives are complete (ready to turn in).
-- GF-FIX-D (review 中-12): an unknown log (not loaded yet: empty, nothing seen in
-- it this session, no quest removed or turned in) removes nothing and sends nothing.
-- known = questLog()'s third value; without it, an empty set must be known loaded.
function Adv.syncQuests(logSet, known)
    if type(logSet) ~= "table" then return false end
    if known == false or (known == nil and next(logSet) == nil and not Adv.questLogKnown()) then return false end
    local w = Adv.myWorker()
    if not w or w.allQuests or w.closed then return false end
    local kept, changed = {}, false
    for _, q in ipairs(w.quests) do
        local info = logSet[q]
        if info and not (type(info) == "table" and info.complete) then kept[#kept + 1] = q else changed = true end
    end
    if not changed then return false end
    return Adv.editWorker(function(x) x.quests = kept end)
end

---------------------------------------------------------------------------
-- GF-002-I (R-17.19, spec §17.6): 自動加入團體／精英任務. Off by default, kept per
-- character. When on, a group or elite quest I accept joins my open worker ticket
-- (up to MAX_QUESTS). Group / elite from whatever the client gives (16001 not
-- verified): C_QuestLog.GetInfo suggestedGroup > 1, C_QuestLog.GetQuestTagInfo
-- (isElite, tag ID group / dungeon / raid, or the tag name), GetQuestLogTitle's
-- suggestedGroup / questTag, GetQuestTagInfo. Without any of these: nothing happens.
---------------------------------------------------------------------------

Adv.GROUP_TAG_IDS = { [1] = true, [62] = true, [81] = true } -- group, raid, dungeon
Adv.GROUP_TAG_NAMES = { Elite = true, Group = true, Dungeon = true, Raid = true,
    ["精英"] = true, ["菁英"] = true, ["團體"] = true, ["團隊"] = true, ["地城"] = true, ["副本"] = true }

function Adv.autoAddOn()
    local a = me()
    local o = Adv.local_()
    return a ~= nil and type(o.autoAdd) == "table" and o.autoAdd[a] == true
end
function Adv.setAutoAdd(on)
    local a = me()
    if not a then return false end
    local o = Adv.local_()
    if type(o.autoAdd) ~= "table" then o.autoAdd = {} end
    o.autoAdd[a] = on and true or nil
    return true
end

-- Is this a group or elite quest? info = my quest log's entry (Adv.questLog()).
function Adv.isGroupQuest(questID, info)
    info = info or {}
    if (ns.num(info.suggestedGroup) or 0) > 1 then return true end
    if info.tag and Adv.GROUP_TAG_NAMES[info.tag] then return true end
    local function tagged(tagID, tagName, elite)
        if elite == true then return true end
        if ns.num(tagID) and Adv.GROUP_TAG_IDS[ns.num(tagID)] then return true end
        return type(tagName) == "string" and Adv.GROUP_TAG_NAMES[tagName] == true
    end
    if type(C_QuestLog) == "table" and type(C_QuestLog.GetQuestTagInfo) == "function" then
        local t = ns.call(C_QuestLog.GetQuestTagInfo, questID)
        if type(t) == "table" and tagged(t.tagID, t.tagName, t.isElite) then return true end
    end
    if type(GetQuestTagInfo) == "function" then
        local tagID, tagName = ns.call(GetQuestTagInfo, questID)
        if tagged(tagID, tagName) then return true end
    end
    return false
end

-- QUEST_ACCEPTED: returns true when the quest joined my worker ticket.
function Adv.onQuestAccepted(questID)
    questID = ns.num(questID)
    if not questID or not Adv.autoAddOn() then return false end
    local w = Adv.myWorker()
    if not w or w.closed or w.allQuests then return false end
    for _, q in ipairs(w.quests) do if q == questID then return false end end
    if #w.quests >= Adv.MAX_QUESTS then return false end
    local log = Adv.questLog()
    local info = log and log[questID]
    if not info or info.complete or not Adv.isGroupQuest(questID, info) then return false end
    return Adv.editWorker(function(x) x.quests[#x.quests + 1] = questID end) == true
end

---------------------------------------------------------------------------
-- R-16.18 / R-16.19: the completion log (成行紀錄). The leader keeps the last
-- 30 days / 50 records on this computer; the ticket record itself carries the
-- members (mb), the finalized slot and the times while it stays in the ledger
-- (1 day), so whoever uploads member.share can send it too (the site dedups by id).
---------------------------------------------------------------------------

-- One log record from a closed ticket entry (nil when it is not one).
-- GF-016-T: by = "leader" (written from the leader's entry) or "seen" (R-16.24: worked
-- out here from what members saw; no revision, the leader has not written it). rv = the
-- entry's revision (T6, absent on entries from before 0.16.13). A ticket stepped back
-- from 成行 (bk) and not done again is a revoked record (T3) from the leader's entry.
function Adv.logRecord(e, v)
    local status = e.st == "c" and "done" or (e.st == "x" and e.rs == "unfinished") and "unfinished" or nil
    if not status and v and v.auto and v.state == "done" then
        -- R-16.24: members saw it done; the leader has not written it yet.
        local mb = {}
        for _, m in ipairs(v.members) do mb[m.a] = m.role or "any" end
        mb[v.leader] = (v.capacity.any and "any") or v.leaderRole or "d"
        local slotStart = v.slot and v.slot.s
        return { id = e.id, ds = e.ds ~= "" and e.ds or nil, qs = e.qs ~= "" and e.qs or nil, fs = slotStart,
            fm = v.formedAt, dn = v.closedAt, at = v.closedAt, st = "done", mb = Adv.encodePairs(mb), auto = true,
            by = "seen" }
    end
    if not status and e.bk and e.st ~= "c" then status = "revoked" end
    if not status or not e.mb or e.mb == "" then return nil end
    local slotStart
    for _, sl in ipairs(entrySlots(e)) do if sl.id == e.fx then slotStart = sl.s end end
    return { id = e.id, ds = e.ds ~= "" and e.ds or nil, qs = e.qs ~= "" and e.qs or nil, fs = slotStart,
        fm = e.fm, dn = status == "done" and e.sa or nil, at = status == "revoked" and e.bk or e.sa, st = status,
        mb = e.mb, auto = (status ~= "revoked" and e.dt ~= nil) or nil, by = "leader", rv = e.rv }
end

function Adv.myLog()
    local o = Adv.local_()
    if type(o.log) ~= "table" then o.log = {} end
    local a = me()
    if not a then return {} end
    if type(o.log[a]) ~= "table" then o.log[a] = {} end
    return o.log[a]
end

function Adv.pruneLog(list, t)
    t = t or now()
    local kept = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and r.id and t - (r.at or 0) < Adv.LOG_DAYS * 86400 then kept[#kept + 1] = r end
    end
    table.sort(kept, function(x, y) if (x.at or 0) ~= (y.at or 0) then return (x.at or 0) > (y.at or 0) end return x.id < y.id end)
    for i = #kept, Adv.LOG_MAX + 1, -1 do kept[i] = nil end
    return kept
end

function Adv.addLog(e, status)
    local r = Adv.logRecord(e)
    if not r then return nil end
    local list = Adv.myLog()
    for i = #list, 1, -1 do if list[i].id == r.id then table.remove(list, i) end end
    list[#list + 1] = r
    local kept = Adv.pruneLog(list)
    Adv.local_().log[me()] = kept
    return r
end

-- GF-016-T (T3, upload-api v1.6 §3.11 item 5): a step back from 成行 keeps the
-- record, revoked at t (with the ticket's new revision), in place of the done one.
-- It ages out with the rest (30 days / 50). r: the done record (Adv.logRecord).
function Adv.revokeLog(r, t, rv)
    local x = {}
    for k, v in pairs(r) do x[k] = v end
    x.st, x.at, x.rv, x.by, x.dn, x.auto = "revoked", t, rv, "leader", nil, nil
    local list = Adv.myLog()
    for i = #list, 1, -1 do if list[i].id == x.id then table.remove(list, i) end end
    list[#list + 1] = x
    Adv.local_().log[me()] = Adv.pruneLog(list, t)
    return x
end

-- Records that count as 成行 (done), for the counts people see: revoked ones do not.
function Adv.logCount()
    local n = 0
    for _, r in ipairs(Adv.myLog()) do if r.st ~= "revoked" then n = n + 1 end end
    return n
end

-- GF-002-I (R-17.7): take a record out of my log (a deleted ticket).
function Adv.removeLog(id)
    local list = Adv.myLog()
    local n = 0
    for i = #list, 1, -1 do if list[i].id == id then table.remove(list, i); n = n + 1 end end
    return n
end

-- GF-002-I (R-17.5, R-17.7): 重開 put a new ticket up; the ended one leaves my list.
function Adv.forget(id)
    local mine = listOf(me(), "T")
    local e, i = findIn(mine, id)
    if not e or not (e.st == "x") then return false end
    table.remove(mine, i)
    Adv.part().reopen[id] = nil
    Adv.markGone({ id }) -- GF-031-A (R13-7)
    events("onReopen", id) -- GF-013: the UI's 重開 put a new ticket up just before
    return save("T", mine)
end

-- GF-002-J (owner 0.14.0): delete one of my tickets. Ended ones (and open ones nobody
-- joined) leave my record at once; an open ticket with people on it is cancelled
-- first (they see it cancelled for a day) and hidden from my page. Its log record goes too.
function Adv.deleteTicket(id)
    local mine = listOf(me(), "T")
    local e, i = findIn(mine, id)
    if not e then return false, "unknown" end
    local v = Adv.get(id)
    local people = v and (#v.members + #v.waitlist + #v.pending + #v.invited) > 0
    Adv.removeLog(id)
    Adv.markRemoved(id, "owner")
    Adv.markGone({ id }) -- GF-031-A (R13-7): also ids markRemoved leaves out
    Adv.part().reopen[id] = nil
    if v and not v.closed and people then
        e.st, e.sa, e.rs = "x", now(), "manual"
        Adv.part().deleted[id] = now()
        return save("T", mine)
    end
    table.remove(mine, i)
    return save("T", mine)
end

-- GF-002-J (owner: test records): clear every ended ticket of mine (expired, unfinished,
-- cancelled, done), my signups on ended tickets, my closed worker ticket and my whole
-- completion log. They are gone from my next upload, but no removed is sent: the site
-- keeps what it has (owner 2026-11-27). Returns tickets, log records removed.
function Adv.clearEnded()
    local my = me()
    if not my then return 0, 0 end
    local views = Adv.all()
    local mine, kept, n, gone = listOf(my, "T"), {}, 0, {} -- GF-031-A (R13-7): gone
    for _, e in ipairs(mine) do
        local v = views[e.id]
        if e.st == "x" or e.st == "c" or (v and v.closed) then
            n = n + 1; Adv.part().reopen[e.id] = nil
            gone[#gone + 1] = e.id
        else kept[#kept + 1] = e end
    end
    if n > 0 then Adv.markGone(gone); save("T", kept) end
    local acts, keptA = listOf(my, "A"), {}
    for _, e in ipairs(acts) do
        local v = views[e.id]
        if v and not v.closed then keptA[#keptA + 1] = e end
    end
    if #keptA ~= #acts then save("A", keptA) end
    local w = listOf(my, "W")[1]
    if w and w.st == "x" then save("W", {}) end
    local logN = #Adv.myLog()
    Adv.local_().log[my] = {}
    for id in pairs(Adv.part().deleted) do Adv.part().deleted[id] = nil end
    return n, logN
end

-- GF-016-T (T5, upload-api v1.6 §4a): my deleted tickets, sent as adventure.removed
-- with every upload while they are kept (removed is cumulative on the site; leaving
-- the list here does not undo it). Only 刪除 (deleteTicket) sends one, why = "owner".
-- owner 2026-11-27: 清除已結束 (clearEnded) only tidies this computer and sends nothing,
-- so what the site keeps stays; it does not clear these either. "test" is allowed by
-- upload-api §4a but nothing in the AddOn sends it now.
-- db.adventure.removed[<author>] = { [<id>] = { at, why } }, 30 days / 50 like the log.
function Adv.myRemoved()
    local o = Adv.local_()
    local a = me()
    if not a then return {} end
    if type(o.removed) ~= "table" then o.removed = {} end
    if type(o.removed[a]) ~= "table" then o.removed[a] = {} end
    return o.removed[a]
end
function Adv.pruneRemoved(map, t)
    t = t or now()
    local list = {}
    for id, r in pairs(map) do
        if type(r) ~= "table" or type(r.at) ~= "number" or t - r.at >= Adv.LOG_DAYS * 86400 then map[id] = nil
        else list[#list + 1] = { id = id, at = r.at } end
    end
    if #list > Adv.LOG_MAX then
        table.sort(list, function(x, y) if x.at ~= y.at then return x.at > y.at end return x.id < y.id end)
        for i = Adv.LOG_MAX + 1, #list do map[list[i].id] = nil end
    end
    return map
end
function Adv.markRemoved(id, why)
    if type(id) ~= "string" or id:sub(1, 1) ~= "a" then return end
    local map = Adv.myRemoved()
    if not map[id] then map[id] = { at = now(), why = why == "test" and "test" or "owner" } end
    Adv.pruneRemoved(map)
end

-- GF-031-A (R13-7): tickets that left my record on this computer without 刪除
-- (清除已結束, the 1-day pruning, 重開, room for a new ticket), so an older copy
-- from my other computer does not bring them back. Only on this computer, never
-- uploaded. db.adventure.gone[<author>] = { [<id>] = at }, 30 days, at most 200.
Adv.GONE_MAX = 200
function Adv.myGone()
    local o = Adv.local_()
    local a = me()
    if not a then return {} end
    if type(o.gone) ~= "table" then o.gone = {} end
    if type(o.gone[a]) ~= "table" then o.gone[a] = {} end
    return o.gone[a]
end
function Adv.markGone(ids, t)
    if not me() then return end
    t = t or now()
    local map = Adv.myGone()
    for _, id in ipairs(ids) do map[id] = t end
    local list = {}
    for id, at in pairs(map) do
        if type(at) ~= "number" or t - at >= Adv.LOG_DAYS * 86400 then map[id] = nil else list[#list + 1] = { id = id, at = at } end
    end
    if #list > Adv.GONE_MAX then
        table.sort(list, function(x, y) if x.at ~= y.at then return x.at > y.at end return x.id < y.id end)
        for i = Adv.GONE_MAX + 1, #list do map[list[i].id] = nil end
    end
end

-- GF-031-A (GF-REVIEW-13 R13-7): an entry of an older copy of mine that this
-- computer does not have is not brought back when it left on purpose:
--   T  a ticket I deleted (刪除: removed list, or hidden as deleted), any ended
--      ticket (清除已結束, the 1-day pruning, 重開 took its place: an ended
--      ticket only shows for a day, so one more copy of it is not worth sending),
--      and one whose time is over by now;
--   A  my sign-up on a ticket that has ended, or that is gone after a day.
-- Entries both copies have merge as before. Only this computer's rule (nothing
-- on the wire); going back to the old code brings the old behaviour back.
function Adv.mergeSkip(g, e, t, views)
    if g == "T" then
        if Adv.myRemoved()[e.id] or Adv.part().deleted[e.id] or Adv.myGone()[e.id] then return true end
        if e.st == "x" or e.st == "c" then return true end
        local ok, v = pcall(Adv.view, e, me(), nil, { now = t })
        return ok and v and v.closed or false
    end
    local v = views and views[e.id]
    if v then return v.closed == true end
    return t - (e.at or t) >= Adv.KEEP_CLOSED
end

-- Another computer of mine wrote an older copy: merge by id (later sa / at wins).
-- GF-016-T (T6): tickets compare their revision first (absent = 0), then sa. Two
-- different copies at the same revision: the later sa (then the larger text) wins
-- and takes the next revision, so one revision never means two contents.
function Adv.mergeSelf(g, v)
    if g ~= "T" and g ~= "A" then return false end
    local incoming = Adv.decodeList(v)
    if not incoming then return false end
    local mine = listOf(me(), g)
    local byId = {}
    for i, e in ipairs(mine) do byId[e.id] = i end
    local changed = false
    local t = now()
    local views = g == "A" and Adv.all() or nil
    for _, e in ipairs(incoming) do
        local i = byId[e.id]
        local tIn, tMine = e.sa or e.at or 0, i and (mine[i].sa or mine[i].at or 0) or -1
        if not i and Adv.mergeSkip(g, e, t, views) then -- GF-031-A (R13-7): gone here on purpose
        elseif not i then mine[#mine + 1] = e; changed = true
        elseif g == "T" then
            local m = mine[i]
            local rIn, rMine = e.rv or 0, m.rv or 0
            if rIn > rMine then mine[i] = e; changed = true
            elseif rIn == rMine and (e.rv or m.rv) then
                local sIn, sMine = Adv.encodeEntry(e), Adv.encodeEntry(m)
                if sIn ~= sMine then
                    local win = (tIn > tMine or (tIn == tMine and sIn > sMine)) and e or m
                    win.rv = rIn + 1
                    mine[i] = win; changed = true
                end
            elseif rIn == rMine and tIn > tMine then mine[i] = e; changed = true end
        elseif tIn > tMine then mine[i] = e; changed = true end
    end
    if changed then led:put(g, Adv.encodeList(mine)) end
    return changed
end

---------------------------------------------------------------------------
-- Upkeep: my own "now" tickets after being away, timed tickets, pruning
---------------------------------------------------------------------------

function Adv.local_()
    local db = ns.db
    if type(db.adventure) ~= "table" then db.adventure = {} end
    local o = db.adventure
    for _, k in ipairs({ "seen", "reopen", "log", "deleted" }) do if type(o[k]) ~= "table" then o[k] = {} end end
    return o
end

-- GF-026-A (plan §2.3): seen / reopen / deleted are keyed by ticket id and
-- pruned against the tickets of the guild the character is in now, so each
-- guild keeps its own. The legacy guild (ns.Config.legacyGuild) keeps them at
-- the top level of db.adventure, where they always were (an older version
-- still finds them); any other guild gets db.adventure.byGuild[<Sync.guildKey>].
-- No guild: a table that is never saved. log / removed (by author),
-- logoutAt and autoAdd stay at the top level.
local noGuildPart
function Adv.part()
    local o = Adv.local_()
    local guild = ns.currentGuildName()
    if guild and guild == ns.Config.legacyGuild then return o end
    local key = guild and ns.Sync.guildKey()
    if not key then
        noGuildPart = noGuildPart or { seen = {}, reopen = {}, deleted = {} }
        return noGuildPart
    end
    if type(o.byGuild) ~= "table" then o.byGuild = {} end
    local p = o.byGuild[key]
    if type(p) ~= "table" then p = {}; o.byGuild[key] = p end
    for _, k in ipairs({ "seen", "reopen", "deleted" }) do if type(p[k]) ~= "table" then p[k] = {} end end
    return p
end

-- PLAYER_LOGOUT: remember when I left (R-4.7, R-4.8).
-- Only when I have tickets (no empty tables in the save file otherwise).
function Adv.onLogout()
    if #listOf(me(), "T") == 0 and not (ns.db and type(ns.db.adventure) == "table") then return end
    local o, t, a = Adv.local_(), now(), me()
    o.logoutAt = t -- what an older version reads
    -- GF-031-A (GF-REVIEW-13 R13-24): the save file is shared by every character of
    -- the account, so each one keeps its own time (logoutBy[<author>]).
    if a then
        if type(o.logoutBy) ~= "table" then o.logoutBy = {} end
        o.logoutBy[a] = t
    end
end

-- Login: my open tickets that should have closed while I was away close now;
-- "now" tickets also leave a reopen prompt (R-4.7).
function Adv.onLogin()
    if not (ns.db and type(ns.db.adventure) == "table") then return 0 end
    local o = Adv.local_()
    local a = me()
    -- GF-031-A (R13-24): my own logout time; logoutAt only when no character has one
    -- yet (saved by an older version: it was this account's last logout).
    local by = type(o.logoutBy) == "table" and o.logoutBy or nil
    local at
    if by then at = a and tonumber(by[a]) or nil else at = tonumber(o.logoutAt) end
    local away = at and (now() - at) or 0
    if by and a then by[a] = nil; if next(by) == nil then o.logoutBy = nil end end
    o.logoutAt = nil
    if away < Adv.OFFLINE_CLOSE then return 0 end
    local mine = listOf(me(), "T")
    local n = 0
    local t = now()
    for _, e in ipairs(mine) do
        local v = (e.st == "o" or e.st == "g") and Adv.get(e.id) or nil
        if v and not v.formed and not v.closed then -- GF-002-H: a formed ticket waits for 完成 (R-16.17)
            local started = false
            for _, sl in ipairs(v.slot and { v.slot } or v.slots) do if sl.now or (sl.s and t >= sl.s) then started = true end end
            if started then
                e.st, e.sa, e.rs = "x", t, "offline"
                n = n + 1
                if (e.tm or "n") == "n" then Adv.part().reopen[e.id] = true end
            end
        end
    end
    if n > 0 then save("T", mine); events("observeAll") end -- GF-013
    return n
end

-- R-4.7: reopen with the same contents (a new id; the old one stays closed).
function Adv.reopen(id)
    local e = findIn(listOf(me(), "T"), id)
    Adv.part().reopen[id] = nil
    if not e then return nil, "unknown" end
    local q = {}
    for _, x in ipairs(splitDots(e.qs)) do q[#q + 1] = tonumber(x) or x end
    local newId, why = Adv.open({ dungeon = e.ds ~= "" and e.ds or nil, quests = q, timeMode = "n",
        roles = { t = e.rt, h = e.rh, d = e.rd }, size = e.sz, tags = e.tg, note = e.nt, mode = e.md, leaderRole = e.lr })
    if newId then events("onReopen", id, newId) end -- GF-013
    return newId, why
end
function Adv.dismissReopen(id) Adv.part().reopen[id] = nil; Adv.touch() end

-- Every minute: finish my timed tickets whose time is over, prune old ones (R-4.8, R-4.9, R-9.4).
function Adv.maintain()
    local t = now()
    -- R-16.24 / R-17.3: the window may have opened while I was inside or grouped.
    pcall(Adv.checkAuto)
    local mine = listOf(me(), "T")
    local kept, dirty, pruned = {}, false, {}
    local before = Adv.all()
    for _, e in ipairs(mine) do
        local v = before[e.id]
        if (e.st == "o" or e.st == "g") and v then
            -- GF-002-H: over without forming -> ended (time); formed without 完成 for 24 h -> 成團未成行.
            if v.state == "done" and v.auto then
                -- R-16.24: a member saw it done while I was away: 成行 in my part too.
                snapshot(e, v, t)
                e.st, e.sa, e.dt = "c", v.closedAt, v.closedAt
                bump(e)
                Adv.addLog(e, "done")
                dirty = true
            elseif v.state == "unfinished" then
                snapshot(e, v, t)
                e.st, e.sa, e.rs = "x", v.closedAt, "unfinished"
                bump(e)
                Adv.addLog(e, "unfinished")
                dirty = true
            elseif v.state == "ended" then e.st, e.sa, e.rs = "x", v.closedAt, "time"; dirty = true end
        end
        if (e.st == "x" or e.st == "c") and t - (e.sa or t) >= Adv.KEEP_CLOSED then dirty = true; pruned[#pruned + 1] = e.id
        else kept[#kept + 1] = e end
    end
    if #pruned > 0 then Adv.markGone(pruned, t) end -- GF-031-A (R13-7)
    if dirty then save("T", kept) end
    -- My actions on tickets that are gone.
    local views = Adv.all()
    local acts, keptA, dirtyA = listOf(me(), "A"), {}, false
    for _, e in ipairs(acts) do
        if views[e.id] or t - (e.at or t) < Adv.KEEP_CLOSED then keptA[#keptA + 1] = e else dirtyA = true end
    end
    if dirtyA then save("A", keptA) end
    -- GF-002-I (R-17.9, R-17.10): my worker ticket closes when it expires (24 hours, or
    -- every slot over) and my open signups go with it; the closed one stays 1 day for 重開.
    local w = listOf(me(), "W")[1]
    if w then
        if w.st == "x" then
            if t - (w.sa or t) >= Adv.KEEP_EXPIRED then save("W", {}) end
        elseif Adv.workerOver(w, t) then
            w.st, w.sa = "x", t
            save("W", { w })
            Adv.withdrawWaiting("x")
        end
    end
    -- Records of members who left.
    if ns.Roster.current() then
        for _, a in ipairs(led:authors()) do
            if not S().memberFor(a) then for _, g in ipairs({ "T", "W", "A" }) do led:drop(a, g) end end
        end
    end
    if me() then Adv.local_().log[me()] = Adv.pruneLog(Adv.myLog(), t) end
    -- GF-002-J: tickets I deleted that have left the ledger.
    local deleted = Adv.part().deleted
    for id in pairs(deleted) do if not views[id] then deleted[id] = nil end end
    local seen = Adv.part().seen
    for key in pairs(seen) do
        local id = key:match("^(.-)|")
        -- GF-FIX-D (review 中-11): "m<ticket id>|<worker>" (a matching worker) goes with its ticket too.
        if id and id ~= "w" and not views[id] and not (id:match("^m") and views[id:sub(2)]) then seen[key] = nil end
    end
    Adv.touch() -- GF-FIX-D: seen / deleted / reopen may have changed
    -- GF-013: the background event record looks at every ticket I lead or joined
    -- (成團 / 過期 / 未成行 happen by themselves, not by a click).
    events("observeAll", Adv.all(), t)
    -- GF-031-A (R13-23, R13-36): the raid plans' upkeep rides on this minute too.
    if ns.RaidPlan and ns.RaidPlan.maintain then pcall(ns.RaidPlan.maintain) end
    -- GF-014-05: the time notices (開打提醒, 待定案, 過期 / 未成行) are seen here,
    -- on the existing once-a-minute maintenance (Init.lua), not on a timer of their own.
    Adv.notifySoon()
end

---------------------------------------------------------------------------
-- What concerns me (R-6.2, R-6.4 – R-7.1): rows with attention, the minimap number
---------------------------------------------------------------------------

function Adv.myLevel() return ns.num(ns.call(UnitLevel, "player")) end

-- Attention for one ticket view and me; nil or { key, decide, code }.
function Adv.attention(v, my, t, myWorker, questLog)
    t = t or now()
    if v.leader == my then
        if Adv.part().reopen[v.id] then return { key = v.id .. "|reopen", decide = true, code = "reopen" } end
        if v.closed then return nil end
        if #v.pending > 0 then return { key = v.id .. "|pending|" .. #v.pending, decide = true, code = "pending" } end
        -- GF-002-I (R-17.2): the earliest slot is within 60 minutes and nothing is finalized.
        if Adv.finalDue(v, t) then return { key = v.id .. "|due", decide = true, code = "finalize" } end
        -- R-17.9: a waiting signup left because its worker ticket expired.
        local gone = v.workerGone[#v.workerGone]
        if gone and t - gone.at < Adv.KEEP_CLOSED then
            return { key = v.id .. "|gone|" .. gone.a .. "|" .. gone.at, decide = false, code = "worker-gone" }
        end
        for _, m in ipairs(v.members) do
            if m.refilled then return { key = v.id .. "|refill|" .. m.a .. "|" .. m.refilled, decide = false, code = "refill" } end
        end
        local r = Adv.reminder(v, t)
        if r then return r end
        return nil
    end
    local mine
    for _, m in ipairs(v.members) do if m.a == my then mine = m end end
    if v.closed then
        local involved = mine
        for _, w in ipairs(v.waitlist) do if w.a == my then involved = w end end
        if involved and v.closedAt and t - v.closedAt < Adv.KEEP_CLOSED then
            return { key = v.id .. "|closed", decide = false, code = v.closeReason == "offline" and "offline" or v.state }
        end
        return nil
    end
    for _, i in ipairs(v.invited) do if i.a == my then return { key = v.id .. "|invite|" .. i.at, decide = true, code = "invite" } end end
    if v.kicked[my] and not mine then return { key = v.id .. "|kicked|" .. v.kicked[my], decide = false, code = "kicked" } end
    -- GF-002-G: the leader changed the ticket after I was in or waiting.
    local waiting
    for _, w in ipairs(v.waitlist) do if w.a == my then waiting = w end end
    local involvedAt = (mine and mine.at) or (waiting and waiting.at)
    -- GF-002-H (R-16.9, R-16.10): the leader finalized a slot after I signed up.
    local pendingMe
    for _, p in ipairs(v.pending) do if p.a == my then pendingMe = p end end
    local signedAt = involvedAt or (pendingMe and pendingMe.at)
    if v.finalAt and v.slotById and #v.slots > 1 and signedAt and v.finalAt > signedAt then
        return { key = v.id .. "|final|" .. v.finalAt, decide = false, code = (waiting and waiting.late) and "final-wait" or "final" }
    end
    if v.edited and involvedAt and v.edited > involvedAt then
        return { key = v.id .. "|edited|" .. v.edited, decide = false, code = "edited" }
    end
    if mine then
        if mine.refilled then return { key = v.id .. "|refilled|" .. mine.refilled, decide = false, code = "refilled" } end
        local r = Adv.reminder(v, t)
        if r then return r end
        return nil
    end
    for _, w in ipairs(v.waitlist) do if w.a == my then return nil end end
    for _, p in ipairs(v.pending) do if p.a == my then return nil end end
    if myWorker and Adv.matches(v, myWorker, Adv.myLevel(), questLog) then
        return { key = v.id .. "|match", decide = false, code = "match" }
    end
    return nil
end

-- GF-014-05: the start Adv.reminder counts down to (nil: none).
function Adv.reminderStart(v)
    local sl = v.final and v.slotById and v.slotById[v.final]
    if v.slotById and not sl then return nil end
    return sl and (not sl.now) and sl.s or (not v.slotById and v.timeMode ~= "n" and v.start) or nil
end
-- GF-014-05: the earliest slot Adv.finalDue looks at.
function Adv.firstSlotStart(v)
    local first
    for _, sl in ipairs(v.slots or {}) do
        local s = sl.now and (sl.s or v.created) or sl.s
        if s and (not first or s < first) then first = s end
    end
    return first
end

-- R-7.1: 60 and 15 minutes before the start. GF-002-H (R-16.10): only the finalized slot.
function Adv.reminder(v, t)
    local sl = v.final and v.slotById and v.slotById[v.final]
    if v.slotById and not sl then return nil end
    local start = sl and (not sl.now) and sl.s or (not v.slotById and v.timeMode ~= "n" and v.start) or nil
    if not start or t >= start then return nil end
    v = { id = v.id, start = start }
    local list = { unpack(Adv.REMIND) }
    table.sort(list) -- the nearest reminder first
    for _, before in ipairs(list) do
        if v.start - t <= before then return { key = v.id .. "|remind|" .. before, decide = false, code = "remind" } end
    end
    return nil
end

-- GF-FIX-D (review 高-4): the quest log is read once per change of the log, not
-- on every call. The game says when it changes (QUEST_LOG_UPDATE, QUEST_ACCEPTED,
-- QUEST_REMOVED, QUEST_TURNED_IN, UNIT_QUEST_LOG_CHANGED, PLAYER_LEVEL_UP for the
-- levels of scaling quests): the next call reads it again, so a change shows at
-- once. Each call still asks for the number of entries, and a different number
-- (or a different quest API) reads it again too. If the four quest events cannot
-- be registered, nothing is kept: every call reads the log.
-- 中-12: the log counts as loaded (known) once a read found a quest, or a quest
-- was removed or turned in; before that an empty log is "unknown", not "empty".
local qlog = { dirty = true, watched = false, loaded = false }
Adv.questLogStats = { reads = 0 }
do
    local okF, f = pcall(CreateFrame, "Frame")
    if okF and f then
        local all = true
        for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
            if not pcall(f.RegisterEvent, f, e) then all = false end
        end
        for _, e in ipairs({ "UNIT_QUEST_LOG_CHANGED", "PLAYER_LEVEL_UP" }) do pcall(f.RegisterEvent, f, e) end
        f:SetScript("OnEvent", function(_, event, unit)
            if event == "UNIT_QUEST_LOG_CHANGED" and unit ~= nil and unit ~= "player" then return end
            qlog.dirty = true
            if event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then qlog.loaded = true end
        end)
        qlog.watched = all
        Adv.questLogFrame = f
    end
end
-- Read the log again on the next call (tests; anything that knows it changed).
function Adv.questLogChanged() qlog.dirty = true end
-- Is my quest log known to be loaded (中-12)?
function Adv.questLogKnown() return qlog.loaded end

-- My quest log as a set of quest IDs (R-4.1, R-5.1). nil when the client cannot tell.
-- Returns set, found (a quest in it), known (中-12: the log is loaded; an empty set
-- that is not known means "not filled yet"). The set is shared: read it, never change it.
function Adv.questLog()
    local api, getInfo, n
    if type(C_QuestLog) == "table" and type(C_QuestLog.GetNumQuestLogEntries) == "function" and type(C_QuestLog.GetInfo) == "function" then
        api, getInfo = C_QuestLog, C_QuestLog.GetInfo
        n = ns.num((ns.call(C_QuestLog.GetNumQuestLogEntries))) or 0
    elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
        api = "classic"
        n = ns.num((ns.call(GetNumQuestLogEntries))) or 0
    else
        qlog.set = nil
        return nil
    end
    if qlog.watched and not qlog.dirty and qlog.set and qlog.api == api and qlog.getInfo == getInfo and qlog.n == n then
        return qlog.set, qlog.found, qlog.found or qlog.loaded
    end
    local set, found = Adv.readQuestLog()
    if not set then qlog.set = nil; return nil end
    if found then qlog.loaded = true end
    qlog.set, qlog.found, qlog.api, qlog.getInfo, qlog.n, qlog.dirty = set, found, api, getInfo, n, false
    return set, found, found or qlog.loaded
end

-- The whole log, read now (Adv.questLog keeps the result).
function Adv.readQuestLog()
    Adv.questLogStats.reads = Adv.questLogStats.reads + 1
    local set = {}
    local found = false
    local zone -- GF-002-H (R-16.27): the quest log's zone header above each quest
    if type(C_QuestLog) == "table" and type(C_QuestLog.GetNumQuestLogEntries) == "function" and type(C_QuestLog.GetInfo) == "function" then
        local n = ns.num((ns.call(C_QuestLog.GetNumQuestLogEntries))) or 0
        for i = 1, n do
            local info = ns.call(C_QuestLog.GetInfo, i)
            -- 16001 (owner, 2026-11-23): isHeader skips the zone rows; questID 0 is the fallback.
            -- level, else difficultyLevel; isScaling quests follow the character's level.
            local qid = type(info) == "table" and ns.num(info.questID) or nil
            if type(info) == "table" and (info.isHeader == true or not qid or qid <= 0) then
                if str(info.title) ~= "" then zone = info.title end
            elseif qid and qid > 0 then
                -- GF-002-I (R-17.18 / R-17.19): objectives complete; the group size it suggests.
                set[qid] = { title = info.title, level = ns.num(info.level) or ns.num(info.difficultyLevel),
                    scaling = info.isScaling == true, zone = zone, order = i,
                    complete = info.isComplete == true or info.isComplete == 1
                        or (type(C_QuestLog.IsComplete) == "function" and ns.call(C_QuestLog.IsComplete, qid) == true) or nil,
                    suggestedGroup = ns.num(info.suggestedGroup), tag = type(info.questTag) == "string" and info.questTag or nil }
                found = true
            end
        end
    elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogTitle) == "function" then
        local n = ns.num((ns.call(GetNumQuestLogEntries))) or 0
        for i = 1, n do
            -- Classic: title, level, suggestedGroup, isHeader, isCollapsed, isComplete, frequency, questID;
            -- 1.12: title, level, questTag ("Elite" / "Group" / "Dungeon"), suggestedGroup, isHeader, isCollapsed, isComplete.
            local title, level, third, isHeader, _, isComplete, _, questID = ns.call(GetQuestLogTitle, i)
            if isHeader then zone = title
            elseif ns.num(questID) and questID > 0 then
                set[questID] = { title = title, level = level, zone = zone, order = i,
                    complete = isComplete == 1 or isComplete == true or nil,
                    suggestedGroup = type(third) == "number" and third or nil, tag = type(third) == "string" and third or nil }
                found = true
            end
        end
    else
        return nil
    end
    return set, found
end

-- R-16.29: how many quests are in my log (日誌全部 N).
function Adv.questCount()
    local log = Adv.questLog()
    if not log then return nil end
    local n = 0
    for _ in pairs(log) do n = n + 1 end
    return n
end

-- R-16.29: quests some open adventure ticket is looking for (a set of quest IDs).
function Adv.wantedQuests()
    local set = {}
    for _, v in pairs(Adv.all()) do
        if not v.closed then for _, q in ipairs(v.quests) do set[tonumber(q) or q] = true end end
    end
    return set
end

-- Rows the page shows and the minimap number (R-6.2, R-8.1).
function Adv.rowsFor()
    local my = me()
    if not my then return {}, {}, 0 end
    local t = now()
    local log = Adv.questLog()
    local level = Adv.myLevel()
    local rc = rowsCache
    if rc.tickets and rc.version == led.version and rc.roster == rosterVersion() and rc.rev == localRev
        and rc.at == t and rc.me == my and rc.log == log and rc.level == level then
        return rc.tickets, rc.matched, rc.count
    end
    local tickets, matched, count = Adv.computeRows(my, t, log)
    rc.tickets, rc.matched, rc.count = tickets, matched, count
    rc.version, rc.roster, rc.rev, rc.at, rc.me, rc.log, rc.level = led.version, rosterVersion(), localRev, t, my, log, level
    return tickets, matched, count
end

-- The rows, worked out now (Adv.rowsFor keeps the result).
function Adv.computeRows(my, t, log)
    Adv.rowsStats.computed = Adv.rowsStats.computed + 1
    local seen = Adv.part().seen
    local workers = Adv.workers()
    local myWorker = workers[my]
    local tickets, count = {}, 0
    local deleted = Adv.part().deleted
    for _, v in pairs(Adv.all()) do
        local hide = v.closed and v.closedAt and t - v.closedAt >= Adv.KEEP_CLOSED
        if not hide then
            local att = Adv.attention(v, my, t, myWorker, log)
            if att and not att.decide and seen[att.key] then att = nil end
            if att then count = count + 1 end
            local roleHit = myWorker and not v.closed and v.leader ~= my
                and (((v.seats[myWorker.main] or 0) > 0) or ((myWorker.alt and (v.seats[myWorker.alt] or 0) > 0) or false))
            -- GF-002-J (R-17.22): a shared group / elite quest, then a shared quest, then the zone.
            local score = (myWorker and not v.closed and v.leader ~= my) and Adv.matchScore(v, myWorker, log) or 0
            if not deleted[v.id] then tickets[#tickets + 1] = { view = v, attention = att, roleHit = roleHit, score = score } end
        end
    end
    -- My reopen prompts of tickets that already left the list count too.
    for id in pairs(Adv.part().reopen) do
        if not Adv.get(id) then Adv.part().reopen[id] = nil end
    end
    table.sort(tickets, function(x, y)
        local ax, ay = x.attention and 0 or 1, y.attention and 0 or 1
        if ax ~= ay then return ax < ay end
        if (x.score or 0) ~= (y.score or 0) then return (x.score or 0) > (y.score or 0) end
        local rx, ry = x.roleHit and 0 or 1, y.roleHit and 0 or 1 -- R-6.2: my role first
        if rx ~= ry then return rx < ry end
        local cx, cy = x.view.closed and 1 or 0, y.view.closed and 1 or 0
        if cx ~= cy then return cx < cy end
        if x.view.created ~= y.view.created then return x.view.created > y.view.created end
        return x.view.id < y.view.id
    end)
    -- Workers matching my open tickets (leaders see them, R-6.2).
    local matched = {}
    for _, row in ipairs(tickets) do
        local v = row.view
        if v.leader == my and not v.closed then
            for a, w in pairs(workers) do
                if a ~= my then
                    local m = Adv.member(a)
                    local inside = false
                    for _, list in ipairs({ v.members, v.waitlist, v.pending, v.invited }) do
                        for _, x in ipairs(list) do if x.a == a then inside = true end end
                    end
                    local hit, _, score = Adv.matches(v, w, m and m.level)
                    if not inside and hit then
                        local key = "m" .. v.id .. "|" .. a
                        local att = not seen[key] and { key = key, decide = false, code = "worker" } or nil
                        if att then count = count + 1 end
                        matched[#matched + 1] = { ticket = v, worker = a, w = w, attention = att, score = score or 0 }
                    end
                end
            end
        end
    end
    table.sort(matched, function(x, y)
        if x.w.online ~= y.w.online then return x.w.online end -- R-5.5: offline workers after
        if x.score ~= y.score then return x.score > y.score end -- R-17.22
        if x.ticket.id ~= y.ticket.id then return x.ticket.id < y.ticket.id end
        return guidLess(x.worker, y.worker)
    end)
    return tickets, matched, count
end

function Adv.attentionCount()
    local _, _, n = Adv.rowsFor()
    return n
end

function Adv.markSeen()
    local seen = Adv.part().seen
    local tickets, matched = Adv.rowsFor()
    for _, r in ipairs(tickets) do if r.attention and not r.attention.decide then seen[r.attention.key] = true end end
    for _, r in ipairs(matched) do if r.attention then seen[r.attention.key] = true end end
    localRev = localRev + 1
end

-- R-11.3: the most wanted destination and the role it lacks.
function Adv.summary()
    local wants = {}
    for _, w in pairs(Adv.workers()) do
        for d in pairs(w.dungeons) do wants[d] = (wants[d] or 0) + 1 end
    end
    local best, n = nil, 0
    for d, c in pairs(wants) do if c > n or (c == n and best and d < best) then best, n = d, c end end
    if not best then return nil end
    local lack = {}
    for _, v in pairs(Adv.all()) do
        if v.dungeon == best and not v.closed then
            for _, r in ipairs(Adv.ROLES) do if (v.seats[r] or 0) > 0 then lack[r] = true end end
        end
    end
    return { dungeon = best, count = n, lack = lack }
end

---------------------------------------------------------------------------
-- R-16.16: entering the destination only lights up 完成 (no automatic 成行)
---------------------------------------------------------------------------

-- The dungeon I am in (an adventure code), or nil. GetInstanceInfo's
-- instance ID first (16001 IDs not verified), then the name.
function Adv.currentDungeon()
    if ns.call(IsInInstance) ~= true then return nil end
    local name, kind, _, _, _, _, _, instanceID = ns.call(GetInstanceInfo)
    -- GF-002-I (R-17.16): raids too, once the data has them.
    if kind ~= nil and kind ~= "party" and kind ~= "raid" then return nil end
    local list = {}
    local id = ns.num(instanceID)
    for _, d in ipairs(ns.AdventureData.DUNGEONS) do
        if id and d.instance == id then list[#list + 1] = d.id end
    end
    -- No ID (the WoW Forever dungeons have none in the data, GF-002-K): by name.
    -- The longest matching name wins (a shorter name inside the client's, as 監獄
    -- once was, never beats the full one); the wings of one instance share their
    -- base and all match. GF-002-K2: the names are the zh-TW client's own, and
    -- the classic lines match by instance ID first, so no old names are kept.
    -- Only when no name of ours is inside the client's: the client's name may be a
    -- shorter form of ours (達拉然 / 達拉然城), at least two characters.
    local where = str(name)
    if #list == 0 and where ~= "" then
        local best = 0
        for _, d in ipairs(ns.AdventureData.DUNGEONS) do
            local base = d.name:match("^(.-)：") or d.name
            if where:find(base, 1, true) then
                if #base > best then list, best = {}, #base end
                if #base == best then list[#list + 1] = d.id end
            end
        end
        if #list == 0 and #where >= 6 then
            for _, d in ipairs(ns.AdventureData.DUNGEONS) do
                if d.name:find(where, 1, true) then list[#list + 1] = d.id end
            end
        end
    end
    return #list > 0 and list or nil
end

-- Am I inside this ticket's dungeon? (the 完成 button glows, R-16.16)
function Adv.inDestination(v)
    if not (v and v.dungeon) then return false end
    for _, d in ipairs(here or {}) do if d == v.dungeon then return true end end
    return false
end
-- Entering the world: remember where I am; returns how many of my formed
-- tickets are for this dungeon. Nothing is written (R-16.16).
function Adv.onEnterWorld()
    here = Adv.currentDungeon()
    if here then Adv.checkAuto() end
    if Adv.onChanged then Adv.onChanged() end
    Adv.changed() -- GF-014-02
    if not here then return 0 end
    local n = 0
    for _, v in pairs(Adv.all()) do
        if v.leader == me() and v.formed and not v.closed and Adv.inDestination(v) then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- R-16.22 - R-16.24: automatic 成行. Each accepted member (the leader too)
-- checks on its own: in the destination dungeon (dungeon tickets), or a
-- quest of the ticket turned in (quest tickets), with enough accepted people
-- in the party, from 60 minutes before the finalized slot to its end. A member
-- writes only its own part (dt on its signup); the view merges them.
---------------------------------------------------------------------------

-- The authors in my party (me included).
function Adv.partyAuthors()
    local set = { [me()] = true }
    local raid = ns.call(IsInRaid) == true
    local n = raid and 40 or 4
    for i = 1, n do
        local guid = ns.call(UnitGUID, (raid and "raid" or "party") .. i)
        if type(guid) == "string" and guid ~= "" then
            local a = S().authorOf(guid)
            if a then set[a] = true end
        end
    end
    return set
end

-- Accepted people of a ticket in my party (the leader counts).
function Adv.acceptedInParty(v, party)
    party = party or Adv.partyAuthors()
    local n = party[v.leader] and 1 or 0
    for _, m in ipairs(v.members) do if party[m.a] and m.a ~= v.leader then n = n + 1 end end
    return n
end

-- GF-002-I: the checks the rules use, each in one place (whyState reads the same ones).
-- R-17.2: the earliest slot (a 現在 slot: already) is within FINAL_DUE and none is finalized.
function Adv.finalDue(v, t)
    t = t or now()
    if v.closed or v.final or #(v.slots or {}) <= 1 then return false end
    local first
    for _, sl in ipairs(v.slots) do
        local s = sl.now and (sl.s or v.created) or sl.s
        if s and (not first or s < first) then first = s end
    end
    return first ~= nil and first - t <= Adv.FINAL_DUE
end
-- R-16.24: inside the window of the finalized slot? true; before it: nil (not yet); after: false.
function Adv.inWindow(v, t)
    if not v.slot then return nil end
    t = t or now()
    local from, to = Adv.autoWindow(v.slot)
    if t < from then return nil end
    return t <= to
end
-- R-16.22 / R-17.3: accepted people in my party (the leader counts) and how many it takes.
function Adv.partyReady(v, party)
    local n, need = Adv.acceptedInParty(v, party), Adv.autoNeeded(v)
    return n >= need, n, need
end

-- After a step back (R-17.7) the same party does not form / finish the ticket again
-- at once: it takes a new start (the condition false, then true, in this session).
local edgeWas = {}
local function fires(key, cond, steppedBack)
    local was = edgeWas[key]
    edgeWas[key] = cond and true or false
    if not cond then return false end
    if not steppedBack then return true end
    return was == false
end
function Adv.resetEdges() for k in pairs(edgeWas) do edgeWas[k] = nil end end

-- questId: a quest I just turned in (QUEST_TURNED_IN), or nil. Returns how many tickets it wrote.
-- GF-002-I (R-17.3): also 成團 by itself: finalized, in the window, enough accepted people
-- in my party: the leader writes fp on the ticket, a member on its own signup.
function Adv.checkAuto(questId, t)
    t = t or now()
    local my = me()
    if not my then return 0 end
    here = Adv.currentDungeon()
    local party = Adv.partyAuthors()
    local hits, formed = {}, {}
    for _, v in pairs(Adv.all()) do
        local inIt = v.leader == my
        for _, m in ipairs(v.members) do if m.a == my then inIt = true end end
        -- GF-028-B (GF-028-A §6.1 P1-2): a raid ticket is never formed or finished by
        -- itself (60% in my party, inside the raid): the leader presses.
        local raid = v.dungeon ~= nil and ns.AdventureData.category(v.dungeon) == "raid"
        if inIt and not raid and not v.closed and v.final and v.slot then
            local ready = Adv.inWindow(v, t) == true and Adv.partyReady(v, party)
            local done = false
            if ready then
                if v.dungeon then done = Adv.inDestination(v)
                elseif questId then
                    for _, q in ipairs(v.quests) do if tonumber(q) == tonumber(questId) then done = true end end
                end
            end
            -- A quest turned in is itself the new start; being inside is a state.
            local doneFires = done
            if v.dungeon or not questId then doneFires = fires("d" .. v.id, done, v.doneBack ~= nil) end
            if doneFires then hits[#hits + 1] = v end
            if not v.formed and fires("p" .. v.id, ready, v.formedBack ~= nil) then formed[#formed + 1] = v end
        end
    end
    local nf = 0
    for _, v in ipairs(formed) do
        local stale = function(at) return not at or at <= (v.formedBack or 0) or at < (v.finalAt or 0) end
        if v.leader == my then
            local mine = listOf(my, "T")
            local e = findIn(mine, v.id)
            if e and stale(e.fp) then e.fp = t; if save("T", mine) then nf = nf + 1 end end
        else
            local list = listOf(my, "A")
            local e = findIn(list, v.id)
            if e and stale(e.fp) then e.fp = t; if save("A", list) then nf = nf + 1 end end
        end
    end
    local n = 0
    for _, v in ipairs(hits) do
        if v.leader == my then
            if Adv.leader(v.id, "auto") then n = n + 1 end
        else
            local list = listOf(my, "A")
            local e = findIn(list, v.id)
            if e and (not e.dt or e.dt <= (v.doneBack or 0)) then
                e.dt = t
                if save("A", list) then n = n + 1; events("observeId", v.id) end -- GF-013
            end
        end
    end
    return n, nf -- 成行 records written, 成團 records written
end

---------------------------------------------------------------------------
-- GF-002-I (R-17.11 - R-17.13): why a ticket is where it is. Read-only: it
-- asks the same functions the state comes from (view, partyReady, inWindow,
-- inDestination, finalDue) and writes nothing; the UI draws only this.
-- Each item: { ok = true | false | nil (not yet), text (2-6 characters),
-- value = a number like "2/3", at / span = times the UI writes as a clock }.
---------------------------------------------------------------------------

Adv.STATE_NAME = { open = "招募中", final = "已定案", formed = "已成團", done = "已成行",
    ended = "已過期", unfinished = "未成行", cancel = "已取消", worker = "上架", closed = "已結案" }
Adv.STATE_NEXT = { open = "final", final = "formed", formed = "done" }

-- GF-UI-P (owner 2026-11-28: 「申請後自己那列寫已定案，會以為整張單定案了」):
-- on someone else's open ticket I am in, the badge says where I stand, in
-- plain words; 已定案 stays the ticket's own word (its time is fixed). The
-- notices say the same (錄取了你 / 遞補上了 / 你在候補 / 邀請你).
--   i 受邀請 (invited, not answered) · p 已申請 (applied, the leader decides)
--   m 已錄取 (a member) · w 候補中 (on the waiting list)
-- The badge has room for 3 characters; the tooltip's first line says it whole.
Adv.MY_STATUS_NAME = { i = "受邀請", p = "已申請", m = "已錄取", w = "候補中" }
Adv.MY_STATUS_TIP = { i = "團長邀請你加入，請按接受或拒絕", p = "你已申請，等團長同意",
    m = "團長已錄取你", w = "你在候補，有人退出就遞補" }
function Adv.myStatus(v, my)
    if not (v and my) or v.leader == my or v.closed then return nil end
    for _, x in ipairs(v.invited or {}) do if x.a == my then return "i" end end
    for _, x in ipairs(v.members or {}) do if x.a == my then return "m" end end
    for _, x in ipairs(v.waitlist or {}) do if x.a == my then return "w" end end
    for _, x in ipairs(v.pending or {}) do if x.a == my then return "p" end end
    return nil
end

-- opts: { now, me, party (a set of authors; default my party) }.
function Adv.whyState(v, opts)
    opts = opts or {}
    local t = opts.now or now()
    local my = opts.me or me()
    local party = opts.party or Adv.partyAuthors()
    local leader = v.leader == my
    local involved = leader
    for _, m in ipairs(v.members) do if m.a == my then involved = true end end
    local function item(okv, text, value, extra)
        local it = { ok = okv, text = text, value = value }
        for k, x in pairs(extra or {}) do it[k] = x end
        return it
    end
    local cap, filled = 0, 0
    for k, n in pairs(v.capacity) do cap = cap + n; filled = filled + n - (v.seats[k] or 0) end
    if Adv.leaderSeat(v) then cap, filled = cap + 1, filled + 1 end -- GF-FIX-ADV: the leader's seat too
    local seats = filled .. "/" .. cap
    local function partyItem()
        if not involved then return item(nil, "隊伍", "-/" .. Adv.autoNeeded(v)) end
        local okP, n, need = Adv.partyReady(v, party)
        return item(okP, "隊伍", n .. "/" .. need)
    end
    local function windowItem()
        if not v.slot then return item(nil, "時段內") end
        local from, to = Adv.autoWindow(v.slot)
        return item(Adv.inWindow(v, t), "時段內", nil, { span = { from, to } })
    end
    local cur, nxt, action = {}, {}, nil
    local st = v.state
    if st == "open" then
        cur[#cur + 1] = item(true, "錄取", seats)
        if v.overAt then cur[#cur + 1] = item(nil, "期限", nil, { at = v.overAt }) end
        if #v.slots > 1 then
            nxt[#nxt + 1] = item(false, "定案")
            action = "finalize"
        else
            nxt[#nxt + 1] = item(false, "錄取", "0/1")
        end
    elseif st == "final" then
        cur[#cur + 1] = item(true, "定案")
        if v.overAt then cur[#cur + 1] = item(nil, "期限", nil, { at = v.overAt }) end
        nxt[#nxt + 1] = item(v.full, "滿員", seats)
        nxt[#nxt + 1] = item(nil, "或", nil, { sep = true })
        nxt[#nxt + 1] = partyItem()
        nxt[#nxt + 1] = windowItem()
        action = "form"
    elseif st == "formed" then
        cur[#cur + 1] = item(true, "定案")
        local by = v.formedBy
        if by == "full" then cur[#cur + 1] = item(true, "滿員", seats)
        elseif by == "party" then cur[#cur + 1] = item(true, "隊伍")
        elseif by == "kept" then cur[#cur + 1] = item(true, "退回")
        else cur[#cur + 1] = item(true, "組隊") end
        if v.unfinishedAt then cur[#cur + 1] = item(nil, "期限", nil, { at = v.unfinishedAt }) end
        nxt[#nxt + 1] = windowItem()
        nxt[#nxt + 1] = partyItem()
        if v.dungeon then
            local inside -- nil for someone outside the ticket (their place says nothing)
            if involved then inside = Adv.inDestination(v) end
            nxt[#nxt + 1] = item(inside, "目的地")
        else
            nxt[#nxt + 1] = item(nil, "交任務")
        end
        if v.doneBack then nxt[#nxt + 1] = item(false, "自動") end
        action = "done"
    elseif st == "done" then
        cur[#cur + 1] = item(true, v.auto and "自動" or "完成")
        action = "back"
    elseif st == "ended" then
        cur[#cur + 1] = item(false, "成團")
        cur[#cur + 1] = item(true, "時段過", nil, { at = v.closedAt })
        action = "reopen"
    elseif st == "unfinished" then
        cur[#cur + 1] = item(true, "成團")
        cur[#cur + 1] = item(false, "成行")
        cur[#cur + 1] = item(true, "時段後", "24h")
        action = "reopen"
    else -- cancel
        if v.closeReason == "offline" then
            cur[#cur + 1] = item(false, "團長在線")
            cur[#cur + 1] = item(true, "時段開始")
        else
            cur[#cur + 1] = item(true, "取消")
        end
        action = "reopen"
    end
    local groups = { { state = st, name = Adv.STATE_NAME[st], items = cur } }
    local nextState = Adv.STATE_NEXT[st]
    if nextState then groups[2] = { state = nextState, name = Adv.STATE_NAME[nextState], items = nxt } end
    -- GF-UI-P: mine = my own status on it (Adv.myStatus); the badge's name is then mine,
    -- ticketName keeps the ticket's (the tooltip shows both).
    local mine = Adv.myStatus(v, my)
    return { state = st, name = mine and Adv.MY_STATUS_NAME[mine] or Adv.STATE_NAME[st], groups = groups,
        action = leader and action or nil, due = leader and Adv.finalDue(v, t) or nil,
        mine = mine, mineTip = mine and Adv.MY_STATUS_TIP[mine] or nil, ticketName = Adv.STATE_NAME[st] }
end

-- When a worker ticket ends by itself: the 24 hours, or its last slot when every slot has an end.
function Adv.workerEnd(slots, ex)
    local last
    for _, sl in ipairs(slots or {}) do
        local fin = Adv.slotEnd(sl)
        if not fin then last = nil; break end
        if not last or fin > last then last = fin end
    end
    if last and ex then return math.min(last, ex) end
    return ex or last
end

-- R-17.10: my worker ticket (Adv.myWorker()) or anyone's (Adv.workers()[a]).
function Adv.whyWorker(w)
    local ex = w.expires or (w.entry and w.entry.ex)
    if w.closed then
        return { state = "closed", name = Adv.STATE_NAME.closed, action = "reopen",
            groups = { { state = "closed", name = Adv.STATE_NAME.closed,
                items = { { ok = false, text = "期限", at = w.closedAt } } } } }
    end
    return { state = "worker", name = Adv.STATE_NAME.worker,
        groups = { { state = "worker", name = Adv.STATE_NAME.worker, items = {
            { ok = true, text = "時段", value = tostring(#(w.slots or {})) },
            { ok = nil, text = "期限", at = Adv.workerEnd(w.slots, ex) } } } } }
end

---------------------------------------------------------------------------
-- Upload (savedvariables §adventure): the readable shape
---------------------------------------------------------------------------

Adv.UPLOAD_TICKETS, Adv.UPLOAD_ACTIONS, Adv.UPLOAD_DECISIONS = 20, 50, 40
local ROLE = { t = "tank", h = "healer", d = "dps" }
local STATUS = { o = "open", g = "departed", c = "done", x = "cancel" }
local ACT = { ap = "apply", wd = "withdraw", ia = "accept", ir = "refuse" }
local DEC = { k = "kick", p = "approve", i = "invite" }
local TAG_NAMES = { { "quest", 1 }, { "repeat", 2 }, { "slow", 4 }, { "fast", 8 }, { "voice", 16 } }
local function validId(id) return type(id) == "string" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end

local function timeOf(mode, from, to)
    if mode == "n" or not (from and to) then return { mode = "now" } end
    return { mode = mode == "f" and "future" or "today", from = from, to = to }
end
-- GF-002-H (proposal for upload-api v1.6): every slot with its id.
-- { id, mode = "now"|"at", from, length (seconds, nil = none), to (from + length,
-- or from + 30 min without a length: the 0.12.x readers keep a to) }.
local function timesOf(slots)
    local out = {}
    for _, sl in ipairs(slots) do
        local from = sl.s
        out[#out + 1] = { id = sl.id, mode = sl.now and "now" or "at", from = from, length = sl.d,
            to = from and (from + (sl.d or Adv.SLACK)) or nil }
    end
    return out
end
local function idsOf(s)
    local set = Adv.decodeIds(s)
    if not set then return nil end
    local out = {}
    for i = 1, 5 do if set[i] then out[#out + 1] = i end end
    return out
end
local PHASE = { open = "open", full = "open", final = "open", formed = "formed", done = "done", ended = "ended",
    unfinished = "unfinished", cancel = "cancel" }

function Adv.ticketUpload(e, view)
    local quests = {}
    for _, q in ipairs(splitDots(e.qs)) do if tonumber(q) then quests[#quests + 1] = tonumber(q) end end
    local tags = {}
    for _, tg in ipairs(TAG_NAMES) do if math.floor((e.tg or 0) / tg[2]) % 2 == 1 then tags[#tags + 1] = tg[1] end end
    local out = {
        src = "g", ver = e.ver or 1, created = e.cr, dungeon = e.ds ~= "" and e.ds or nil,
        quests = #quests > 0 and quests or nil, time = timeOf(e.tm, e.s, e.e),
        tags = #tags > 0 and tags or nil, note = (e.nt and e.nt ~= "") and Adv.cleanNote(e.nt) or nil,
        admit = e.md == "c" and "consent" or "direct", status = STATUS[e.st] or "open", statusAt = e.sa,
        -- GF-016-T (T6): the same sequence as its log records; absent on older entries.
        revision = (type(e.rv) == "number" and e.rv >= 1) and e.rv or nil,
    }
    -- GF-002-H: the slots, the finalized one and the phase (成團 / 成行 / 成團未成行).
    local slots = Adv.entrySlots(e)
    out.times = timesOf(slots)
    local v = view or Adv.get(e.id)
    out.final = (v and v.final) or e.fx
    out.finalAt = (v and v.finalAt) or e.fa
    out.formedAt = (v and v.formedAt) or e.fm
    out.phase = v and PHASE[v.state] or nil
    if e.rs and e.st == "x" then out.reason = e.rs end
    if e.st == "x" and e.rs == "unfinished" then out.status = "unfinished" end
    if out.dungeon then out.slots = { tank = e.rt or 1, healer = e.rh or 1, dps = e.rd or 3 }
    else out.size = e.sz or 5 end
    local list = Adv.decodeDecisions(e.dc)
    table.sort(list, function(x, y) return x.t > y.t end)
    for i = 1, math.min(#list, Adv.UPLOAD_DECISIONS) do
        local d = list[i]
        out.decisions = out.decisions or {}
        local guid = S().guidOf(d.a)
        if not out.decisions[guid] then
            out.decisions[guid] = { d = DEC[d.k], at = d.t }
            if d.k == "i" then out.decisions[guid].slots = idsOf(Adv.decodePairs(e.iv)[d.a]) end
        end
    end
    return out
end

-- The author's adventure part, or nil when there is nothing.
-- GF-035-D (contract §3, D-024): a ticket goes up only with the fields
-- ticketUpload names, so xn (the names of people from outside the guild, who
-- never agreed to the site) and xg never reach it; db.xg is never read here.
function Adv.uploadFor(a)
    if not a then return nil end
    local out = {}
    local t = now()
    local trec = led:get(a, "T")
    if trec then
        local entries = {}
        for _, e in ipairs(Adv.decodeList(trec.v) or {}) do
            local ended = e.st == "x" or e.st == "c"
            if validId(e.id) and e.id:sub(1, 1) == "a" and not (ended and t - (e.sa or t) >= Adv.KEEP_CLOSED) then
                entries[#entries + 1] = { e = e, ended = ended, at = e.sa or 0 }
            end
        end
        -- Over the cap: the ones that ended longest ago go first.
        table.sort(entries, function(x, y)
            if x.ended ~= y.ended then return not x.ended end
            if x.at ~= y.at then return x.at > y.at end
            return x.e.id < y.e.id
        end)
        local value, n = {}, 0
        for _, it in ipairs(entries) do
            if n >= Adv.UPLOAD_TICKETS then break end
            value[it.e.id] = Adv.ticketUpload(it.e)
            n = n + 1
        end
        if n > 0 then out.tickets = { recordedAt = trec.t, value = value } end
    end
    local wrec = led:get(a, "W")
    local w = wrec and (Adv.decodeList(wrec.v) or {})[1]
    if w and w.st ~= "x" and (w.ex or 0) > t then
        local quests = {}
        for _, q in ipairs(splitDots(w.qs)) do if tonumber(q) then quests[#quests + 1] = tonumber(q) end end
        local times = {}
        for _, sl in ipairs(Adv.workerSlots(w)) do
            if sl.now then times[#times + 1] = { id = sl.id, mode = "now", from = sl.s, length = sl.d }
            else
                local today = Adv.localDay(sl.s) == Adv.localDay(t)
                times[#times + 1] = { id = sl.id, mode = today and "today" or "future", from = sl.s,
                    to = sl.s + (sl.d or Adv.SLACK), length = sl.d }
            end
        end
        out.worker = { recordedAt = wrec.t, value = { dungeons = splitDots(w.ds), quests = quests, allQuests = w.qa == "1",
            main = ROLE[w.rm] or "dps", alt = ROLE[w.ra], times = times, expires = w.ex } }
        if #out.worker.value.dungeons == 0 then out.worker.value.dungeons = nil end
        if #quests == 0 then out.worker.value.quests = nil end
    end
    local arec = led:get(a, "A")
    if arec then
        local views = Adv.all()
        local entries = {}
        for _, e in ipairs(Adv.decodeList(arec.v) or {}) do
            local v = views[e.id]
            local recent = v and not (v.closed and v.closedAt and t - v.closedAt >= Adv.KEEP_CLOSED)
            if validId(e.id) and ACT[e.ac] and (recent or t - (e.at or 0) < Adv.KEEP_CLOSED) then
                entries[#entries + 1] = { e = e, ended = not v or v.closed, at = e.at or 0 }
            end
        end
        table.sort(entries, function(x, y)
            if x.ended ~= y.ended then return not x.ended end
            if x.at ~= y.at then return x.at > y.at end
            return x.e.id < y.e.id
        end)
        local value, n = {}, 0
        for _, it in ipairs(entries) do
            if n >= Adv.UPLOAD_ACTIONS then break end
            local e = it.e
            value[e.id] = { a = ACT[e.ac], at = e.at, firstAt = e.ap or e.at, role = ROLE[e.ro], slots = idsOf(e.sx) }
            n = n + 1
        end
        if n > 0 then out.actions = { recordedAt = arec.t, value = value } end
    end
    -- GF-002-H (R-16.18, R-16.19): the completion log. Mine: what this computer
    -- keeps (30 days / 50); anyone's: the closed tickets still in the ledger.
    local log, logAt = {}, 0
    if a == me() then
        for _, r in ipairs(Adv.pruneLog(Adv.myLog(), t)) do log[r.id] = r; logAt = math.max(logAt, r.at or 0) end
    end
    if trec then
        for _, e in ipairs(Adv.decodeList(trec.v) or {}) do
            local r = validId(e.id) and Adv.logRecord(e, Adv.get(e.id))
            -- GF-016-T: a later revision of the ticket (another computer of mine stepped
            -- back) replaces what this computer kept.
            local had = r and log[r.id]
            if r and (not had or (r.rv and (had.rv or 0) < r.rv)) then log[r.id] = r; logAt = math.max(logAt, r.at or 0) end
        end
    end
    local value, n = {}, 0
    for id, r in pairs(log) do
        local members = {}
        local keys = {}
        for who in pairs(Adv.decodePairs(r.mb)) do keys[#keys + 1] = who end
        table.sort(keys)
        local roles = Adv.decodePairs(r.mb)
        for _, who in ipairs(keys) do members[#members + 1] = { guid = S().guidOf(who), role = ROLE[roles[who]] or "member" } end
        local quests = {}
        for _, q in ipairs(splitDots(r.qs)) do if tonumber(q) then quests[#quests + 1] = tonumber(q) end end
        -- GF-016-T: at (T1), by (T2), revision (T6): only what the record holds
        -- (records from before 0.16.13 have no by / rv; nothing is made up).
        value[id] = { dungeon = r.ds, quests = #quests > 0 and quests or nil, slotStart = r.fs, formedAt = r.fm,
            doneAt = r.dn, status = r.st, members = members, auto = r.auto or nil,
            at = type(r.at) == "number" and r.at or nil, by = (r.by == "leader" or r.by == "seen") and r.by or nil,
            revision = type(r.rv) == "number" and r.rv >= 1 and r.rv or nil }
        n = n + 1
    end
    if n > 0 then out.log = { recordedAt = logAt, value = value } end
    -- GF-016-T (T5): my deleted tickets (only in my own upload: character.self).
    if a == me() and ns.db and type(ns.db.adventure) == "table" and type(ns.db.adventure.removed) == "table" then
        local map = Adv.pruneRemoved(Adv.myRemoved(), t)
        local rv, rn, rAt = {}, 0, 0
        for id, r in pairs(map) do
            if validId(id) then rv[id] = { at = r.at, why = r.why }; rn = rn + 1; rAt = math.max(rAt, r.at) end
        end
        if rn > 0 then out.removed = { recordedAt = rAt, value = rv } end
    end
    if not out.tickets and not out.worker and not out.actions and not out.log and not out.removed then return nil end
    return out
end

-- { aT, aW, aA = { t, h } }: member.share change detection.
function Adv.uploadState(a)
    local out = {}
    for _, g in ipairs({ "T", "W", "A" }) do
        local r = a and led:get(a, g)
        if r then out["a" .. g] = { t = r.t, h = r.h } end
    end
    return out
end

---------------------------------------------------------------------------
-- R-7.2: invite everyone online and accepted
---------------------------------------------------------------------------

-- The names to invite (full Name-Realm), online and accepted, not me.
function Adv.inviteList(v)
    local out = {}
    for _, m in ipairs(v.members) do
        if m.a ~= me() and Adv.isOnline(m.a) then
            local mm = Adv.member(m.a)
            if mm then out[#out + 1] = mm.name end
        end
    end
    return out
end

local inviteQueue = {}
-- GF-FIX-D (review 低-24): a refused invitation (a protected call) gives no error
-- to pcall; the client sends ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN instead.
-- Either one during 組隊's loop (or false back from the call) stops it: the rest wait
-- for one click each (下一位). Registered with pcall; without them it is as before.
local inviteBlocked = false
do
    local okF, f = pcall(CreateFrame, "Frame")
    if okF and f then
        for _, e in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(f.RegisterEvent, f, e) end
        f:SetScript("OnEvent", function(_, _, addon)
            if addon == nil or addon == "GreenFangToolkit" then inviteBlocked = true end
        end)
        Adv.blockedFrame = f
    end
end
-- From a button click. Tries to invite everyone; when the client refuses
-- (protected, not verified on 16001), the rest wait for one click each.
function Adv.form(id)
    local v = Adv.get(id)
    if not v or v.leader ~= me() then return 0, "not-leader" end
    -- GF-002-H (R-16.8): 組隊 needs the finalized slot; one slot is finalized here.
    if not v.final then
        if #v.slots ~= 1 then return 0, "not-final" end
        Adv.leader(id, "finalize", v.slots[1].id)
    end
    local names = Adv.inviteList(v)
    local invite = (type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" and C_PartyInfo.InviteUnit)
        or (type(InviteUnit) == "function" and InviteUnit) or nil
    -- GF-002-I (R-17.3): 組隊 only sends the invitations; 成團 comes by itself.
    if not invite then inviteQueue = names; return 0, "no-api" end
    local n = 0
    inviteQueue = {}
    for i, name in ipairs(names) do
        inviteBlocked = false
        local ok, res = pcall(invite, name)
        if ok and res ~= false and not inviteBlocked then n = n + 1 else
            for j = i, #names do inviteQueue[#inviteQueue + 1] = names[j] end
            break
        end
    end
    return n, #inviteQueue > 0 and "one-by-one" or "ok"
end
function Adv.inviteNext()
    local name = table.remove(inviteQueue, 1)
    if not name then return nil end
    local invite = (type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" and C_PartyInfo.InviteUnit) or InviteUnit
    if type(invite) == "function" then pcall(invite, name) end
    return name
end
function Adv.pendingInvites() return inviteQueue end

function Adv.resetSession()
    cache = { version = -1 }
    rowsCache, workersCache = {}, {}
    localRev = localRev + 1
    for k in pairs(offlineSince) do offlineSince[k] = nil end
    rosterRow = nil -- GF-031-A (R13-33)
    inviteQueue = {}
    here = nil
    Adv.addUndo = {} -- GF-056-A
    Adv.resetEdges()
    led:resetSession()
end

---------------------------------------------------------------------------
-- GF-014-04: 業務通知 for what others did on adventure tickets (Notify.lua).
-- Three kinds, one switch each:
--   adv_signup  my ticket: someone signed up (or took my invite)
--   adv_result  a ticket I signed up for: the leader took me (錄取), invited
--               me, sent me away, or I moved up from the waitlist (遞補)
--   adv_final   a ticket I am in: its time was finalized, or it was cancelled
-- One event = one fact with its own key ("<id>|refill|<time>"), announced once
-- ever (Notify.once). 錄取 is seen as my own status going from 待審核 to
-- 已錄取 (memory: Notify.memory("adv_result").st, my last status per ticket).
-- My own steps (apply, withdraw, accept, my own ticket's changes) are never
-- announced to me. In combat the scan waits for the end of combat. One scan
-- per change (Adv.onChange, next frame) over the cached views (Adv.all).
---------------------------------------------------------------------------

Adv.notifyStats = { scans = 0, events = 0, pushed = 0, waited = 0 }
local function Nt() return ns.Notify end

local function plain(t) return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function personName(a)
    local m = a and Adv.member(a)
    return m and m.name and ns.shortName(m.name) or "有人"
end
function Adv.notifyDest(v)
    local U = ns.AdventureUI
    local d = (U and U.destText) and plain(U.destText(v)) or str(v.dungeon or v.zone or "")
    return d ~= "" and ("「" .. d .. "」") or "冒險單"
end
local function slotText(v)
    local U = ns.AdventureUI
    if not (U and U.slotText and v.slot) then return "" end
    return plain(U.slotText(v.slot))
end

local function statusOf(v, my)
    for _, m in ipairs(v.members) do if m.a == my then return "m", m end end
    for _, w in ipairs(v.waitlist) do if w.a == my then return "w", w end end
    for _, p in ipairs(v.pending) do if p.a == my then return "p", p end end
    return nil
end

-- The events of one ticket for me: { { module, key, at, text, group } }.
-- prev = my status on it at the last scan ("m" / "w" / "p" / nil).
-- prevInvite = when I was invited to it at the last scan (GF-021-B), or nil.
function Adv.notifyEvents(v, my, prev, t, prevInvite)
    local out = {}
    if not (v and my) then return out end
    local destText
    local function dest() destText = destText or Adv.notifyDest(v); return destText end
    local function add(module, key, at, text, group)
        out[#out + 1] = { module = module, key = v.id .. "|" .. key, at = at, text = text, group = group }
    end
    -- GF-014-05 adv_remind: 60 / 15 minutes before the start (Adv.reminder, the ❗'s rule).
    local function remind()
        local r = Adv.reminder(v, t)
        local before = r and tonumber(r.key:match("|remind|(%d+)$"))
        local start = before and Adv.reminderStart(v)
        if start then
            add("adv_remind", "remind|" .. before .. "|" .. start, start - before,
                "冒險單 " .. dest() .. string.format(" 再 %d 分鐘開打", math.floor(before / 60)))
        end
    end
    if v.leader == my then
        if v.closed then return out end
        for _, list in ipairs({ v.members, v.waitlist, v.pending }) do
            for _, x in ipairs(list) do
                if x.a ~= my and x.mgr then
                    -- GF-060-A: a 團本管理者 added them (adv_signup, §3.6).
                    add("adv_signup", "mgradd|" .. x.a .. "|" .. tostring(x.addedAt or 0), x.addedAt,
                        personName(x.mgr) .. " 把 " .. personName(x.a) .. " 加進了你的冒險單 " .. dest())
                elseif x.a ~= my and not x.added then -- GF-056-A: not the people I added myself
                    add("adv_signup", "sign|" .. x.a .. "|" .. tostring(x.at or 0), x.at, nil,
                        { a = x.a, pending = list == v.pending })
                end
            end
        end
        -- GF-014-05 adv_leader: 待定案, 成員遞補, 候補的職工單過期離開 (重開 is not announced).
        if Adv.finalDue(v, t) then
            local first = Adv.firstSlotStart(v)
            if first then
                add("adv_leader", "due|" .. first, first - Adv.FINAL_DUE,
                    "冒險單 " .. dest() .. " 快開打了，還沒定案時間")
            end
        end
        for _, m in ipairs(v.members) do
            if m.refilled and m.a ~= my then
                add("adv_leader", "refill|" .. m.a .. "|" .. tostring(m.refilled), m.refilled,
                    personName(m.a) .. " 從候補遞補進了你的冒險單 " .. dest())
            end
        end
        -- GF-056-A: someone I added left by themselves (their 退出 counts).
        for a, at in pairs(v.selfLeft or {}) do
            if t - at < Adv.KEEP_CLOSED then
                add("adv_leader", "selfleft|" .. a .. "|" .. at, at, personName(a) .. " 自己退出了你的冒險單 " .. dest())
            end
        end
        for _, g in ipairs(v.workerGone or {}) do
            if g.at and t - g.at < Adv.KEEP_CLOSED then
                add("adv_leader", "gone|" .. tostring(g.a) .. "|" .. g.at, g.at,
                    personName(g.a) .. " 的職工單過期，離開了你的冒險單 " .. dest() .. " 的候補")
            end
        end
        remind()
        return out
    end
    local st, mine = statusOf(v, my)
    local function leader() return personName(v.leader) end
    if not v.closed then
        -- GF-014-05 adv_update: the leader changed it after I was in or waiting.
        local involvedAt = (st == "m" or st == "w") and mine and mine.at or nil
        if v.edited and involvedAt and v.edited > involvedAt then
            add("adv_update", "edited|" .. tostring(v.edited), v.edited, leader() .. " 改了冒險單 " .. dest() .. " 的內容，請確認")
        end
        if st == "m" then remind() end
        for _, i in ipairs(v.invited) do
            if i.a == my then add("adv_result", "invite|" .. tostring(i.at), i.at, leader() .. " 邀請你加入冒險單 " .. dest()) end
        end
        -- GF-021-B: the leader took the invitation back (撤回), before my answer or
        -- while my 接受 was on its way (the leader wins). My own 婉拒 is not news.
        if not st and not Adv.invitedNow(v, my) and not v.kicked[my] then
            local refused = v.refused and v.refused[my]
            local lost = v.lostAccept and v.lostAccept[my]
            if prevInvite and not (refused and refused >= prevInvite) then
                add("adv_result", "uninvite|" .. tostring(prevInvite), t, leader() .. " 撤回了邀請：冒險單 " .. dest())
            elseif lost and (prev == "m" or prev == "w" or prev == "p") then
                add("adv_result", "uninvite|a|" .. tostring(lost), t, leader() .. " 撤回了邀請：冒險單 " .. dest())
            end
        end
        -- GF-056-A: the leader added me (adv_result, as 錄取).
        if st and (mine.added or mine.mgr) and mine.addedAt then
            add("adv_result", "added|" .. tostring(mine.addedAt), mine.addedAt,
                (mine.mgr and personName(mine.mgr) or leader()) .. " 把你加進了冒險單 " .. dest() -- GF-060-A: or a 團本管理者
                .. (st == "w" and "（候補）" or ""))
        end
        if st == "m" and mine.refilled then
            add("adv_result", "refill|" .. tostring(mine.refilled), mine.refilled, "你從候補遞補上了冒險單 " .. dest())
        elseif st == "m" and prev == "p" then
            add("adv_result", "admit", t, leader() .. " 錄取了你：冒險單 " .. dest())
        end
        if not st and v.kicked[my] then
            add("adv_result", "kick|" .. tostring(v.kicked[my]), v.kicked[my],
                prev == "p" and (leader() .. " 沒有錄取你：冒險單 " .. dest()) or (leader() .. " 把你移出了冒險單 " .. dest()))
        end
        local signedAt = mine and mine.at
        if st and v.finalAt and v.slotById and #v.slots > 1 and signedAt and v.finalAt > signedAt then
            local when = slotText(v)
            add("adv_final", "final|" .. tostring(v.finalAt), v.finalAt,
                "冒險單 " .. dest() .. " 定案了" .. (when ~= "" and ("：" .. when) or "") .. (st == "w" and "（你在候補）" or ""))
        end
    elseif st and v.state == "cancel" then
        local offline = v.closeReason == "offline"
        add("adv_final", "cancel|" .. (offline and "offline" or tostring(v.closedAt or 0)), offline and t or v.closedAt,
            offline and ("隊長離線太久，冒險單 " .. dest() .. " 已取消") or (leader() .. " 取消了冒險單 " .. dest()))
    elseif (st == "m" or st == "w") and (v.state == "ended" or v.state == "unfinished")
        and v.closedAt and t - v.closedAt < Adv.KEEP_CLOSED then
        -- GF-014-05 adv_update: 過期 / 未成行 (成行 is not announced).
        add("adv_update", "end|" .. v.state, v.closedAt, v.state == "ended"
            and ("冒險單 " .. dest() .. " 已過期，沒有成團") or ("冒險單 " .. dest() .. " 成團但未成行，已結束"))
    end
    return out, st
end

function Adv.notifyScan()
    local N = Nt()
    if not N then return 0 end
    if ns.inCombat() then Adv.notifyStats.waited = Adv.notifyStats.waited + 1; Adv.notifyPending = true; return 0 end
    Adv.notifyPending = false
    local my = me()
    if not my or ns.guildState() ~= "guild" then return 0 end
    Adv.notifyStats.scans = Adv.notifyStats.scans + 1
    local t = now()
    local mem = N.memory("adv_result")
    if type(mem.st) ~= "table" then mem.st = {} end
    if type(mem.iv) ~= "table" then mem.iv = {} end -- GF-021-B: [id] = when I was invited
    local views, pushed = Adv.all(), 0
    local function push(n)
        local r = N.push(n)
        if r == "stored" or r == "merged" or r == "quiet" or r == "queued" then pushed = pushed + 1 end
    end
    for id, v in pairs(views) do
        local list, st = Adv.notifyEvents(v, my, mem.st[id], t, mem.iv[id])
        local signups = {}
        for _, ev in ipairs(list) do
            if N.once(ev.module, ev.key, ev.at) then
                Adv.notifyStats.events = Adv.notifyStats.events + 1
                if N.fresh(ev.module, ev.at) then
                    if ev.group then signups[#signups + 1] = ev.group
                    else push({ module = ev.module, key = ev.module .. "|" .. id, text = ev.text, target = { page = "adventure", id = id }, overflow = true }) end
                end
            end
        end
        if #signups > 0 then
            local waiting = false
            for _, g in ipairs(signups) do if g.pending then waiting = true end end
            local who = personName(signups[1].a) .. (#signups > 1 and string.format(" 等 %d 人", #signups) or "")
            push({ module = "adv_signup", key = "signup|" .. id,
                text = who .. " 報名了你的冒險單 " .. Adv.notifyDest(v) .. (waiting and "，等你審核" or ""),
                target = { page = "adventure", id = id }, overflow = true })
        end
        if v.leader ~= my then
            mem.st[id] = st
            local inv = Adv.invitedNow(v, my)
            mem.iv[id] = inv and inv.at or nil
        end
    end
    Adv.notifyStats.pushed = Adv.notifyStats.pushed + pushed
    for id in pairs(mem.st) do if not views[id] then mem.st[id] = nil end end
    for id in pairs(mem.iv) do if not views[id] then mem.iv[id] = nil end end
    for _, module in ipairs({ "adv_signup", "adv_result", "adv_final", "adv_update", "adv_remind", "adv_leader" }) do
        N.forget(module, function(k) local id = k:match("^(.-)|"); return id ~= nil and views[id] ~= nil end)
    end
    return pushed
end
function Adv.notifySoon() ns.coalesce("adventure-notify", 0, Adv.notifyScan) end
Adv.onChange(Adv.notifySoon)
ns.notifyHooks = ns.notifyHooks or {}
table.insert(ns.notifyHooks, function() if Adv.notifyPending then Adv.notifyScan() end end)

---------------------------------------------------------------------------
-- GF-035-D (X2, contract docs/contracts/cross-guild.md v0.2 §6.2, §3, §4,
-- §14): adventure tickets for people outside the guild, on the transport
-- core (CrossGuild.lua, X0). Off (the 跨公會 switch) = nothing here runs and
-- every ticket is as in 0.16.53.
--   T  my 不限定 tickets (snapshot, at most 3): only the fields of §6.2
--      (destination, zone, slots within 7 days, open seats, levels, tags,
--      the note, how many from outside). Never names, signups, the event
--      record, late counts or the completion log.
--   S  a signup from outside, "@leader" (ticket, role, slots, version, a|x)
--   D  the leader's answer, "@that person" only (k 收 / w 候補 / r 不收 /
--      x the cancel arrived). Nobody else learns who signed up.
-- In the guild ledger a ticket gets two string fields older versions keep
-- as they are: xg = "1" (不限定) and xn (the short names of the people from
-- outside the leader took, "," apart, at most 10; never uploaded: uploadFor).
-- Outside signups (leader side) are kept in db.xg.got.S (cleared when the
-- switch goes off); my own signups in db.xg.own.S; my tickets without a
-- guild in db.xg.own.T.list. Nothing from outside enters Adv.all(), so the
-- event record, the completion log and the uploads never see it.
---------------------------------------------------------------------------

local function XG() return ns.CrossGuild end
Adv.XG_MAX_EXT = 10            -- xn: at most 10 names (contract §3)
Adv.XG_MAX_SIGNUPS = 10        -- open outside signups kept per ticket
Adv.XG_SLOT_DAYS = 7           -- contract §4: a ticket's slots within 7 days
Adv.XG_NO_TIME_KEEP = 86400    -- 現在 without a length: 24 hours (contract §10.4)
Adv.XG_SIGNUP_KEEP = 7 * 86400 -- signups go 7 days after they last changed
Adv.XG_RESEND = 300            -- an unanswered signup goes again (the leader heard) after this
Adv.XG_FUTURE = 600            -- contract §4: created at most 10 minutes ahead

function Adv.xgOn() local X = XG(); return X ~= nil and X.isOn() == true end
function Adv.xgActive() local X = XG(); return X ~= nil and X.active() == true end
-- No guild, 跨公會 on: my tickets live in db.xg.own.T (D-030 補充: always 不限定).
function Adv.xgNoGuild() return Adv.xgOn() and ns.guildState() == "none" end

-- The xg field of a new / edited ticket: "1" for 不限定, nil otherwise (and
-- always nil while the switch is off: the entry is then the 0.16.53 one).
function Adv.xgScopeField(o)
    if not Adv.xgOn() then return nil end
    local scope = o and o.scope or XG().defaultScope("T")
    if ns.guildState() == "none" then scope = "x" end
    return scope == "x" and "1" or nil
end

-- A note that may go outside (contract §10.3: no web addresses, gold, levelling).
function Adv.xgNoteOK(note)
    local n = Adv.cleanNote(note)
    return n == "" or XG().noteCheck(n) ~= nil
end

-- 改成只在公會內／不限定 on my open guild ticket (contract §11: either way, any time).
function Adv.xgSetScope(id, scope)
    if not Adv.xgOn() or ns.guildState() == "none" then return false, "off" end
    local mine = listOf(me(), "T")
    local e = findIn(mine, id)
    if not e then return false, "unknown" end
    if e.st == "x" or e.st == "c" then return false, "closed" end
    local want = scope == "x" and "1" or nil
    if want and not Adv.xgNoteOK(e.nt) then return false, "xg-note" end
    if e.xg == want then return true end
    e.xg = want
    local ok, why = save("T", mine)
    if ok then Adv.xgCheck() end
    return ok, why
end

-- xn <-> { short names }. nil when empty.
function Adv.decodeExternal(s)
    if s == nil or s == "" then return nil end
    local out = {}
    for name in str(s):gmatch("[^,]+") do
        name = Adv.shownText(name)
        if name ~= "" and #out < Adv.XG_MAX_EXT then out[#out + 1] = name end
    end
    return #out > 0 and out or nil
end
function Adv.encodeExternal(list)
    local out = {}
    for _, n in ipairs(list or {}) do
        n = Adv.cleanNote((ns.cleanText(n, 120):gsub(",", "")))
        if n ~= "" and #out < Adv.XG_MAX_EXT then out[#out + 1] = n end
    end
    return #out > 0 and table.concat(out, ",") or nil
end

---------------------------------------------------------------------------
-- My tickets without a guild (db.xg.own.T.list): the same entry shape as
-- the guild's T, ids "x<hash(my author key)>.<time>.<seq>" (contract §5.4).
---------------------------------------------------------------------------

function Adv.xgOwnList()
    local own = XG().own("T")
    if type(own.list) ~= "table" then own.list = {} end
    return own.list
end

-- 現在 without a length ends 24 hours after it was set; ended ones go after a day.
local function ownOver(e, v, t)
    if v.closed then return v.closedAt or t end
    for _, sl in ipairs(v.slots or {}) do
        if sl.now and not sl.d and t >= (sl.s or e.cr or t) + Adv.XG_NO_TIME_KEEP then return t end
    end
    return nil
end
function Adv.xgPruneOwn(t)
    t = t or now()
    local list = Adv.xgOwnList()
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) ~= "table" or not e.id then table.remove(list, i)
        else
            if e.st == "o" then
                local over = ownOver(e, Adv.view(e, me(), nil, { now = t }), t)
                if over then e.st, e.sa, e.rs = "x", over, "time" end
            end
            if e.st ~= "o" and t - (e.sa or t) >= Adv.KEEP_CLOSED then table.remove(list, i) end
        end
    end
    return list
end

function Adv.xgOwnViews(t)
    local out = {}
    if not Adv.xgOn() then return out end
    t = t or now()
    for _, e in ipairs(Adv.xgPruneOwn(t)) do
        local v = Adv.view(e, me(), nil, { now = t })
        v.own = true
        if e.st ~= "o" then v.closed = true; v.state = v.state == "open" and "cancel" or v.state end
        out[#out + 1] = { e = e, view = v }
    end
    return out
end

local xgSeq = 0
function Adv.xgOpenOwn(o)
    local list = Adv.xgPruneOwn()
    local open = 0
    for _, e in ipairs(list) do if e.st == "o" then open = open + 1 end end
    if open >= Adv.MAX_TICKETS then return nil, "too-many" end
    if not o.dungeon and not (o.quests and #o.quests > 0) and not Adv.cleanZone(o.zone) then return nil, "no-destination" end
    local t = now()
    local slots, why = Adv.cleanSlots(o, t)
    if not slots then return nil, why end
    local note = Adv.cleanNote(o.note)
    if note ~= "" and not XG().noteCheck(note) then return nil, "xg-note" end
    local key = XG().myKey()
    if not key then return nil, "no-key" end
    local qs = {}
    for i, q in ipairs(o.quests or {}) do if i <= Adv.MAX_QUESTS then qs[#qs + 1] = tostring(q) end end
    local id
    repeat
        xgSeq = xgSeq + 1
        id = "x" .. S().hash(key) .. "." .. b36(t) .. "." .. b36(xgSeq)
        local used = false
        for _, e in ipairs(list) do if e.id == id then used = true end end
    until not used
    local tm, s, fin = Adv.legacyTime(slots, nil, t)
    list[#list + 1] = {
        id = id, src = "x", ver = Adv.VERSION, cr = t, ds = o.dungeon or "", qs = table.concat(qs, "."),
        ql = Adv.encodeQuestLevels(qs, Adv.questLog()), qn = Adv.encodeQuestNames(qs, Adv.questLog()),
        zn = (not o.dungeon) and Adv.cleanZone(o.zone) or nil,
        tm = tm, s = s, e = fin, ts = Adv.encodeTimes(slots),
        rt = Adv.cleanCount(o.roles and o.roles.t, "rt"), rh = Adv.cleanCount(o.roles and o.roles.h, "rh"),
        rd = Adv.cleanCount(o.roles and o.roles.d, "rd"),
        sz = (not o.dungeon) and Adv.cleanCount(o.size or 5, "sz") or nil, tg = o.tags or 0, nt = note,
        md = "a", lr = o.leaderRole, st = "o", sa = t, lv = ns.num(ns.call(UnitLevel, "player")), xg = "1",
    }
    Adv.xgCheck()
    Adv.xgNotify()
    return id
end

-- 移除 my ticket without a guild (the outside sees it go with the next snapshot).
function Adv.xgCancelOwn(id)
    for _, e in ipairs(Adv.xgOwnList()) do
        if e.id == id and e.st == "o" then
            e.st, e.sa, e.rs = "x", now(), "manual"
            Adv.xgCheck()
            Adv.xgNotify()
            return true
        end
    end
    return false, "unknown"
end

---------------------------------------------------------------------------
-- What goes out (contract §6.2): my open 不限定 tickets, newest first.
---------------------------------------------------------------------------

-- { { e, view } }: my tickets that go outside now (招募中 / 已定案).
function Adv.xgMine(t)
    local out = {}
    t = t or now()
    if ns.guildState() == "none" then
        for _, it in ipairs(Adv.xgOwnViews(t)) do
            if it.e.st == "o" and not it.view.closed then out[#out + 1] = it end
        end
    else
        for _, e in ipairs(listOf(me(), "T")) do
            if e.xg == "1" and (e.st == "o" or e.st == "g") then
                local v = Adv.get(e.id)
                if v and not v.closed and (v.state == "open" or v.state == "final") then out[#out + 1] = { e = e, view = v } end
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.e.cr or 0) ~= (b.e.cr or 0) then return (a.e.cr or 0) > (b.e.cr or 0) end
        return a.e.id < b.e.id
    end)
    return out
end
function Adv.xgMineById(id)
    for _, it in ipairs(Adv.xgMine()) do if it.e.id == id then return it end end
    return nil
end
-- My ticket entry (guild record or own list), open or not.
local function myEntry(id)
    if ns.guildState() == "none" then
        if not Adv.xgOn() then return nil end
        for _, e in ipairs(Adv.xgOwnList()) do if e.id == id then return e, nil end end
        return nil
    end
    local mine = listOf(me(), "T")
    local e = findIn(mine, id)
    return e, mine
end

-- The outside people I took on ticket id: { { author, role, dt } } (oldest first).
function Adv.xgTaken(id)
    local out = {}
    local X = XG()
    local x = X and X.store(false)
    local got = x and x.got and x.got.S
    for author, byA in pairs(got or {}) do
        local it = byA.items and byA.items[id]
        local r = it and it.r
        if r and r.st == "a" and r.d == "k" then out[#out + 1] = { author = author, role = r.role, dt = r.dt or 0 } end
    end
    table.sort(out, function(a, b) if a.dt ~= b.dt then return a.dt < b.dt end return a.author < b.author end)
    return out
end

-- Open seats per role, the outside people already taken counted out.
function Adv.xgNeed(v, taken)
    local seats = {}
    for k, n in pairs(v.seats or Adv.capacity({ ds = v.dungeon or "", rt = v.roles and v.roles.t,
        rh = v.roles and v.roles.h, rd = v.roles and v.roles.d, sz = v.size, lr = v.leaderRole })) do seats[k] = n end
    for _, p in ipairs(taken or {}) do
        local k = seats.any and "any" or p.role
        if seats[k] and seats[k] > 0 then seats[k] = seats[k] - 1 end
    end
    return seats
end
local function needText(need)
    if need.any then return "a" .. (need.any or 0) end
    return "t" .. (need.t or 0) .. "h" .. (need.h or 0) .. "d" .. (need.d or 0)
end
local function levelRange(e)
    local lo, hi
    for _, lv in pairs(Adv.decodeQuestLevels(e.ql) or {}) do
        if type(lv) == "number" then lo = math.min(lo or lv, lv); hi = math.max(hi or lv, lv) end
    end
    if not lo and type(e.lv) == "number" then lo, hi = e.lv, e.lv end
    return lo and (lo .. "-" .. hi) or ""
end

-- One ticket as a snapshot item, or nil (no slot within 7 days, or its note
-- may not go outside). Fields ";" apart, each XG.esc'd, new ones only last:
-- id ; created ; dungeon ; quests ; zone ; slots ; open seats ; levels ; tags ;
-- note ; outside people ; o|f ; a|c ; leader role
function Adv.xgItem(e, v, taken, t)
    local X = XG()
    t = t or now()
    local note = Adv.cleanNote(e.nt)
    if note ~= "" and not X.noteCheck(note) then return nil end
    local slots = {}
    for _, sl in ipairs(entrySlots(e)) do
        if sl.now or (sl.s and sl.s <= t + Adv.XG_SLOT_DAYS * 86400) then slots[#slots + 1] = sl end
    end
    if #slots == 0 then return nil end
    local f = { e.id, b36(e.cr or t), e.ds or "", e.qs or "", e.zn or "", Adv.encodeTimes(slots),
        needText(Adv.xgNeed(v, taken)), levelRange(e), b36(e.tg or 0), note, b36(#(taken or {})),
        v.state == "final" and "f" or "o", e.md == "c" and "c" or "a", e.lr or "" }
    for i, x in ipairs(f) do f[i] = X.esc(x) end
    return table.concat(f, ";")
end

function Adv.xgSnapshot()
    local out = {}
    local t = now()
    for _, it in ipairs(Adv.xgMine(t)) do
        local item = Adv.xgItem(it.e, it.view, Adv.xgTaken(it.e.id), t)
        if item then out[#out + 1] = item end
    end
    return out
end

---------------------------------------------------------------------------
-- What comes in (contract §4, §6.2): every field checked; anything out of
-- range drops the whole item (nothing is clamped, D-029).
---------------------------------------------------------------------------

function Adv.xgParse(item, msg)
    local X = XG()
    local f = X.split(str(item), ";")
    if #f < 12 then return nil end
    for i = 1, #f do f[i] = X.unesc(f[i]) end
    local id = f[1]
    if not validId(id) then return nil end
    local lead = id:sub(1, 1)
    if lead == "x" then
        if id:match("^x([0-9a-z]+)%.") ~= S().hash(msg.author) then return nil end
    elseif lead ~= "a" then return nil end
    local t = now()
    local cr = unb36(f[2])
    if not cr or cr > t + Adv.XG_FUTURE then return nil end
    local ds = f[3]
    if #ds > 32 or (ds ~= "" and not ds:match("^[%w_]+$")) then return nil end
    local qs = {}
    for q in f[4]:gmatch("[^%.]+") do
        if not q:match("^%d+$") or #qs >= Adv.MAX_QUESTS then return nil end
        qs[#qs + 1] = tonumber(q)
    end
    local zn = f[5] ~= "" and Adv.shownText(f[5]) or nil
    if zn == "" then zn = nil end
    if ds == "" and #qs == 0 and not zn then return nil end
    local slots = Adv.decodeTimes(f[6])
    if #slots == 0 or #slots > Adv.MAX_SLOTS then return nil end
    local keep = 0
    for _, sl in ipairs(slots) do
        if sl.d and sl.d > 86400 then return nil end
        if not sl.now and sl.s > t + Adv.XG_SLOT_DAYS * 86400 then return nil end
        if sl.s and sl.s < cr - 86400 then return nil end
        keep = math.max(keep, Adv.slotEnd(sl) or ((sl.s or cr) + Adv.XG_NO_TIME_KEEP))
    end
    if keep <= t then return nil end
    local need = {}
    local a = f[7]:match("^a(%d+)$")
    if a then need.any = tonumber(a)
    else
        local nt, nh, nd = f[7]:match("^t(%d+)h(%d+)d(%d+)$")
        if not nt then return nil end
        need.t, need.h, need.d = tonumber(nt), tonumber(nh), tonumber(nd)
    end
    for _, n in pairs(need) do if n > 40 then return nil end end
    local lo, hi = f[8]:match("^(%d*)%-(%d*)$")
    if f[8] ~= "" and not lo then return nil end
    lo, hi = tonumber(lo), tonumber(hi)
    if (lo and lo > 100) or (hi and hi > 100) then return nil end
    local tg = unb36(f[9])
    if not tg or tg > 255 then return nil end
    local note = f[10]
    if note ~= "" then
        note = X.note(note) -- contract §10.3: a blocked note hides the whole ticket
        if not note then return nil end
        note = Adv.shownText(note)
    end
    local ext = unb36(f[11])
    if not ext or ext > Adv.XG_MAX_EXT then return nil end
    local lr = f[14]
    if lr ~= "t" and lr ~= "h" and lr ~= "d" then lr = nil end
    return id, {
        id = id, created = cr, dungeon = ds ~= "" and ds or nil, quests = qs, zone = zn, slots = slots,
        need = need, levelLo = lo, levelHi = hi, tags = tg, note = note, ext = ext,
        state = f[12] == "f" and "final" or "open", mode = f[13] == "c" and "c" or "a", leaderRole = lr,
    }, keep
end

-- An outside ticket as a view the page's pure helpers read (destText, rowTimeText ...).
function Adv.xgView(it)
    local r = it.rec or {}
    local need = r.need or {}
    local v = { id = r.id, leader = it.author, outside = true, dungeon = r.dungeon, quests = r.quests or {},
        zone = r.zone, slots = r.slots or {}, tags = r.tags or 0, note = r.note, mode = r.mode,
        state = r.state, leaderRole = r.leaderRole, need = need, ext = r.ext or 0,
        levelLo = r.levelLo, levelHi = r.levelHi, questNames = {}, groupQuests = {}, created = r.created,
        capacity = need.any and { any = need.any } or { t = need.t, h = need.h, d = need.d },
        members = {}, waitlist = {}, pending = {}, invited = {} }
    v.slotById = {}
    for _, sl in ipairs(v.slots) do v.slotById[sl.id] = sl end
    if #v.slots == 1 then v.slot = v.slots[1] end
    local left = 0
    for _, n in pairs(need) do left = left + n end
    v.left, v.full = left, left == 0
    return v
end

---------------------------------------------------------------------------
-- Signups (S) and the leader's answers (D).
---------------------------------------------------------------------------

local function ownSignups() return XG().own("S") end
local function signupKey(leader, id) return tostring(leader) .. "|" .. tostring(id) end

-- My signup on someone's outside ticket, or nil.
function Adv.xgMySignup(leader, id)
    if not Adv.xgOn() then return nil end
    return ownSignups()[signupKey(leader, id)]
end

function Adv.xgFind(leader, id)
    for _, it in ipairs(XG().items("T")) do
        if it.author == leader and it.id == id then return it end
    end
    return nil
end

local function sendSignup(r)
    local X = XG()
    r.sent = now()
    return X.send("S", { X.esc(r.id), r.role, r.sx or "", b36(r.v), r.st }, { to = r.leader })
end

-- 報名 an outside ticket (role t / h / d; slots = slot ids or nil = every one).
function Adv.xgApply(leader, id, role, slots)
    local X = XG()
    if not Adv.xgActive() then return false, "off" end
    if X.isBlack(leader) then return false, "black" end
    if not Adv.xgFind(leader, id) then return false, "unknown" end
    if role ~= "t" and role ~= "h" and role ~= "d" then role = "d" end
    local own = ownSignups()
    local key = signupKey(leader, id)
    local r = own[key] or {}
    local t = now()
    local again = r.st == "a"
    r.leader, r.id, r.role, r.sx, r.st = leader, id, role, Adv.encodeIds(slots or {}), "a"
    r.v = math.max(t, (r.v or 0) + 1)
    r.at = t
    if not again then r.d, r.dt = nil, nil end -- a new signup after a cancel starts over
    own[key] = r
    local ok, why = sendSignup(r)
    Adv.xgNotify()
    return ok ~= false, why
end

-- 取消報名 (退回: 報名 again).
function Adv.xgWithdraw(leader, id)
    if not Adv.xgActive() then return false, "off" end
    local r = ownSignups()[signupKey(leader, id)]
    if not r or r.st ~= "a" then return false, "unknown" end
    local t = now()
    r.st, r.v, r.at, r.d, r.dt = "x", math.max(t, (r.v or 0) + 1), t, nil, nil
    local ok, why = sendSignup(r)
    Adv.xgNotify()
    return ok ~= false, why
end

-- The leader's T arrived (contract §6.3's idea for signups): a signup or a
-- cancel the leader has not answered goes again, at most every 5 minutes.
function Adv.xgOnData(leader)
    if not Adv.xgActive() then return end
    local t = now()
    for _, r in pairs(ownSignups()) do
        if r.leader == leader and t - (r.sent or 0) >= Adv.XG_RESEND
            and ((r.st == "a" and not r.d) or (r.st == "x" and r.d ~= "x")) then
            sendSignup(r)
        end
    end
    Adv.xgNotify()
end

-- My signups older than 7 days go.
function Adv.xgPruneSignups(t)
    if not Adv.xgOn() then return end
    t = t or now()
    local own = ownSignups()
    for k, r in pairs(own) do
        if type(r) ~= "table" or t - (r.at or 0) >= Adv.XG_SIGNUP_KEEP then own[k] = nil end
    end
end

-- Leader: the outside signups of ticket id (open ones), oldest first.
function Adv.xgSignupsFor(id)
    local out = {}
    if not Adv.xgOn() then return out end
    for _, it in ipairs(XG().items("S")) do
        if it.id == id and it.rec and it.rec.st == "a" then out[#out + 1] = it end
    end
    table.sort(out, function(a, b)
        local x, y = a.rec.first or 0, b.rec.first or 0
        if x ~= y then return x < y end
        return a.author < b.author
    end)
    return out
end

-- Put author's short name into (on) or out of my ticket's xn.
function Adv.xgSetExternal(id, author, on, name)
    local e, mine = myEntry(id)
    if not e then return false, "unknown" end
    name = name or XG().short(author)
    local names = Adv.decodeExternal(e.xn) or {}
    for i = #names, 1, -1 do if names[i] == Adv.cleanNote(name) then table.remove(names, i) end end
    if on then
        if #names >= Adv.XG_MAX_EXT then return false, "full" end
        names[#names + 1] = name
    end
    e.xn = Adv.encodeExternal(names)
    if mine then return save("T", mine) end
    return true
end
-- 移除 a name from xn by hand: an open signup behind it gets 不收 (they are
-- told); without one (gone: the switch was off meanwhile) the name just goes.
function Adv.xgRemoveExternalName(id, name)
    if Adv.xgActive() then
        for _, it in ipairs(Adv.xgSignupsFor(id)) do
            if it.rec.d == "k" and Adv.cleanNote(XG().short(it.author)) == Adv.cleanNote(name) then
                return Adv.xgDecide(id, it.author, "r")
            end
        end
    end
    local ok, why = Adv.xgSetExternal(id, nil, false, name)
    if ok then Adv.xgCheck(); Adv.xgNotify() end
    return ok, why
end

-- A signup arrives (the leader's side). Same-guild people use the guild's own
-- way; the black list is never heard; one record per person and ticket.
function Adv.xgOnSignup(msg)
    local X = XG()
    if not msg.to or msg.class == "g" or X.isBlack(msg.author) then return false end
    local f = msg.fields or {}
    local id = X.unesc(f[1] or "")
    if not Adv.xgMineById(id) then return false end
    local role = f[2]
    if role ~= "t" and role ~= "h" and role ~= "d" then return false end
    local sx = f[3] or ""
    if not sx:match("^[1-5]*$") then return false end
    local ver = unb36(f[4] or "")
    if not ver or ver > now() + Adv.XG_FUTURE then return false end
    local st = f[5]
    if st ~= "a" and st ~= "x" then return false end
    local x = X.store(true)
    x.got.S = x.got.S or {}
    local byA = x.got.S[msg.author] or { v = 0, at = 0, items = {} }
    local it = byA.items[id]
    local rec = it and it.r
    if rec and (rec.v or 0) >= ver then return false end
    if st == "a" and not (rec and rec.st == "a") and #Adv.xgSignupsFor(id) >= Adv.XG_MAX_SIGNUPS then return false end
    local t = now()
    local new = { role = role, sx = sx, st = st, v = ver, at = t, first = (rec and rec.st == "a" and rec.first) or t }
    if st == "a" and rec and rec.st == "a" then new.d, new.dt = rec.d, rec.dt end
    byA.items[id] = { r = new, k = t + Adv.XG_SIGNUP_KEEP }
    byA.at = t
    x.got.S[msg.author] = byA
    if st == "x" then
        if rec and rec.d == "k" then Adv.xgSetExternal(id, msg.author, false) end
        X.send("D", { X.esc(id), "x" }, { to = msg.author })
    elseif new.d then
        X.send("D", { X.esc(id), new.d }, { to = msg.author }) -- they may have missed it
    end
    Adv.xgCheck()
    Adv.xgNotify()
    return true
end

-- The leader answers: "k" 收, "w" 候補, "r" 不收 (changeable: 退回 = another answer).
function Adv.xgDecide(id, author, d)
    local X = XG()
    if not Adv.xgActive() then return false, "off" end
    if d ~= "k" and d ~= "w" and d ~= "r" then return false, "bad" end
    local mine = Adv.xgMineById(id)
    if not mine then return false, "unknown" end
    local x = X.store(true)
    local byA = x.got.S and x.got.S[author]
    local it = byA and byA.items and byA.items[id]
    local rec = it and it.r
    if not rec or rec.st ~= "a" then return false, "unknown" end
    local was = rec.d
    if d == "k" and was ~= "k" then
        local taken = Adv.xgTaken(id)
        if #taken >= Adv.XG_MAX_EXT then return false, "full" end
        local need = Adv.xgNeed(mine.view, taken)
        if (need.any or need[rec.role] or 0) <= 0 then return false, "full" end
    end
    if (d == "k") ~= (was == "k") then
        local ok, why = Adv.xgSetExternal(id, author, d == "k")
        if not ok then return false, why end
    end
    rec.d, rec.dt = d, now()
    X.send("D", { X.esc(id), d }, { to = author })
    Adv.xgCheck()
    Adv.xgNotify()
    return true
end

-- An answer arrives (my signup's side): only for a signup of mine.
function Adv.xgOnDecision(msg)
    if not msg.to then return false end
    local X = XG()
    local f = msg.fields or {}
    local id = X.unesc(f[1] or "")
    local d = f[2]
    if d ~= "k" and d ~= "w" and d ~= "r" and d ~= "x" then return false end
    local r = ownSignups()[signupKey(msg.author, id)]
    if not r then return false end
    if (d == "x") ~= (r.st == "x") then return false end
    r.d, r.dt = d, now()
    Adv.xgNotify()
    return true
end

---------------------------------------------------------------------------
-- Wiring: the kinds (CrossGuild.lua loads after this file), the change hook.
---------------------------------------------------------------------------

function Adv.xgNotify()
    if Adv.onChanged then pcall(Adv.onChanged) end
end

-- My snapshot changed: a new one within a second (only then: a guild
-- record change that does not touch it sends nothing).
local xgLast
function Adv.xgCheck()
    if not Adv.xgActive() then xgLast = nil; return false end
    local ok, list = pcall(Adv.xgSnapshot)
    local text = ok and table.concat(list, "^") or ""
    if text == xgLast then return false end
    xgLast = text
    XG().changed("T")
    return true
end
function Adv.xgForget() xgLast = nil end

local hooked = false
function Adv.xgSetup()
    local X = XG()
    if not X then return false end
    X.register("T", { snapshot = Adv.xgSnapshot, parse = Adv.xgParse, cap = X.CAPS.T,
        onData = function(author) Adv.xgOnData(author) end })
    X.register("S", { onMessage = Adv.xgOnSignup })
    X.register("D", { onMessage = Adv.xgOnDecision })
    if not hooked then
        hooked = true
        Adv.onChange(Adv.xgCheck)
        X.on("cfg", function(key)
            if key == "on" then Adv.xgForget() end
            if key == "on" or key == "filter" then Adv.xgNotify() end
        end)
        X.on("state", function(state) if state == "ok" then Adv.xgForget(); pcall(Adv.xgCheck) end end)
    end
    return true
end
ns.after(0, function() pcall(Adv.xgSetup) end)
