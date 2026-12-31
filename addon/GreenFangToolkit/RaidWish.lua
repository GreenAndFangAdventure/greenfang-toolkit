-- RaidWish (GF-060-A; design GF-054-A 第三版 §3.2, §4, §5, §6 「1A」, §7, §8;
-- owner D-036 and its notes): 團本意願. Which raids a member wants to go to and
-- the hours of the week they can (one set of hours for every raid, §8 第 2 題),
-- set by the member themself or, for members without the toolkit, by a
-- 團本管理者. Both layers are kept and shown apart, each with its source
-- (owner §8 第 4 題); counts use the member's own when there is one (第 9 題).
-- Everybody in the guild sees it (第 5 題). Nothing here needs GF Sync or the
-- website, and no guild is written in.
--
-- GFTKS groups (Share.lua, local = true: GF Sync leaves them out):
--   RMS  團本管理者 (author = the guild master; GUILD only, quick, guard):
--        1;<epoch b36>;<leaderA>;<rank>;<rank name>
--        rank "=" 跟龍火護符一樣 (also when there is none), "-" 只有會長,
--        1..20 that rank and above (the name as picked, AttuneRank.cleanName).
--   RW   my own (author = the character; quick, tomb, guard):
--        1;<raids>;<slots>   raids = the raids' letters sorted ("" = 我不去團本),
--        slots = up to 14, comma separated, 5 characters each: weekday 0-6
--        (0 = Sunday), start and length in half hours, 2 base-36 digits each
--        (start 0..47, length 1..48). Server time (RW.wallOf). 分享 off: withdrawn.
--   RWM1..RWM8  a 團本管理者's settings for others, paged by a hash of the
--        target: 1;<target>.<raids|c>.<roles>.<slot!slot..>.<t>,...
--        c = 清除; roles = main then 可支援 (t / h / d, "" = not given);
--        t = server seconds - Share.EPOCH (b36). At most RW.MAX_MARKS targets
--        a manager, RW.MAX_MARK_PAGE bytes a page (the oldest go first).
--   RMA1..RMA4  a 團本管理者's adds on other leaders' raid tickets, paged by a
--        hash of the ticket id: 1;<ticket>:<target>:<m|x>:<role>[b]:<t>,...
--        (Adventure.lua replays them with the ticket; tickets ended over a day
--        ago are not sent).
-- Who counts as 團本管理者 is worked out from the roster as it is now (RW.Rank):
-- demoted or gone -> their settings and adds stop counting; back -> they
-- count again. Nothing is deleted. 0.16.69 and older do not know these
-- groups: not stored, not relayed, no error (Share).
-- Saved (this computer only): GreenFangToolkitDB.raidWish = { v = 1,
--   rank = { [guild key] = the RMS in force here },
--   chars = { [guid] = { raids, slots = { { d, s, l } }, noGo, noShare, setAt } },
--   marks = { [guild key] = { [my author id] = { [target] = { raids, roles, slots, t } } } },
--   adds  = { [guild key] = { [my author id] = { [ticket] = { [target] = { k, r, b, t } } } } } }.

local _, ns = ...
local str = ns.str

local RW = {}
ns.RaidWish = RW
local function S() return ns.Share end
local function B() return ns.Bank end
local function At() return ns.Attune end
local function AR() return ns.AttuneRank end
local function Data() return ns.AdventureData end

RW.SELF_GROUP = "RW"
RW.MARK_PREFIX, RW.MARK_PAGES = "RWM", 8
RW.RANK_GROUP = "RMS"
RW.ADD_PREFIX, RW.ADD_PAGES = "RMA", 4
RW.MAX_SELF = 128
RW.MAX_SLOTS = 14
RW.DAY = 48       -- half hours a day
RW.WEEK = 7 * 48  -- half hours a week
RW.MAX_MARKS = 300
RW.MAX_MARK_PAGE = 4000
RW.MAX_ADD_PAGE = 3000
RW.MAX_RANK = 20
RW.MAX_RANK_VALUE = 128
RW.UNDO_MAX = 50
RW.STALE_DAYS = 30
RW.ADD_KEEP = 86400 -- a ticket ended this long ago: its adds are not sent any more
RW.version = 0

-- GF-070-A: from the one shared table (Locale.WEEKDAY_ZH, 1 = Sunday); here 0 = Sunday.
RW.WEEKDAY = {}
for i, w in ipairs(ns.Locale.WEEKDAY_ZH) do RW.WEEKDAY[i - 1] = w end
RW.ROLE_NAME = { t = "坦", h = "補", d = "輸出" }

local stats = { saves = 0, marks = 0, rejected = 0, ignored = 0, builds = 0, chosen = 0, denied = 0, adds = 0 }
RW.stats = stats
local addAuthors = {} -- [author] = true: holds an RMA record (filled by RW.managedAdds, onUpdate, RW.setAdd)

local function goodA(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end
local function b36(n) return S().b36(n) end
local function unb36(s) return S().unb36(s) end
local function now() return math.floor(S().serverNow()) end
local function me() return S() and S().selfAuthor() or nil end
local function guildKey() return ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey() or nil end

---------------------------------------------------------------------------
-- The raids (AdventureData's raid lines with a code: a new raid is one more box)
---------------------------------------------------------------------------

function RW.raids()
    local out = {}
    for _, d in ipairs(Data().list("raid")) do
        if type(d.code) == "string" and d.code:match("^%l$") and d.code ~= "c" then
            out[#out + 1] = { id = d.id, code = d.code, name = d.name, short = d.short or d.name }
        end
    end
    return out
end
function RW.raidByCode(code)
    for _, r in ipairs(RW.raids()) do if r.code == code then return r end end
    return nil
end
-- "bh" -> "地深 海加爾" (letters this client does not know are left out).
function RW.raidsText(raids, long)
    local parts = {}
    for _, r in ipairs(RW.raids()) do
        if str(raids):find(r.code, 1, true) then parts[#parts + 1] = long and r.name or r.short end
    end
    return table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- Time (GF-054-A §5.4). Every slot is the server's wall clock: weekday and
-- half hour. 時間來源待探測確認 (Q1 / Q2, 0.16.68's probe): until then the wall
-- clock is GetServerTime() in this computer's time zone, the same clock the
-- adventure tickets show. Only RW.zoneOffset() changes when the probe answers.
---------------------------------------------------------------------------

-- Seconds to add to GetServerTime() for the wall clock the slots are in.
function RW.zoneOffset(t)
    t = t or now()
    local okL, l = pcall(date, "*t", t)
    local okU, u = pcall(date, "!*t", t)
    if not (okL and okU and type(l) == "table" and type(u) == "table") then return 0 end
    local days = 0
    if l.year ~= u.year then days = l.year > u.year and 1 or -1
    elseif l.yday ~= u.yday then days = l.yday - u.yday end
    return ((days * 24 + (l.hour - u.hour)) * 60 + (l.min - u.min)) * 60
end
-- Server seconds -> weekday (0 = Sunday), minute of the day, half-hour cell of the week.
function RW.wallOf(t)
    t = t or now()
    local w = t + RW.zoneOffset(t)
    local day = math.floor(w / 86400)
    local wd = (day + 4) % 7 -- 1970-01-01 was a Thursday
    local minute = math.floor((w % 86400) / 60)
    return wd, minute, wd * RW.DAY + math.floor(minute / 30)
end
-- The computer's clock against the wall clock, in minutes (0 until the probe says otherwise).
function RW.pcDiff() return 0 end

-- 「20:30」 for a half hour 0..48.
function RW.halfText(h)
    h = h % RW.DAY
    return string.format("%02d:%02d", math.floor(h / 2), (h % 2) * 30)
end
-- 「三 20:30～01:00（隔天）」
function RW.slotText(sl)
    local e = sl.s + sl.l
    local next = e > RW.DAY and "（隔天）" or ""
    return RW.WEEKDAY[sl.d] .. " " .. RW.halfText(sl.s) .. "～" .. (e == RW.DAY and "24:00" or RW.halfText(e)) .. next
end
-- Short: 「三 20:30-1」 (hours only when on the hour).
local function shortHalf(h)
    h = h % RW.DAY
    if h % 2 == 0 then return tostring(math.floor(h / 2)) end
    return string.format("%d:30", math.floor(h / 2))
end
function RW.slotsShort(slots)
    local parts = {}
    for _, sl in ipairs(slots or {}) do parts[#parts + 1] = RW.WEEKDAY[sl.d] .. " " .. shortHalf(sl.s) .. "-" .. shortHalf(sl.s + sl.l) end
    return table.concat(parts, "、")
end

---------------------------------------------------------------------------
-- Slots and the RW value (pure)
---------------------------------------------------------------------------

local function two(n)
    local x = b36(n)
    if #x < 2 then x = "0" .. x end
    return x
end
function RW.encodeSlot(sl) return tostring(sl.d) .. two(sl.s) .. two(sl.l) end
function RW.decodeSlot(x)
    local d, s, l = str(x):match("^([0-6])([0-9a-z][0-9a-z])([0-9a-z][0-9a-z])$")
    if not d then return nil end
    s, l = unb36(s), unb36(l)
    if not s or not l or s > 47 or l < 1 or l > 48 then return nil end
    return { d = tonumber(d), s = s, l = l }
end
local function goodSlot(sl)
    return type(sl) == "table" and type(sl.d) == "number" and sl.d >= 0 and sl.d <= 6 and sl.d % 1 == 0
        and type(sl.s) == "number" and sl.s >= 0 and sl.s <= 47 and sl.s % 1 == 0
        and type(sl.l) == "number" and sl.l >= 1 and sl.l <= 48 and sl.l % 1 == 0
end
-- The cells of the week a list covers: { [0..335] = true }, or nil when two overlap.
function RW.cells(slots)
    local c = {}
    for _, sl in ipairs(slots or {}) do
        local p = sl.d * RW.DAY + sl.s
        for i = 0, sl.l - 1 do
            local k = (p + i) % RW.WEEK
            if c[k] then return nil end
            c[k] = true
        end
    end
    return c
end
-- Merge overlapping and touching slots (on the week's ring), split at 24 hours,
-- sorted. nil when the result would be more than RW.MAX_SLOTS.
function RW.normalize(slots)
    local cells = {}
    for _, sl in ipairs(slots or {}) do
        if goodSlot(sl) then
            local p = sl.d * RW.DAY + sl.s
            for i = 0, sl.l - 1 do cells[(p + i) % RW.WEEK] = true end
        end
    end
    if not next(cells) then return {} end
    local start
    for i = 0, RW.WEEK - 1 do
        if cells[i] and not cells[(i - 1) % RW.WEEK] then start = i; break end
    end
    local out = {}
    local function put(p, l)
        while l > 0 do
            local n = math.min(l, RW.DAY)
            out[#out + 1] = { d = math.floor(p / RW.DAY), s = p % RW.DAY, l = n }
            p = (p + n) % RW.WEEK
            l = l - n
        end
    end
    if not start then put(0, RW.WEEK)
    else
        local i, n = 0, 0
        while i < RW.WEEK do
            local k = (start + i) % RW.WEEK
            if cells[k] then
                local l = 0
                while i < RW.WEEK and cells[(start + i) % RW.WEEK] do l = l + 1; i = i + 1 end
                put(k, l)
                n = n + 1
            else
                i = i + 1
            end
        end
    end
    table.sort(out, function(x, y) if x.d ~= y.d then return x.d < y.d end return x.s < y.s end)
    if #out > RW.MAX_SLOTS then return nil end
    return out
end
function RW.slotsKey(slots)
    local parts = {}
    for _, sl in ipairs(RW.normalize(slots) or {}) do parts[#parts + 1] = RW.encodeSlot(sl) end
    return table.concat(parts, ",")
end
local function goodRaids(s, allowClear)
    if allowClear and s == "c" then return true end
    if type(s) ~= "string" or #s > 8 or not s:match("^%l*$") then return false end
    local prev
    for ch in s:gmatch(".") do
        if ch == "c" or (prev and ch <= prev) then return false end -- sorted, once each
        prev = ch
    end
    return true
end
function RW.sortRaids(s)
    local set, list = {}, {}
    for ch in str(s):gmatch("%l") do if ch ~= "c" and not set[ch] then set[ch] = true; list[#list + 1] = ch end end
    table.sort(list)
    return table.concat(list)
end

-- { raids = "bh", slots = { ... } } -> "1;bh;11406,31509"
function RW.encodeSelf(d)
    if type(d) ~= "table" or not goodRaids(d.raids) then return nil end
    local parts = {}
    for _, sl in ipairs(d.slots or {}) do
        if not goodSlot(sl) then return nil end
        parts[#parts + 1] = RW.encodeSlot(sl)
    end
    if #parts > RW.MAX_SLOTS or not RW.cells(d.slots) then return nil end
    local v = "1;" .. d.raids .. ";" .. table.concat(parts, ",")
    if #v > RW.MAX_SELF then return nil end
    return v
end
local function decodeSlotList(s, sep)
    local out = {}
    if s == "" then return out end
    for item in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do
        local sl = RW.decodeSlot(item)
        if not sl then return nil end
        out[#out + 1] = sl
        if #out > RW.MAX_SLOTS then return nil end
    end
    if not RW.cells(out) then return nil end
    return out
end
-- nil for anything malformed. A raid letter this client does not know is kept
-- (a newer client's raid) and not shown.
function RW.decodeSelf(v)
    if type(v) ~= "string" or #v > RW.MAX_SELF then return nil end
    local raids, slots = v:match("^1;(%l*);([0-9a-z,]*)$")
    if not raids or not goodRaids(raids) then return nil end
    local list = decodeSlotList(slots, ",")
    if not list then return nil end
    return { raids = raids, slots = list }
end

---------------------------------------------------------------------------
-- RWM values (pure)
---------------------------------------------------------------------------

function RW.markPage(target)
    local h = unb36(S().hash(target)) or 0
    return h % RW.MARK_PAGES + 1
end
local function goodRoles(r) return type(r) == "string" and r:match("^[thd]?[thd]?[thd]?[thd]?$") ~= nil end

-- list = { { a, raids ("c" = 清除), roles, slots, t } } -> "1;..."
function RW.encodeMarks(list)
    if type(list) ~= "table" then return nil end
    local parts = {}
    for _, e in ipairs(list) do
        if not goodA(e.a) or not goodRaids(e.raids, true) or not goodRoles(e.roles or "")
            or type(e.t) ~= "number" or e.t < S().EPOCH then return nil end
        local sl = {}
        for _, x in ipairs(e.raids == "c" and {} or e.slots or {}) do
            if not goodSlot(x) then return nil end
            sl[#sl + 1] = RW.encodeSlot(x)
        end
        if #sl > RW.MAX_SLOTS then return nil end
        parts[#parts + 1] = table.concat({ e.a, e.raids, e.roles or "", table.concat(sl, "!"), b36(math.floor(e.t - S().EPOCH)) }, ".")
    end
    if #parts > RW.MAX_MARKS then return nil end
    local v = "1;" .. table.concat(parts, ",")
    if #v > RW.MAX_MARK_PAGE then return nil end
    return v
end
function RW.decodeMarks(v)
    if type(v) ~= "string" or #v > RW.MAX_MARK_PAGE then return nil end
    local body = v:match("^1;(.*)$")
    if not body then return nil end
    local out, seen = {}, {}
    if body == "" then return out end
    local limit = S().serverNow() + S().FUTURE
    for item in (body .. ","):gmatch("([^,]*),") do
        local a, raids, roles, slots, tr = item:match("^([%w%-]+)%.(%l*)%.([thd]*)%.([0-9a-z!]*)%.([0-9a-z]+)$")
        local d = tr and unb36(tr)
        if not a or not d or #a > 40 or seen[a] or not goodRaids(raids, true) or not goodRoles(roles) then return nil end
        local t = S().EPOCH + d
        if t > limit then return nil end
        local list = decodeSlotList(slots, "!")
        if not list or (raids == "c" and #list > 0) then return nil end
        seen[a] = true
        out[#out + 1] = { a = a, raids = raids, roles = roles, slots = list, t = t }
        if #out > RW.MAX_MARKS then return nil end
    end
    return out
end

---------------------------------------------------------------------------
-- RMS (pure)
---------------------------------------------------------------------------

local function goodTime(t) return type(t) == "number" and t >= S().EPOCH and t <= S().serverNow() + S().FUTURE end

-- s = { epoch, leader, rank = "=" | "-" | 1..20, name }
function RW.encodeRank(s)
    if type(s) ~= "table" or not goodTime(s.epoch) or not goodA(s.leader) then return nil end
    local rank, name = s.rank, ""
    if rank == nil then rank = "=" end
    if rank ~= "=" and rank ~= "-" then
        if type(rank) ~= "number" or rank < 1 or rank > RW.MAX_RANK or rank % 1 ~= 0 then return nil end
        name = AR().cleanName(s.name)
        if name == "" then return nil end
        rank = tostring(rank)
    end
    local v = table.concat({ "1", b36(math.floor(s.epoch)), s.leader, rank, name }, ";")
    if #v > RW.MAX_RANK_VALUE then return nil end
    return v
end
function RW.decodeRank(v)
    if type(v) ~= "string" or #v > RW.MAX_RANK_VALUE then return nil end
    local ep, leader, rank, name = v:match("^1;([0-9a-z]+);([%w%-]+);([=%-0-9]+);(.*)$")
    local epoch = ep and unb36(ep)
    if not epoch or not goodTime(epoch) or not goodA(leader) then return nil end
    if rank == "=" or rank == "-" then
        if name ~= "" then return nil end
        return { epoch = epoch, leader = leader, rank = rank }
    end
    local n = rank:match("^[1-9]%d?$") and tonumber(rank)
    if not n or n > RW.MAX_RANK then return nil end
    if name == "" or AR().cleanName(name) ~= name then return nil end
    return { epoch = epoch, leader = leader, rank = n, name = name }
end

---------------------------------------------------------------------------
-- RMA values (pure)
---------------------------------------------------------------------------

local function goodTicket(id) return type(id) == "string" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end
function RW.addPage(ticket)
    local h = unb36(S().hash(ticket)) or 0
    return h % RW.ADD_PAGES + 1
end
-- list = { { id, a, k = "m"|"x", r = "t"|"h"|"d", b = true|nil, t } }
function RW.encodeAdds(list)
    if type(list) ~= "table" then return nil end
    local parts = {}
    for _, e in ipairs(list) do
        if not goodTicket(e.id) or not goodA(e.a) or not (e.k == "m" or e.k == "x")
            or not (e.r == "t" or e.r == "h" or e.r == "d") or type(e.t) ~= "number" or e.t < S().EPOCH then return nil end
        parts[#parts + 1] = table.concat({ e.id, e.a, e.k, e.r .. (e.b and "b" or ""), b36(math.floor(e.t - S().EPOCH)) }, ":")
    end
    local v = "1;" .. table.concat(parts, ",")
    if #v > RW.MAX_ADD_PAGE then return nil end
    return v
end
function RW.decodeAdds(v)
    if type(v) ~= "string" or #v > RW.MAX_ADD_PAGE then return nil end
    local body = v:match("^1;(.*)$")
    if not body then return nil end
    local out, seen = {}, {}
    if body == "" then return out end
    local limit = S().serverNow() + S().FUTURE
    for item in (body .. ","):gmatch("([^,]*),") do
        local id, a, k, r, b, tr = item:match("^([0-9a-z.]+):([%w%-]+):([mx]):([thd])(b?):([0-9a-z]+)$")
        local d = tr and unb36(tr)
        if not id or not d or #id > 64 or #a > 40 then return nil end
        local t = S().EPOCH + d
        if t > limit then return nil end
        local key = id .. "|" .. a
        if seen[key] then return nil end
        seen[key] = true
        out[#out + 1] = { id = id, a = a, k = k, r = r, b = b == "b" or nil, t = t }
    end
    return out
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

local function db()
    if not ns.db then return nil end
    local d = ns.db.raidWish
    if type(d) ~= "table" then d = { v = 1 }; ns.db.raidWish = d end
    for _, k in ipairs({ "chars", "marks", "adds", "rank" }) do if type(d[k]) ~= "table" then d[k] = {} end end
    return d
end
local function char()
    local d, guid = db(), str(ns.selfGUID and ns.selfGUID())
    if not d or guid == "" then return nil end
    local c = d.chars[guid]
    if type(c) ~= "table" then c = {}; d.chars[guid] = c end
    if type(c.slots) ~= "table" then c.slots = {} end
    if type(c.raids) ~= "string" then c.raids = "" end
    return c
end
RW.char = char
local function mine(kind, create)
    local d, a, key = db(), me(), guildKey()
    if not (d and a and key) then return nil end
    local g = d[kind][key]
    if type(g) ~= "table" then
        if not create then return nil end
        g = {}; d[kind][key] = g
    end
    local m = g[a]
    if type(m) ~= "table" then
        if not create then return nil end
        m = {}; g[a] = m
    end
    return m
end
function RW.myMarks(create) return mine("marks", create) end
function RW.myAdds(create) return mine("adds", create) end

local listeners = {}
function RW.onChange(fn) listeners[#listeners + 1] = fn end
function RW.changed()
    RW.version = RW.version + 1
    ns.coalesce("raidwish-changed", 0.2, function() for _, fn in ipairs(listeners) do pcall(fn) end end)
end

---------------------------------------------------------------------------
-- 團本管理者 (RMS): who may set others and add to other leaders' raid tickets
---------------------------------------------------------------------------

local Rk = {}
RW.Rank = Rk
Rk.ATTUNE_TEXT = "跟龍火護符一樣"
Rk.LEADER_TEXT = "只有會長"
Rk.LABEL = "團本管理者"
Rk.CHANGED = "階級名稱或順序變了，請重新選"
Rk.RESULT = { ok = "已更新團本管理者", same = "沒有改變", ["no-authority"] = "只有會長可以改",
    roster = "名冊還沒載入", bad = "沒有這個階級", wait = "時間不對，過一會再改" }

local function rankSaved(create)
    local d = db()
    local key = guildKey()
    if not (d and key) then return nil end
    local L = d.rank[key]
    if L ~= nil and (type(L) ~= "table" or not goodA(L.leader) or type(L.epoch) ~= "number" or type(L.t) ~= "number"
        or not (L.rank == "=" or L.rank == "-" or (type(L.rank) == "number" and type(L.name) == "string"))) then
        d.rank[key] = nil; L = nil
    end
    return L, d.rank, key
end

-- The current guild master's setting, or nil and why ("roster" / "none").
function Rk.setting()
    local leaderA = B().rosterLeader()
    if not leaderA then return nil, "roster" end
    local L, all, key = rankSaved()
    local rec = S().get(leaderA, RW.RANK_GROUP)
    local s = rec and RW.decodeRank(rec.v)
    if s and s.leader == leaderA and (not L or L.leader ~= leaderA or rec.t >= L.t) then
        if not (L and L.leader == leaderA and L.t == rec.t and L.epoch == s.epoch) and all then
            L = { leader = leaderA, epoch = s.epoch, rank = s.rank, name = s.name, t = rec.t }
            all[key] = L
        end
    end
    if L and L.leader == leaderA then return L end
    return nil, "none"
end

-- { mode = "attune" | "leader" | "rank", floor (rank index), state, setting }; cached.
local rmemo = {}
local function rankKey(leaderA, snap)
    local L = rankSaved()
    local rec = leaderA and S().get(leaderA, RW.RANK_GROUP)
    return table.concat({ tostring(S().version), tostring(ns.Roster and ns.Roster.version), str(leaderA),
        tostring(rec and rec.t), tostring(rec and rec.h), tostring(L and L.t), tostring(snap) }, "|")
end
function Rk.rule()
    local leaderA = B().rosterLeader()
    local snap = ns.Roster and ns.Roster.current()
    local key = rankKey(leaderA, snap)
    if rmemo.key == key then return rmemo.out end
    local out = { mode = "attune", state = "default" }
    local s, why = Rk.setting()
    out.setting = s
    if not snap then out.state = "roster"
    elseif not s then out.state = why == "roster" and "roster" or "none"
    elseif s.rank == "=" then out.state = "ok"
    elseif s.rank == "-" then out.mode, out.state = "leader", "ok"
    else
        out.mode = "rank"
        local ranks = AR().rosterRanks(snap)
        local at = ranks[s.rank]
        if at and at.names[s.name] then out.floor, out.state = s.rank, "ok"
        else
            local low
            for i, r in pairs(ranks) do if i >= 1 and r.names[s.name] and (not low or i < low) then low = i end end
            -- Moved: the narrower of both readings. Gone: only the guild master (the
            -- narrow side: the guild master did pick a range, GF-054-A §5.7).
            if low then out.floor, out.state = math.min(low, s.rank), "moved"
            else out.mode, out.state = "leader", "missing" end
        end
    end
    rmemo = { key = rankKey(leaderA, snap), out = out }
    return out
end
function Rk.resetCache() rmemo = {} end

-- May author a act as 團本管理者 now, and from when? nil = no; 0 = all they
-- wrote counts; else server seconds (跟龍火護符一樣: an 審核幹部's appointment).
function Rk.floorFor(a)
    if not goodA(a) then return nil end
    local leaderA = B().rosterLeader()
    if a == leaderA then return 0 end
    if not S().memberFor(a) then return nil end
    local r = Rk.rule()
    if r.mode == "attune" then return At().markFloor(a, leaderA) end
    if r.mode == "rank" and r.floor then
        local i = ns.num(S().memberFor(a).rankIndex)
        if i and i >= 0 and i <= r.floor then return 0 end
    end
    return nil
end
function Rk.allows(a) return Rk.floorFor(a) ~= nil end
function Rk.isManager() return Rk.allows(me()) end
-- For caches: changes whenever whose settings may count changes.
function Rk.coreKey()
    local r = Rk.rule()
    return table.concat({ r.mode, tostring(r.floor), r.state, tostring(r.setting and r.setting.epoch),
        r.mode == "attune" and At().floorKey() or "" }, ":")
end
function Rk.key() return Rk.coreKey() .. ":" .. tostring(ns.Roster and ns.Roster.version) end
function Rk.count()
    local snap = ns.Roster and ns.Roster.current()
    local n = 0
    for _, m in ipairs(snap and snap.members or {}) do
        local a = S().authorOf(m.guid)
        if a and Rk.allows(a) then n = n + 1 end
    end
    return n
end
function Rk.options()
    local list = { { value = "=", text = Rk.ATTUNE_TEXT }, { value = "-", text = Rk.LEADER_TEXT } }
    for i, o in ipairs(AR().options()) do
        if i > 1 and o.value ~= nil then list[#list + 1] = { value = o.value, text = o.text, name = o.name } end
    end
    return list
end
function Rk.textFor(s)
    if not s or s.rank == "=" or s.rank == nil then return Rk.ATTUNE_TEXT end
    if s.rank == "-" then return Rk.LEADER_TEXT end
    return s.name .. "以上"
end

-- rank = "=" / "-" / a rank index from Rk.options(). Returns a Rk.RESULT key.
function Rk.choose(rank)
    if not B().canManage() then stats.denied = stats.denied + 1; return "no-authority" end
    local snap = ns.Roster and ns.Roster.current()
    if not snap then return "roster" end
    if rank == nil then rank = "=" end
    local name
    if rank ~= "=" and rank ~= "-" then
        local r = AR().rosterRanks(snap)[rank]
        if type(rank) ~= "number" or rank < 1 or rank > RW.MAX_RANK or not r or #r.list == 0 then return "bad" end
        name = r.list[1]
    end
    local cur = Rk.rule()
    local s = cur.setting
    if s and s.rank == rank and (type(rank) ~= "number" or (s.name == name and cur.state == "ok")) then return "same" end
    if not s and rank == "=" then return "same" end
    local t = now()
    local epoch = math.max(t, (s and s.epoch or 0) + 1)
    if epoch > t + S().FUTURE then return "wait" end
    local L = { leader = me(), epoch = epoch, rank = rank, name = name, t = 0 }
    local v = RW.encodeRank(L)
    if not v then return "bad" end
    local r = S().ownRecord(RW.RANK_GROUP, v, true)
    if r ~= "stored" and r ~= "same" then return "wait" end
    local rec = S().get(L.leader, RW.RANK_GROUP)
    if rec and rec.v == v then
        L.t = rec.t
        local _, all, key = rankSaved()
        if all then all[key] = L end
    end
    stats.chosen = stats.chosen + 1
    rmemo = {}
    RW.changed()
    return "ok"
end
function Rk.ownValue()
    if not B().canManage() then return nil end
    local s = Rk.setting()
    if not s or s.leader ~= me() then return nil end
    return RW.encodeRank(s)
end

---------------------------------------------------------------------------
-- My own wish (RW)
---------------------------------------------------------------------------

function RW.sharing()
    local c = char()
    return not (c and c.noShare)
end
-- What I set: { raids, slots, noGo } (a copy).
function RW.mine()
    local c = char()
    if not c then return { raids = "", slots = {} } end
    local sl = {}
    for _, x in ipairs(c.slots) do sl[#sl + 1] = { d = x.d, s = x.s, l = x.l } end
    return { raids = c.raids, slots = sl, noGo = c.noGo and true or nil, setAt = c.setAt }
end
-- What RW carries for me now (nil: nothing set, or 分享 off).
function RW.ownSelfValue()
    local c = char()
    if not c or c.noShare then return nil end
    local raids = c.noGo and "" or c.raids
    if raids == "" and not c.noGo then return nil end
    return RW.encodeSelf({ raids = raids, slots = RW.normalize(c.slots) or {} })
end
local function publishSelf()
    local v = RW.ownSelfValue()
    if v then S().ownRecord(RW.SELF_GROUP, v, true)
    elseif S().ownChanged then S().ownChanged(nil, true) end -- withdrawn within seconds
end

-- Save my wish. w = { raids, slots, noGo }. Returns "ok", "same", "many"
-- (more than RW.MAX_SLOTS after merging), "bad", "unknown".
function RW.setMine(w)
    local c = char()
    if not c then return "unknown" end
    if type(w) ~= "table" then return "bad" end
    local raids = RW.sortRaids(w.raids)
    local slots = RW.normalize(w.slots or {})
    if not slots then return "many" end
    local noGo = w.noGo and true or nil
    if raids == c.raids and RW.slotsKey(slots) == RW.slotsKey(c.slots) and noGo == c.noGo then return "same" end
    c.raids, c.slots, c.noGo, c.setAt = raids, slots, noGo, now()
    stats.saves = stats.saves + 1
    publishSelf()
    RW.changed()
    return "ok"
end
function RW.clearMine()
    local c = char()
    if not c then return "unknown" end
    if c.raids == "" and #c.slots == 0 and not c.noGo then return "same" end
    c.raids, c.slots, c.noGo, c.setAt = "", {}, nil, now()
    publishSelf()
    RW.changed()
    return "ok"
end
function RW.setShare(on)
    local c = char()
    if not c then return "unknown" end
    on = on and true or false
    if (not c.noShare) == on then return "same" end
    c.noShare = (not on) or nil
    publishSelf()
    RW.changed()
    return "ok"
end

---------------------------------------------------------------------------
-- 管理者設定 (RWM)
---------------------------------------------------------------------------

local function rosterReady() return ns.Roster and ns.Roster.current() ~= nil end
function RW.canMark(a)
    if not goodA(a) then return false end
    if a == me() then return true end
    return Rk.isManager()
end

-- My marks on one page, as the wire wants them (members not in the roster left out).
function RW.ownMarkValue(page)
    local m = RW.myMarks(false)
    if not m then return nil end
    local ready = rosterReady()
    local all = {}
    for a, e in pairs(m) do
        if type(e) == "table" and type(e.t) == "number" and (not ready or S().memberFor(a)) then
            all[#all + 1] = { a = a, raids = e.raids, roles = e.roles or "", slots = e.slots or {}, t = e.t }
        end
    end
    table.sort(all, function(x, y) if x.t ~= y.t then return x.t > y.t end return x.a < y.a end)
    while #all > RW.MAX_MARKS do table.remove(all) end -- the oldest go first
    local list = {}
    for _, e in ipairs(all) do if RW.markPage(e.a) == page then list[#list + 1] = e end end
    if #list == 0 then
        -- Nothing on this page: an empty value only when I wrote it before (taking it back).
        if S().get(me(), RW.MARK_PREFIX .. page) then return "1;" end
        return nil
    end
    local v = RW.encodeMarks(list)
    while not v and #list > 0 do table.remove(list); v = RW.encodeMarks(list) end
    return v
end
local function publishMarkPage(page)
    local v = RW.ownMarkValue(page)
    if not v then return "none" end
    return S().ownRecord(RW.MARK_PREFIX .. page, v, true)
end

local undo = {} -- this session: { { a, prev = entry | nil } }
function RW.undoList() return undo end

-- Set target a's 管理者設定. w = { raids, roles, slots } or "c" (清除).
-- Returns "ok", "same", "no-authority", "roster", "not-found", "many", "bad".
function RW.mark(a, w)
    if not RW.canMark(a) then stats.rejected = stats.rejected + 1; return "no-authority" end
    if not rosterReady() then return "roster" end
    if not S().memberFor(a) then return "not-found" end
    local e
    if w == "c" then
        e = { raids = "c", roles = "", slots = {} }
    elseif type(w) == "table" then
        local slots = RW.normalize(w.slots or {})
        if not slots then return "many" end
        local roles = str(w.roles)
        if not goodRoles(roles) then return "bad" end
        e = { raids = RW.sortRaids(w.raids), roles = roles, slots = slots }
    else
        return "bad"
    end
    local m = RW.myMarks(true)
    if not m then return "roster" end
    local cur = m[a]
    if cur and cur.raids == e.raids and (cur.roles or "") == e.roles and RW.slotsKey(cur.slots) == RW.slotsKey(e.slots) then
        return "same"
    end
    if w == "c" and not cur and not (RW.layers(a).mgr) then return "same" end -- nothing to clear
    local count = 0
    for _ in pairs(m) do count = count + 1 end
    undo[#undo + 1] = { a = a, prev = cur }
    while #undo > RW.UNDO_MAX do table.remove(undo, 1) end
    local t = now()
    if cur and cur.t >= t then t = cur.t + 1 end
    e.t = t
    m[a] = e
    stats.marks = stats.marks + 1
    publishMarkPage(RW.markPage(a))
    RW.changed()
    return "ok", count >= RW.MAX_MARKS and "many" or nil
end

function RW.undo()
    local u = table.remove(undo)
    if not u then return "none" end
    local m = RW.myMarks(true)
    if not m then return "none" end
    if u.prev then
        local t = math.max(now(), ((m[u.a] or {}).t or 0) + 1)
        m[u.a] = { raids = u.prev.raids, roles = u.prev.roles, slots = u.prev.slots, t = t }
    else
        m[u.a] = nil
    end
    publishMarkPage(RW.markPage(u.a))
    RW.changed()
    return "ok", u.a
end

---------------------------------------------------------------------------
-- The two layers, merged from RW and every counting RWM (cached)
---------------------------------------------------------------------------

local cache = {}
local function cacheKey()
    return table.concat({ tostring(S().version), tostring(ns.Roster and ns.Roster.version), tostring(RW.version),
        Rk.key(), str(me()) }, "|")
end
local function build()
    local key = cacheKey()
    if cache.key == key then return cache end
    stats.builds = stats.builds + 1
    local c = { key = key, best = {}, ignored = 0, markers = 0, byGuid = {} }
    local s = S().store()
    for a, groups in pairs(s and s.rec or {}) do
        local floor, asked = nil, false
        local any = false
        for p = 1, RW.MARK_PAGES do
            local g = RW.MARK_PREFIX .. p
            if groups[g] then
                local list = S().decoded(a, g)
                if list then
                    any = true
                    if not asked then floor, asked = Rk.floorFor(a), true end
                    for _, e in ipairs(list) do
                        if e.a == a or (floor ~= nil and e.t >= floor) then
                            local b = c.best[e.a]
                            if not b or e.t > b.t or (e.t == b.t and a < b.by) then
                                c.best[e.a] = { raids = e.raids, roles = e.roles, slots = e.slots, t = e.t, by = a }
                            end
                        else
                            c.ignored = c.ignored + 1
                        end
                    end
                end
            end
        end
        if any then c.markers = c.markers + 1 end
    end
    stats.ignored = c.ignored
    cache = c
    return c
end
function RW.resetCache() cache = {} end

local function hasToolkit(a)
    local recs = S().records(a)
    return type(recs) == "table" and next(recs) ~= nil
end
local function same(x, y)
    return x.raids == y.raids and RW.slotsKey(x.slots) == RW.slotsKey(y.slots)
end

-- { self = { raids, slots, t } | nil, selfState = set | nogo | none | noshare | notool,
--   mgr = { raids, roles, slots, t, by } | nil, effective, src = self | mgr | nil, mismatch }
local function layersFrom(c, a)
    local out = { selfState = "none" }
    if a == nil then return out end
    if a == me() then
        local ch = char()
        if ch and ch.noShare then out.selfState = "noshare"
        elseif ch and ch.noGo then out.self = { raids = "", slots = RW.normalize(ch.slots) or {}, t = ch.setAt }
        elseif ch and ch.raids ~= "" then out.self = { raids = ch.raids, slots = RW.normalize(ch.slots) or {}, t = ch.setAt } end
    else
        local d = S().decoded(a, RW.SELF_GROUP)
        if d then out.self = { raids = d.raids, slots = d.slots, t = (S().get(a, RW.SELF_GROUP) or {}).t }
        else
            local st = S().store()
            if st and st.tomb[a] and st.tomb[a][RW.SELF_GROUP] then out.selfState = "noshare"
            elseif not hasToolkit(a) then out.selfState = "notool" end
        end
    end
    if out.self then out.selfState = out.self.raids == "" and "nogo" or "set" end
    local b = c.best[a]
    if b and b.raids ~= "c" then out.mgr = b end
    out.mgrCleared = (b and b.raids == "c") and b or nil
    if out.self then out.effective, out.src = out.self, "self"
    elseif out.mgr then out.effective, out.src = out.mgr, "mgr" end
    out.mismatch = (out.self and out.mgr and not same(out.self, out.mgr)) or nil
    return out
end
function RW.layers(a) return layersFrom(build(), a) end

---------------------------------------------------------------------------
-- The list and the counts (the 團本意願 window)
---------------------------------------------------------------------------

-- Seconds a member has been offline by the roster's 上次上線 (nil: online or not told).
local function offlineSecs(m, a)
    if m.online then return nil end
    local A = ns.Adventure
    return A and A.lastOnlineFloor and A.lastOnlineFloor(a) or nil
end

-- Every roster member: rows { m, a, guid, L (layers), stale, alt (counted with
-- another character), role } and the counts (cached with the layers).
function RW.data()
    local c = build()
    if c.data then return c.data end
    local snap = ns.Roster and ns.Roster.current()
    local out = { rows = {}, ready = snap ~= nil, raids = {}, byCode = {} }
    c.data = out
    if not snap then return out end
    local Alts = ns.Alts
    local staleAfter = RW.STALE_DAYS * 86400
    local groups = {} -- [person key] = { rows }
    for _, m in ipairs(snap.members) do
        local a = S().authorOf(m.guid)
        if a then
            local L = layersFrom(c, a)
            local row = { m = m, a = a, guid = m.guid, L = L }
            local off = (L.effective or L.mgr or L.self) and offlineSecs(m, a) or nil
            row.stale = off ~= nil and off >= staleAfter or nil
            local role
            if L.src == "mgr" and L.mgr.roles ~= "" then role = L.mgr.roles:sub(1, 1)
            else
                local P = ns.Profile
                local p = P and P.roles and P.roles(m.guid)
                role = p and p.main or (L.mgr and L.mgr.roles ~= "" and L.mgr.roles:sub(1, 1)) or nil
            end
            row.role = role
            out.rows[#out.rows + 1] = row
            local main = Alts and Alts.mainOf and Alts.mainOf(m.guid)
            local pk = main and main.a or a
            row.person = pk
            groups[pk] = groups[pk] or {}
            table.insert(groups[pk], row)
        end
    end
    -- §4: one person is counted once (the character with a wish; the main first).
    for pk, list in pairs(groups) do
        local pick
        for _, r in ipairs(list) do
            if r.L.effective and (not pick or r.a == pk) then pick = r end
        end
        for _, r in ipairs(list) do
            if pick and r ~= pick then r.alt = pick end
        end
    end
    for _, r in ipairs(RW.raids()) do
        local x = { code = r.code, raid = r, n = 0, mismatch = 0, cells = {}, roleCells = {}, people = {}, mismatchPeople = {} }
        for i = 0, RW.WEEK - 1 do x.cells[i] = 0; x.roleCells[i] = { t = 0, h = 0, d = 0, ["?"] = 0 } end
        out.raids[#out.raids + 1] = x
        out.byCode[r.code] = x
    end
    for _, row in ipairs(out.rows) do
        local L = row.L
        if L.mismatch then
            for _, x in ipairs(out.raids) do
                if str(L.self.raids):find(x.code, 1, true) or str(L.mgr.raids):find(x.code, 1, true) then
                    x.mismatch = x.mismatch + 1
                    x.mismatchPeople[#x.mismatchPeople + 1] = row
                end
            end
        end
        local e = L.effective
        if e and not row.alt and not row.stale then
            local cells = RW.cells(e.slots) or {}
            for _, x in ipairs(out.raids) do
                if e.raids:find(x.code, 1, true) then
                    x.n = x.n + 1
                    x.people[#x.people + 1] = row
                    local rk = (row.role == "t" or row.role == "h" or row.role == "d") and row.role or "?"
                    for k in pairs(cells) do
                        x.cells[k] = x.cells[k] + 1
                        x.roleCells[k][rk] = x.roleCells[k][rk] + 1
                    end
                end
            end
        end
    end
    for _, x in ipairs(out.raids) do x.best = RW.bestRuns(x.cells) end
    return out
end

-- The hours most people can: up to `max` runs { start cell, length, n }, the
-- highest counts first (a run = consecutive cells with that count).
function RW.bestRuns(cells, max)
    max = max or 3
    local levels, seen = {}, {}
    for i = 0, RW.WEEK - 1 do
        local n = cells[i] or 0
        if n > 0 and not seen[n] then seen[n] = true; levels[#levels + 1] = n end
    end
    table.sort(levels, function(x, y) return x > y end)
    local out = {}
    for _, n in ipairs(levels) do
        local i = 0
        while i < RW.WEEK and #out < max do
            if (cells[i] or 0) == n and (cells[(i - 1) % RW.WEEK] or 0) ~= n then
                local l = 0
                while l < RW.WEEK and (cells[(i + l) % RW.WEEK] or 0) == n do l = l + 1 end
                out[#out + 1] = { s = i, l = l, n = n }
                i = i + math.max(1, l)
            else
                i = i + 1
            end
        end
        if #out >= max then break end
    end
    return out
end
function RW.runText(run)
    local d, s = math.floor(run.s / RW.DAY), run.s % RW.DAY
    return RW.slotText({ d = d, s = s, l = math.min(run.l, RW.DAY) }) .. string.format("（%d 人）", run.n)
end

-- Rows for the window. opts = { query, online, notool, mismatch, raid (code) }.
function RW.view(opts)
    opts = opts or {}
    local d = RW.data()
    local out = { rows = {}, ready = d.ready, data = d }
    local q = ns.keyName(opts.query or "")
    for _, r in ipairs(d.rows) do
        local L = r.L
        local has = L.self or L.mgr or L.selfState == "nogo"
        local inRaid = not opts.raid or (L.self and L.self.raids:find(opts.raid, 1, true))
            or (L.mgr and L.mgr.raids:find(opts.raid, 1, true))
        if (has or opts.notool or q ~= "")
            and inRaid
            and (q == "" or ns.keyName(r.m.name):find(q, 1, true))
            and (not opts.online or r.m.online == true)
            and (not opts.notool or L.selfState == "notool")
            and (not opts.mismatch or L.mismatch) then
            out.rows[#out.rows + 1] = r
        end
    end
    table.sort(out.rows, function(x, y) return str(x.m.name) < str(y.m.name) end)
    return out
end

function RW.nameOf(a)
    local m = a and S().memberFor(a)
    if not m then return "?" end
    if ns.UI and ns.UI.displayName then return ns.UI.displayName(m.name) end
    return ns.shortName(m.name)
end
-- 「地深 海加爾｜一 20-23、三 20:30-1」, 「不去」
function RW.wishText(w)
    if not w then return "" end
    if w.raids == "" then return "不去" end
    local s = RW.raidsText(w.raids)
    local t = RW.slotsShort(w.slots)
    if t ~= "" then s = s .. "｜" .. t end
    return s
end
-- A withdrawn RW (tombstone) is 分享 off or 清除我的設定: the wire cannot tell them apart.
RW.SELF_STATE_TEXT = { none = "沒填", noshare = "沒分享或已清除", notool = "（沒裝工具箱）" }
function RW.selfText(L)
    if L.self then return RW.wishText(L.self) end
    return RW.SELF_STATE_TEXT[L.selfState] or ""
end
function RW.mgrText(L)
    if not L.mgr then return "－" end
    return RW.nameOf(L.mgr.by) .. "：" .. RW.wishText(L.mgr)
end

---------------------------------------------------------------------------
-- 團本管理者 adds on other leaders' raid tickets (RMA; replayed by Adventure)
---------------------------------------------------------------------------

-- My adds on one page, as the wire wants them: tickets ended more than
-- RW.ADD_KEEP ago are left out (and forgotten here).
function RW.ownAddValue(page)
    local m = RW.myAdds(false)
    if not m then return nil end
    local A = ns.Adventure
    local t = now()
    local list = {}
    for id, targets in pairs(m) do
        local v = A and A.get and A.get(id)
        local over = v and v.closed and (v.closedAt or t) < t - RW.ADD_KEEP
        if over then m[id] = nil
        elseif RW.addPage(id) == page and type(targets) == "table" then
            for a, e in pairs(targets) do
                if type(e) == "table" then list[#list + 1] = { id = id, a = a, k = e.k, r = e.r, b = e.b, t = e.t } end
            end
        end
    end
    table.sort(list, function(x, y) if x.t ~= y.t then return x.t > y.t end return x.id .. x.a < y.id .. y.a end)
    if #list == 0 then
        if S().get(me(), RW.ADD_PREFIX .. page) then return "1;" end
        return nil
    end
    local v = RW.encodeAdds(list)
    while not v and #list > 0 do table.remove(list); v = RW.encodeAdds(list) end
    return v
end
function RW.publishAdds(id)
    local v = RW.ownAddValue(RW.addPage(id))
    if not v then return "none" end
    return S().ownRecord(RW.ADD_PREFIX .. RW.addPage(id), v, true)
end
-- My entry for (ticket, target), or nil.
function RW.myAdd(id, a)
    local m = RW.myAdds(false)
    return m and m[id] and m[id][a] or nil
end
-- Write my entry for (ticket, target): e = { k, r, b } or nil (none). Returns the one it replaced.
function RW.setAdd(id, a, e)
    local m = RW.myAdds(true)
    if not m then return nil, "roster" end
    m[id] = m[id] or {}
    local prev = m[id][a]
    if e then
        local t = now()
        if prev and prev.t >= t then t = prev.t + 1 end
        m[id][a] = { k = e.k, r = e.r, b = e.b, t = e.keepT or t }
    else
        m[id][a] = nil
        if not next(m[id]) then m[id] = nil end
    end
    stats.adds = stats.adds + 1
    RW.publishAdds(id)
    addAuthors[me()] = true
    RW.addsVersion = RW.addsVersion + 1
    RW.changed()
    if ns.Adventure and ns.Adventure.refresh then ns.Adventure.refresh() end
    return prev
end

-- Every counting and lapsed manager entry by ticket: { [ticket] = { use = { [target] = e }, lapsed = { [target] = e } } },
-- e = { a, k, r, b, t, by }. Cached; RW.addsKey() names the cache.
-- The key changes when an RMA record changes (RW.addsVersion), when the rule
-- changes, or when one of the authors of RMA records gains or loses the right
-- (a demotion: the roster): not on every roster scan or share record.
local acache = {}
RW.addsVersion = 0
local function addsSig()
    local list = {}
    for a in pairs(addAuthors) do list[#list + 1] = a end
    table.sort(list)
    for i, a in ipairs(list) do list[i] = a .. "=" .. tostring(Rk.floorFor(a)) end
    return tostring(RW.addsVersion) .. "|" .. Rk.coreKey() .. "|" .. table.concat(list, ",")
end
function RW.addsKey() return addsSig() end
function RW.managedAdds()
    local key = addsSig()
    if acache.key == key then return acache.out end
    local out = {}
    local s = S().store()
    for by, groups in pairs(s and s.rec or {}) do
        local floor, asked
        for p = 1, RW.ADD_PAGES do
            local g = RW.ADD_PREFIX .. p
            if groups[g] then
                if not addAuthors[by] then addAuthors[by] = true; key = nil end
                local list = S().decoded(by, g)
                for _, e in ipairs(list or {}) do
                    if not asked then floor, asked = Rk.floorFor(by), true end
                    local slot = out[e.id] or { use = {}, lapsed = {} }
                    out[e.id] = slot
                    local x = { a = e.a, k = e.k, r = e.r, b = e.b, t = e.t, by = by }
                    local into = (floor ~= nil and e.t >= floor) and slot.use or slot.lapsed
                    local cur = into[e.a]
                    if not cur or e.t > cur.t or (e.t == cur.t and by < cur.by) then into[e.a] = x end
                end
            end
        end
    end
    -- A lapsed entry matters only when no counting one is newer.
    for _, slot in pairs(out) do
        for a, e in pairs(slot.lapsed) do
            local u = slot.use[a]
            if (u and u.t >= e.t) or e.k ~= "m" then slot.lapsed[a] = nil end
        end
    end
    acache = { key = key or addsSig(), out = out }
    return out
end

---------------------------------------------------------------------------
-- The share groups, and when they change
---------------------------------------------------------------------------

local function codec(name, match, decode, extra)
    local c = {
        name = name, quick = true, ["local"] = true, guard = true, match = match,
        encode = function(_, v) return type(v) == "string" and v or nil end,
        decode = function(_, v)
            local d = decode(v)
            if not d then stats.rejected = stats.rejected + 1 end
            return d
        end,
    }
    for k, v in pairs(extra or {}) do c[k] = v end
    ns.Share.registerGroup(c)
end
local function pageOf(prefix, pages, g)
    local n = type(g) == "string" and g:sub(1, #prefix) == prefix and tonumber(g:sub(#prefix + 1)) or nil
    if n and n >= 1 and n <= pages and g == prefix .. n then return n end
    return nil
end
codec("RAID_WISH", function(g) return g == RW.SELF_GROUP end, RW.decodeSelf, {
    tomb = true, -- 分享 off: withdrawn
    ownGroups = { RW.SELF_GROUP },
    own = function() return RW.ownSelfValue() end,
    ownValue = function() return RW.ownSelfValue() end,
})
codec("RAID_WISH_MARKS", function(g) return pageOf(RW.MARK_PREFIX, RW.MARK_PAGES, g) ~= nil end, RW.decodeMarks, {
    ownValue = function(g) return RW.ownMarkValue(pageOf(RW.MARK_PREFIX, RW.MARK_PAGES, g)) end,
})
codec("RAID_MANAGER", function(g) return g == RW.RANK_GROUP end, RW.decodeRank, {
    ownValue = function() return Rk.ownValue() end,
})
codec("RAID_MANAGER_ADDS", function(g) return pageOf(RW.ADD_PREFIX, RW.ADD_PAGES, g) ~= nil end, RW.decodeAdds, {
    ownValue = function(g) return RW.ownAddValue(pageOf(RW.ADD_PREFIX, RW.ADD_PAGES, g)) end,
})

local WATCHED = { RW.SELF_GROUP, RW.RANK_GROUP, "ATS", "KO" }
for p = 1, RW.MARK_PAGES do WATCHED[#WATCHED + 1] = RW.MARK_PREFIX .. p end
local ADDS = {}
for p = 1, RW.ADD_PAGES do ADDS[#ADDS + 1] = RW.ADD_PREFIX .. p end
local sigs, addSigs = {}, {}
ns.Share.onUpdate(function(a)
    if a == nil then return end
    local recs = S().records(a)
    local sig, asig = "", ""
    for _, g in ipairs(WATCHED) do
        local rec = recs and recs[g]
        if rec then sig = sig .. g .. ":" .. tostring(rec.h) .. "|" end
    end
    for _, g in ipairs(ADDS) do
        local rec = recs and recs[g]
        if rec then asig = asig .. g .. ":" .. tostring(rec.h) .. "|" end
    end
    if (sigs[a] or "") ~= sig then sigs[a] = sig; RW.changed() end
    if (addSigs[a] or "") ~= asig then
        addSigs[a] = asig
        if asig ~= "" then addAuthors[a] = true end
        RW.addsVersion = RW.addsVersion + 1
        if ns.Adventure and ns.Adventure.refresh then ns.Adventure.refresh() end
        if ns.Adventure and ns.Adventure.changed then ns.Adventure.changed() end
    end
end)
if At() and At().onChange then At().onChange(function() RW.changed() end) end

-- My pages may name members who were not in the roster at the last send.
if ns.Supply and ns.Supply.watch then
    ns.Supply.watch(function(kind)
        if kind == "start" and RW.myMarks(false) then
            ns.after(6, function() for p = 1, RW.MARK_PAGES do publishMarkPage(p) end end)
        end
    end)
end

---------------------------------------------------------------------------
-- 同步與診斷: one line, no names (of people or ranks)
---------------------------------------------------------------------------

function RW.diagText()
    if ns.guildState() ~= "guild" then return "不在公會" end
    local d = RW.data()
    local selfN, mgrN, mism = 0, 0, 0
    for _, r in ipairs(d.rows) do
        if r.L.self then selfN = selfN + 1 end
        if r.L.mgr then mgrN = mgrN + 1 end
        if r.L.mismatch then mism = mism + 1 end
    end
    local per = {}
    for _, x in ipairs(d.raids) do per[#per + 1] = x.raid.short .. " " .. x.n end
    local r = Rk.rule()
    local mode = ({ attune = "跟龍火護符一樣", leader = "只有會長", rank = "第 " .. tostring((r.floor or 0) + 1) .. " 階以上" })[r.mode]
    local state = ({ ok = "對得上", default = "預設", none = "會長還沒選，用預設", roster = "名冊還沒載入",
        moved = "階級順序變了，暫用較嚴的", missing = "找不到設定的階級，暫時只有會長" })[r.state] or r.state
    local myM, myA = 0, 0
    for _ in pairs(RW.myMarks(false) or {}) do myM = myM + 1 end
    for _, t in pairs(RW.myAdds(false) or {}) do for _ in pairs(t) do myA = myA + 1 end end
    local c = build()
    local mine = RW.layers(me())
    return string.format("想去：%s｜本人設定 %d、管理者設定 %d、不一致 %d｜團本管理者：%s（%s），包含 %d 個角色｜自己：%s（%s）、我是團本管理者：%s｜我的管理者設定 %d 筆、我在別人單上加的 %d 筆｜設定者 %d、不採用 %d、格式不合 %d｜時間：伺服器時間（GetServerTime，時區待探測）",
        #per > 0 and table.concat(per, "、") or "（沒有團本資料）", selfN, mgrN, mism, mode, state, Rk.count(),
        mine.self and "有設定" or "沒設定", RW.sharing() and "分享中" or "不分享", Rk.isManager() and "是" or "否",
        myM, myA, c.markers, c.ignored, stats.rejected)
end
