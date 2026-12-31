-- Attune (GF-052-B, owner 2026-12-26 「誰有打黑龍的鑰匙、統計人數」「公會統計
-- 護符需要可以自動加手動」): who has the 龍火護符 (Drakefire Amulet, item
-- 16309), the key of 奧妮克希亞的巢穴. Made as a table of raid gates
-- (At.GATES) so another raid's key can be one more line; only this one now.
--
-- Two sources, each in its own GFTKS record group (Share.lua, local = true:
-- GF Sync leaves both out, nothing reaches the website):
--   AT   automatic, by the character itself: "1;<gate>=<state>,..."
--        state h = 有護符 (bags or bank), q = 最後的任務做完但身上沒有,
--        n = 沒有. A gate the game would not tell is left out (讀不到 is
--        not 沒有). tomb = true: turning 分享 off withdraws it.
--   ATM  marks by hand: "1;<target>.<gate><y|n|c>.<t>,..." (t = server
--        seconds since Share.EPOCH, base 36; y 有, n 沒有, c 清除). Anyone
--        may write one, but an entry counts only when its target is its own
--        author (marking oneself), or its author may decide now: the guild
--        master by the roster (Bank.rosterLeader), or an enabled 審核幹部
--        (Bank.isOfficer) with the entry not older than their list entry,
--        or (GF-053-C) a member on the roster now at the guild rank the
--        guild master picked or above (AttuneRank, ATS; default: nobody).
--        As BankRequests' decisions: a revoked reviewer's marks stop
--        counting, and come back only if they are appointed again and mark
--        again. A record from anybody else is stored and relayed by Share (it
--        must be), never used.
-- Merging, the same on every computer: the target's own AT wins; else the
-- newest valid mark (ties: the smaller author id); a newest 清除 = 還不知道.
-- Members are matched by GUID (author id): renames and alts are separate.
-- Members who left are not listed; marks are kept and count again if they
-- come back. Saved: GreenFangToolkitDB.attune = { v = 1,
--   chars = { [guid] = { auto = { [gate] = h|q|n }, readAt, noShare } },
--   marks = { [guild key] = { [my author id] = { [target] = { [gate] = { s, t } } } } } }.
-- The own read: after the share login, the bags settling (3 s, merged), the
-- bank opened; never in combat (it waits for the end); nothing goes out
-- when nothing changed.

local _, ns = ...
local str = ns.str

local At = {}
ns.Attune = At
local function S() return ns.Share end
local function B() return ns.Bank end

At.AUTO_GROUP, At.MARK_GROUP = "AT", "ATM"
At.MAX_AUTO = 64
At.MAX_GATES = 8
At.MAX_MARKS = 300
At.MAX_MARK_VALUE = 8000
At.READ_DELAY = 3
At.UNDO_MAX = 50
At.version = 0

-- The raid gates. code: one letter on the wire (never change it). quests:
-- the last quest of the chain by faction (the classic numbers; not checked
-- on Forever, GF-052-A notes §4). The item's name is read from the game.
At.GATES = {
    { id = "onyxia", code = "o", item = 16309, name = ns.N_("龍火護符"), raid = ns.N_("奧妮克希亞的巢穴"),
      quests = { Horde = 6602, Alliance = 6502 } },
}
At.byCode = {}
for _, g in ipairs(At.GATES) do At.byCode[g.code] = g end

At.STATE = { h = "have", q = "quest", n = "none" }
At.STATE_TEXT = { have = ns.N_("有"), quest = ns.N_("任務做完但身上沒有"), none = ns.N_("沒有"), unknown = ns.N_("還不知道") } -- GF-070-A: shown with L()
At.ORDER = { "have", "quest", "none", "unknown" }
-- GF-061-A (owner D-038 「只需要統計有或沒有」): what the roster shows. The
-- states above stay as they are (the wire, the merge, markFloor); on the
-- screen 任務做完但身上沒有 counts as 沒有, and nothing known is 還沒標.
At.SHOWN = { have = "have", quest = "none", none = "none", unknown = "unknown" }
At.SHOWN_TEXT = { have = ns.N_("有"), none = ns.N_("沒有"), unknown = ns.N_("還沒標") }
At.SHOWN_ORDER = { "have", "none", "unknown" }
function At.shownOf(state) return At.SHOWN[state] or "unknown" end

local stats = { reads = 0, unread = 0, waited = 0, published = 0, marks = 0, ignored = 0, rejected = 0, builds = 0 }
At.stats = stats

---------------------------------------------------------------------------
-- Codecs (pure)
---------------------------------------------------------------------------

local function goodA(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end

-- { [code] = "h"|"q"|"n" } -> "1;o=h"; nil when there is nothing.
function At.encodeAuto(d)
    if type(d) ~= "table" then return nil end
    local list = {}
    for code, s in pairs(d) do
        if type(code) == "string" and code:match("^%l$") and (s == "h" or s == "q" or s == "n") then
            list[#list + 1] = code .. "=" .. s
        end
    end
    if #list == 0 then return nil end
    table.sort(list)
    return "1;" .. table.concat(list, ",")
end

-- nil for anything malformed. A gate letter this client does not know is
-- kept (a newer client's raid), and so is a state letter it does not know
-- (dropped at display: nothing shown for it).
function At.decodeAuto(v)
    if type(v) ~= "string" or #v > At.MAX_AUTO then return nil end
    local body = v:match("^1;(.+)$")
    if not body then return nil end
    local out, n = {}, 0
    for item in (body .. ","):gmatch("([^,]*),") do
        local code, s = item:match("^(%l)=(%l)$")
        if not code or out[code] then return nil end
        n = n + 1
        if n > At.MAX_GATES then return nil end
        out[code] = s
    end
    return out
end

function At.encodeMarks(list)
    if type(list) ~= "table" then return nil end
    local parts = {}
    for _, e in ipairs(list) do
        if not goodA(e.a) or not (type(e.g) == "string" and e.g:match("^%l$")) or not (e.s == "y" or e.s == "n" or e.s == "c")
            or type(e.t) ~= "number" or e.t < S().EPOCH then return nil end
        parts[#parts + 1] = e.a .. "." .. e.g .. e.s .. "." .. S().b36(math.floor(e.t - S().EPOCH))
    end
    if #parts > At.MAX_MARKS then return nil end
    local v = "1;" .. table.concat(parts, ",")
    if #v > At.MAX_MARK_VALUE then return nil end
    return v
end

-- { { a, g, s, t } ... } or nil (malformed, too many, from the future, a
-- target twice for one gate).
function At.decodeMarks(v)
    if type(v) ~= "string" or #v > At.MAX_MARK_VALUE then return nil end
    local body = v:match("^1;(.*)$")
    if not body then return nil end
    local out, seen = {}, {}
    if body == "" then return out end
    local limit = S().serverNow() + S().FUTURE
    for item in (body .. ","):gmatch("([^,]*),") do
        local a, g, s, tr = item:match("^([%w%-]+)%.(%l)([ync])%.([0-9a-z]+)$")
        local d = tr and S().unb36(tr)
        if not a or not d or #a > 40 then return nil end
        local t = S().EPOCH + d
        if t > limit then return nil end
        local k = a .. "|" .. g
        if seen[k] then return nil end
        seen[k] = true
        out[#out + 1] = { a = a, g = g, s = s, t = t }
        if #out > At.MAX_MARKS then return nil end
    end
    return out
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

local function db()
    if not ns.db then return nil end
    local d = ns.db.attune
    if type(d) ~= "table" then d = { v = 1 }; ns.db.attune = d end
    if type(d.chars) ~= "table" then d.chars = {} end
    if type(d.marks) ~= "table" then d.marks = {} end
    return d
end
local function me() return S() and S().selfAuthor() or nil end
local function char()
    local d, guid = db(), str(ns.selfGUID and ns.selfGUID())
    if not d or guid == "" then return nil end
    local c = d.chars[guid]
    if type(c) ~= "table" then c = {}; d.chars[guid] = c end
    if type(c.auto) ~= "table" then c.auto = {} end
    return c
end
At.char = char

-- My marks in this guild: { [target] = { [gate] = { s, t } } }, or nil.
local function myMarks(create)
    local d, a = db(), me()
    local key = ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey()
    if not (d and a and key) then return nil end
    local g = d.marks[key]
    if type(g) ~= "table" then
        if not create then return nil end
        g = {}; d.marks[key] = g
    end
    local m = g[a]
    if type(m) ~= "table" then
        if not create then return nil end
        m = {}; g[a] = m
    end
    return m
end
At.myMarks = myMarks

function At.sharing()
    local c = char()
    return not (c and c.noShare)
end

---------------------------------------------------------------------------
-- Reading my own character
---------------------------------------------------------------------------

-- The count of an item in the bags and the bank, or nil (not told).
function At.itemCount(id)
    local C = C_Item
    if type(C) ~= "table" or type(C.GetItemCount) ~= "function" then return nil end
    local ok, n = pcall(C.GetItemCount, id, true)
    if not ok or type(n) ~= "number" or (ns.isSecret and ns.isSecret(n)) or n < 0 then return nil end
    return math.floor(n)
end
-- true / false, or nil (not told).
function At.questDone(id)
    local q = C_QuestLog
    if not id or type(q) ~= "table" or type(q.IsQuestFlaggedCompleted) ~= "function" then return nil end
    local ok, v = pcall(q.IsQuestFlaggedCompleted, id)
    if not ok or type(v) ~= "boolean" then return nil end
    return v
end
-- "h" / "q" / "n", or nil when the game would not tell.
function At.readGate(gate, faction)
    local n = At.itemCount(gate.item)
    local done = At.questDone(gate.quests and gate.quests[str(faction)])
    if n and n > 0 then return "h" end
    if done == true then return "q" end
    if n == 0 then return "n" end
    return nil
end

local function autoValue()
    local c = char()
    return c and At.encodeAuto(c.auto) or nil
end
-- What AT carries for me now (nil: nothing, or 分享 off).
function At.ownAutoValue()
    if not At.sharing() then return nil end
    return autoValue()
end

At.pending = false
function At.readSelf()
    local c = char()
    if not c then return nil end
    if ns.inCombat() then At.pending = true; stats.waited = stats.waited + 1; return nil end
    At.pending = false
    stats.reads = stats.reads + 1
    local faction = str((ns.call(UnitFactionGroup, "player")))
    local changed = false
    for _, gate in ipairs(At.GATES) do
        local s = At.readGate(gate, faction)
        if s == nil then
            stats.unread = stats.unread + 1 -- the last answer stays (or none)
        elseif c.auto[gate.code] ~= s then
            c.auto[gate.code] = s
            changed = true
        end
    end
    c.readAt = S().serverNow()
    if changed then
        At.changed()
        -- Only AT, and only when it changed (Share merges sends for 30 s).
        local v = At.ownAutoValue()
        if v and S().ownRecord(At.AUTO_GROUP, v) == "stored" then stats.published = stats.published + 1 end
    end
    return changed
end
function At.readSoon(delay)
    ns.coalesce("attune-read", delay or At.READ_DELAY, At.readSelf)
end

function At.setShare(on)
    local c = char()
    if not c then return "unknown" end
    local was = not c.noShare
    on = on and true or false
    if was == on then return "same" end
    c.noShare = (not on) or nil
    At.changed()
    if S().ownChanged then S().ownChanged(nil, true) end -- the value, or its withdrawal, within seconds
    return "ok"
end

---------------------------------------------------------------------------
-- Marks by hand
---------------------------------------------------------------------------

local function inRoster(a)
    return a ~= nil and S().memberFor(a) ~= nil
end
function At.isManager()
    local a = me()
    if not a then return false end
    if B().canManage() then return true end
    if (B().isOfficer(a)) == true then return true end
    return ns.AttuneRank ~= nil and ns.AttuneRank.allows(a) -- GF-053-C
end
-- May I mark target a now?
function At.canMark(a)
    if not goodA(a) then return false end
    if a == me() then return true end
    return At.isManager()
end

local function rosterReady() return ns.Roster and ns.Roster.current() ~= nil end

-- My marks as the wire wants them: members not in the roster left out
-- (kept here, sent again if they come back); nil if I never marked.
function At.ownMarkValue()
    local m = myMarks(false)
    if not m then return nil end
    local ready = rosterReady()
    local list = {}
    for a, gates in pairs(m) do
        if type(gates) == "table" and (not ready or inRoster(a)) then
            for g, e in pairs(gates) do
                if type(e) == "table" and type(e.t) == "number" then list[#list + 1] = { a = a, g = g, s = e.s, t = e.t } end
            end
        end
    end
    table.sort(list, function(x, y) if x.t ~= y.t then return x.t > y.t end return x.a .. x.g < y.a .. y.g end)
    while #list > At.MAX_MARKS do table.remove(list) end -- the oldest go first
    local v = At.encodeMarks(list)
    while not v and #list > 0 do table.remove(list); v = At.encodeMarks(list) end
    return v
end

local function publishMarks()
    local v = At.ownMarkValue()
    if not v then return "none" end
    local r = S().ownRecord(At.MARK_GROUP, v)
    if r == "stored" then stats.published = stats.published + 1 end
    return r
end
At.publishMarks = publishMarks

local undo = {} -- this session: { { a, g, prev = { s, t } | nil, name } ... }
function At.undoList() return undo end

-- Mark target a as y (有) / n (沒有), or c (清除 the marks). Returns "ok",
-- "same", "no-authority", "roster", "not-found", "bad".
function At.mark(a, s, gateCode)
    gateCode = gateCode or At.GATES[1].code
    if not (s == "y" or s == "n" or s == "c") or not At.byCode[gateCode] then return "bad" end
    if not At.canMark(a) then stats.rejected = stats.rejected + 1; return "no-authority" end
    if not rosterReady() then return "roster" end
    if not inRoster(a) then return "not-found" end
    local m = myMarks(true)
    if not m then return "roster" end
    local cur = m[a] and m[a][gateCode]
    local view = At.stateOf(a, gateCode)
    if cur and cur.s == s then return "same" end
    if s == "c" and not cur and view.src ~= "mark" then return "same" end -- nothing to clear
    undo[#undo + 1] = { a = a, g = gateCode, prev = cur and { s = cur.s, t = cur.t } or nil }
    while #undo > At.UNDO_MAX do table.remove(undo, 1) end
    m[a] = m[a] or {}
    local t = math.floor(S().serverNow())
    if cur and cur.t >= t then t = cur.t + 1 end
    m[a][gateCode] = { s = s, t = t }
    stats.marks = stats.marks + 1
    publishMarks()
    At.changed()
    return "ok"
end

-- Take back my last mark of this session: the one before it comes back
-- (or none of mine). Returns "ok" and the target, or "none".
function At.undo()
    local u = table.remove(undo)
    if not u then return "none" end
    local m = myMarks(true)
    if not m then return "none" end
    m[u.a] = m[u.a] or {}
    if u.prev then
        -- Sent again with a new time: newer than the mark it replaces.
        local t = math.max(math.floor(S().serverNow()), ((m[u.a][u.g] or {}).t or 0) + 1)
        m[u.a][u.g] = { s = u.prev.s, t = t }
    else
        m[u.a][u.g] = nil
        if not next(m[u.a]) then m[u.a] = nil end
    end
    publishMarks()
    At.changed()
    return "ok", u.a
end

---------------------------------------------------------------------------
-- Who has it: merged from AT and every valid ATM (cached per version)
---------------------------------------------------------------------------

local cache = { key = nil }
local function cacheKey()
    local off = B().officers()
    return string.format("%d|%d|%d|%s|%s|%s|%s", S().version or 0, ns.Roster and ns.Roster.version or 0, At.version,
        str(B().rosterLeader()), tostring(off.state) .. ":" .. tostring(off.list and off.list.epoch), str(me()),
        ns.AttuneRank and ns.AttuneRank.key() or "") -- GF-053-C: the rank setting in force
end

-- GF-060-A: may author a mark others now, and from when? nil = no; 0 = every
-- mark of theirs counts; else server seconds (an 審核幹部's appointment: only
-- marks not older count). Read-only, from the roster as it is now; the merge
-- below uses it as it always did (the 團本管理者 「跟龍火護符一樣」 reads it too).
function At.markFloor(a, leaderA)
    if a == nil then return nil end
    if leaderA == nil then leaderA = B().rosterLeader() end
    local floor
    if a == leaderA then floor = 0
    elseif inRoster(a) then
        local on, e = B().isOfficer(a)
        if on and e then floor = e.epoch end
        -- GF-053-C: at the picked rank or above now: all their marks count.
        if ns.AttuneRank and ns.AttuneRank.allows(a) then floor = 0 end
    end
    return floor
end
-- For caches that depend on markFloor (officers, the rank setting, the guild master).
function At.floorKey()
    local off = B().officers()
    return table.concat({ str(B().rosterLeader()), tostring(off.state) .. ":" .. tostring(off.list and off.list.epoch),
        ns.AttuneRank and ns.AttuneRank.key() or "" }, "|")
end

local function build()
    local key = cacheKey()
    if cache.key == key then return cache end
    stats.builds = stats.builds + 1
    local c = { key = key, best = {}, ignored = 0, markers = 0 }
    local s = S().store()
    local leaderA = B().rosterLeader()
    local self = me()
    for a, groups in pairs(s and s.rec or {}) do
        if groups[At.MARK_GROUP] then
            local list = S().decoded(a, At.MARK_GROUP)
            if list then
                c.markers = c.markers + 1
                local floor = At.markFloor(a, leaderA) -- nil: may not mark others
                for _, e in ipairs(list) do
                    local valid = e.a == a or (floor ~= nil and e.t >= floor)
                    if valid then
                        local k = e.a .. "|" .. e.g
                        local b = c.best[k]
                        if not b or e.t > b.t or (e.t == b.t and a < b.by) then
                            c.best[k] = { s = e.s, t = e.t, by = a }
                        end
                    else
                        c.ignored = c.ignored + 1
                    end
                end
            end
        end
    end
    stats.ignored = c.ignored
    c.self = self
    cache = c
    return c
end
function At.resetCache() cache = { key = nil } end

-- { state = have|quest|none|unknown, src = auto|mark|cleared|nil, t, by, self }
local function stateFrom(c, a, gateCode)
    gateCode = gateCode or At.GATES[1].code
    local auto
    if a ~= nil and a == c.self then
        local ch = char()
        local v = ch and ch.auto[gateCode]
        if v then auto = { s = v, t = ch.readAt } end
    elseif a ~= nil then
        local d = S().decoded(a, At.AUTO_GROUP)
        local v = d and d[gateCode]
        if v and At.STATE[v] then auto = { s = v, t = (S().get(a, At.AUTO_GROUP) or {}).t } end
    end
    if auto and At.STATE[auto.s] then return { state = At.STATE[auto.s], src = "auto", t = auto.t } end
    local b = a and c.best[a .. "|" .. gateCode]
    if b then
        if b.s == "c" then return { state = "unknown", src = "cleared", t = b.t, by = b.by, self = b.by == a } end
        return { state = b.s == "y" and "have" or "none", src = "mark", t = b.t, by = b.by, self = b.by == a }
    end
    return { state = "unknown" }
end
function At.stateOf(a, gateCode) return stateFrom(build(), a, gateCode) end

-- GF-053-A: the roster page asks for each member at every redraw (its
-- 龍火護符 filter, the icon on 有). The answers are kept by GUID with the
-- merged marks above (build's cache): a new share record, a roster scan, a
-- mark, the officer list, the guild master or my own read makes a new cache,
-- so a kept answer is never older than what stateOf would say.
local UNKNOWN = { state = "unknown" }
At.rosterLookups = 0 -- answers worked out for the roster (tests)
-- The memo is { by = { [guid] = answer }, c = the cache it belongs to }.
function At.rosterMemo()
    local c = build()
    if not c.byGuid then c.byGuid = { by = {}, c = c } end
    return c.byGuid
end
function At.rosterState(guid, memo)
    if type(guid) ~= "string" or guid == "" then return UNKNOWN end
    memo = memo or At.rosterMemo()
    local st = memo.by[guid]
    if st == nil then
        At.rosterLookups = At.rosterLookups + 1
        st = stateFrom(memo.c, S().authorOf(guid))
        memo.by[guid] = st
    end
    return st
end

-- GF-053-A: the item's own icon, from the game only (C_Item.GetItemIconByID);
-- nil when the client gives none: nothing is drawn then (no file of our own,
-- no guessed number). Kept once known; asked again at most every ICON_RETRY s.
At.ICON_RETRY = 10
local icons = {}
At.iconAsks = 0 -- tests
function At.itemIcon(gate)
    gate = gate or At.GATES[1]
    local k = icons[gate.item]
    if k and k.file then return k.file end
    local now = tonumber(ns.now()) or 0
    if k and now - k.at < At.ICON_RETRY then return nil end
    At.iconAsks = At.iconAsks + 1
    local f
    if type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then f = ns.call(C_Item.GetItemIconByID, gate.item) end
    if not ((type(f) == "number" and f > 0) or (type(f) == "string" and f ~= "")) then f = nil end
    icons[gate.item] = { file = f, at = now }
    return f
end
function At.resetIcons() icons = {} end -- tests

-- The list (the diag line, tests; GF-061-A: the window is gone). opts: allLevels, state (filter), query, online.
-- Returns rows { m, a, st }, counts { have, quest, none, unknown, total }
-- over the level scope (before the other filters), ready (roster known).
function At.view(opts)
    opts = opts or {}
    local gate = opts.gate or At.GATES[1].code
    local snap = ns.Roster.current()
    local out = { rows = {}, counts = { have = 0, quest = 0, none = 0, unknown = 0, total = 0 }, ready = snap ~= nil }
    if not snap then return out end
    local max = ns.MAX_LEVEL or 60
    local q = ns.keyName(opts.query or "")
    for _, m in ipairs(snap.members) do
        local lvl = tonumber(m.level) or 0
        if opts.allLevels or lvl >= max then
            local a = S().authorOf(m.guid)
            local st = At.stateOf(a, gate)
            out.counts[st.state] = out.counts[st.state] + 1
            out.counts.total = out.counts.total + 1
            if (not opts.state or opts.state == st.state)
                and (q == "" or ns.keyName(m.name):find(q, 1, true))
                and (not opts.online or m.online == true) then
                out.rows[#out.rows + 1] = { m = m, a = a, st = st }
            end
        end
    end
    table.sort(out.rows, function(x, y) return str(x.m.name) < str(y.m.name) end)
    return out
end

function At.nameOf(a)
    local m = a and S().memberFor(a)
    if not m then return "?" end
    if ns.UI and ns.UI.displayName then return ns.UI.displayName(m.name) end
    return ns.shortName(m.name)
end
function At.itemName(gate)
    gate = gate or At.GATES[1]
    local name = ns.itemInfo and ns.itemInfo(gate.item)
    name = str(name)
    return name ~= "" and name or gate.name
end

---------------------------------------------------------------------------
-- The share groups, and when they change
---------------------------------------------------------------------------

local listeners = {}
function At.onChange(fn) listeners[#listeners + 1] = fn end
function At.changed()
    At.version = At.version + 1
    ns.coalesce("attune-changed", 0.2, function() for _, fn in ipairs(listeners) do pcall(fn) end end)
end

ns.Share.registerGroup({
    name = "ATTUNE",
    ["local"] = true,
    tomb = true,  -- 分享 off: withdrawn
    guard = true, -- only I write mine (GF-001-D18)
    match = function(g) return g == At.AUTO_GROUP end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = function(_, v)
        local d = At.decodeAuto(v)
        if not d then stats.rejected = stats.rejected + 1 end
        return d
    end,
    ownGroups = { At.AUTO_GROUP },
    own = function() return At.ownAutoValue() end,
    ownValue = function() return At.ownAutoValue() end,
})
ns.Share.registerGroup({
    name = "ATTUNE_MARKS",
    ["local"] = true,
    guard = true,
    match = function(g) return g == At.MARK_GROUP end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = function(_, v)
        local d = At.decodeMarks(v)
        if not d then stats.rejected = stats.rejected + 1 end
        return d
    end,
    ownValue = function() return At.ownMarkValue() end,
})

local WATCHED = { At.AUTO_GROUP, At.MARK_GROUP, "KO" }
local sigs = {}
ns.Share.onUpdate(function(a)
    if a == nil then return end
    local recs = S().records(a)
    local sig = ""
    for _, g in ipairs(WATCHED) do
        local rec = recs and recs[g]
        if rec then sig = sig .. g .. ":" .. tostring(rec.h) .. "|" end
    end
    if (sigs[a] or "") == sig then return end
    sigs[a] = sig
    At.changed()
end)

ns.Supply.watch(function(kind)
    if kind == "start" then
        At.readSoon(0)
        -- My marks may name members who were not in the roster at the last send.
        if myMarks(false) then ns.after(5, publishMarks) end
    elseif kind == "bags" or kind == "bank" then
        At.readSoon(At.READ_DELAY)
    elseif kind == "combat" then
        if At.pending then At.readSoon(0) end
    end
end)

-- 同步與診斷: one line, no names.
function At.diagText()
    if ns.guildState() ~= "guild" then return "不在公會" end
    local v = At.view({})
    local n = v.counts
    local auto, marked = 0, 0
    local snap = ns.Roster.current()
    for _, m in ipairs(snap and snap.members or {}) do
        local st = At.stateOf(S().authorOf(m.guid))
        if st.src == "auto" then auto = auto + 1 elseif st.src == "mark" then marked = marked + 1 end
    end
    local c = char()
    local mine = c and c.auto[At.GATES[1].code]
    local mm, count = myMarks(false), 0
    for _, gates in pairs(mm or {}) do for _ in pairs(gates) do count = count + 1 end end
    local cc = build()
    return string.format("%s（%d 級）：有 %d、沒有 %d（其中任務做完但身上沒有 %d）、還沒標 %d｜全公會本人回報 %d、標記 %d｜自己：%s（%s）｜我的標記 %d 筆、可以標別人：%s｜讀取 %d 次、讀不到 %d、戰鬥中等候 %d、送出 %d｜標記者 %d、不採用的標記 %d、格式不合 %d",
        At.GATES[1].name, ns.MAX_LEVEL or 60, n.have, n.none + n.quest, n.quest, n.unknown, auto, marked,
        mine and At.STATE_TEXT[At.STATE[mine]] or "讀不到", At.sharing() and "分享中" or "不分享", count,
        At.isManager() and "是" or "否", stats.reads, stats.unread, stats.waited, stats.published,
        cc.markers, cc.ignored, stats.rejected)
end
