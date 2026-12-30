-- GuildBank (GF-017, owner 2026-11-28): the game's own guild bank, gold only
-- (GF-045-A: the item tabs are GuildStock.lua's): the balance and the gold log
-- (deposits, withdrawals, repairs ...), so members who did not go to the
-- bank can see them in the toolkit.
--
-- Reading: only while I have the guild bank open myself (the interaction
-- event or GUILDBANKFRAME_OPENED; the toolkit never opens it). The money and
-- log events are registered only while it is open and unregistered when it
-- closes; nothing is read in combat (it waits for the end of combat while
-- the bank is still open). No OnUpdate, no polling: one short ns.coalesce
-- after an event.
-- Only reads: GetGuildBankMoney, GetNumGuildBankMoneyTransactions,
-- GetGuildBankMoneyTransaction, and one log request per visit
-- (QueryGuildBankLog(MAX_GUILDBANK_TABS + 1), what the game's own money log
-- tab asks). No function that moves gold, repairs, buys a tab or changes a
-- permission is ever called (an offline test checks the source).
-- API evidence (GF-017 note): names, arguments and returns from the Forever
-- client's Blizzard_GuildBankUI (Mainline) money log in reckhou/WoWBlzCode;
-- MAX_GUILDBANK_TABS = 8 in its Constants.lua. Not checked in game: every
-- call is pcall'd and checked for existence; what cannot be read is shown as
-- 讀不到, never as 0.
--
-- Times: the game gives each log line as years / months / days / hours ago.
-- It is kept as an approximate server time t with a half-width p (seconds):
-- the real time is within t - p .. t + p. Hours are whole, so p is at least
-- half an hour; a month is counted as 30 days, with 2 days of slack per
-- month and 1 per year.
--
-- Merging: the game gives only the last few dozen lines. Every read (mine or
-- a guild member's shared one) is merged into this computer's log: a line
-- matches a kept line of the same kind, name and amount whose time window
-- overlaps (|t1 - t2| <= p1 + p2 + SLACK), one to one (two equal lines in one
-- read need two kept lines); a match narrows the window, anything else is
-- added. Kept: the newest KEEP_MIN lines and every line of the last KEEP_DAYS
-- days (at most KEEP_MAX).
--
-- Sharing: one Share record group GB per member (local = true: GF Sync does
-- not upload it), GUILD only. The record's time is when that member saw the
-- bank; the newest time among guild roster members wins. Wire value:
--   1;<money b36>;<log>;<entries>
--     log      "1" the log was read, "?" not read
--     entries  newest first, at most MAX_WIRE entries, joined by "/":
--              <kind letter>,<t b36>,<p b36>,<amount b36>,<name>
-- At most MAX_VALUE bytes (measured in tests/addon/gf017_tests.lua).
--
-- GF-018-E (owner 2026-12-02, D-020 1a): kept longer on every computer,
-- without the site or GF Sync, and exported from the page. Three layers in
-- GreenFangToolkitDB.guildBank.guilds[<key>]:
--   log        the recent lines, as before (90 days / 1,000 lines; merged)
--   hist.arch  what the trim used to drop goes here: one string per month
--              (local month "YYYY-MM"), the same item encoding and name
--              cleaning as the GB wire value ("k,t,p,a,name" joined by "/");
--              kept until there are more than ARCHIVE_MAX lines (owner
--              2026-12-02: no age limit), then the oldest whole month goes
--              first; never merged again, only compared
--   hist.mon   a month's totals, made just before its detail goes; kept
--              for good. "1;<covered days>;<guild kinds>;<name>,<kinds>/..."
--              with kinds "<letter><count b36>:<copper b36>,..."
-- hist.cnt counts the lines of each archived month, hist.top is the newest
-- end (t + p) of any archived line (a line newer than that is never compared
-- with the archive), hist.cov the coverage of my own reads (at most
-- COVER_MAX segments "from,to,reads[,m]" joined by "/"), hist.warned the
-- month of the last 「明細快清掉」 notice. Strings are parsed only when a page
-- shows that month, on export, or when a late line has to be compared; never
-- at login or logout. 0.16.37 reads only log / money and ignores hist.

local _, ns = ...
local str = ns.str

local GB = {}
ns.GuildBank = GB

GB.GROUP = "GB"
GB.FORMAT = "1"
GB.MAX_WIRE = 20          -- entries in one shared record
GB.MAX_NAME = 48          -- bytes of a name
GB.MAX_VALUE = 1600       -- bytes of a wire value; longer is refused before parsing
GB.MAX_READ = 200         -- log lines read from the game at most
GB.KEEP_MIN, GB.KEEP_DAYS, GB.KEEP_MAX = 200, 90, 1000
GB.SLACK = 600            -- seconds of clock and rounding slack when matching
GB.HOUR, GB.DAY = 3600, 86400
GB.TABS = 8               -- MAX_GUILDBANK_TABS when the client has none
GB.READ_DELAY = 0.2
GB.OPEN_READ_DELAY = 1.0  -- the first money read after opening (a 0 then waits for the money event)
GB.GUILD_BANKER = 10      -- Enum.PlayerInteractionType.GuildBanker (Forever docs)
-- GF-018-E: the longer history.
GB.ARCHIVE_MAX = 40000    -- archived lines at most (whole oldest months go first; no age limit)
GB.COVER_MAX = 50         -- coverage segments kept
GB.WARN_RATIO = 0.9       -- warn when the archive is this full
GB.CACHE_MONTHS = 3       -- parsed months kept in memory
GB.CHECK_DELAY = 20       -- seconds after login: the monthly check (purge, notice)
GB.NOTIFY = "bank_money"  -- the 業務通知 switch

-- The game's kinds (Blizzard_GuildBankUI money log) and our letters.
GB.LETTER = { deposit = "d", withdraw = "w", repair = "r", withdrawForTab = "t", buyTab = "b",
    depositSummary = "s", buyRename = "n", refundRename = "f" }
GB.KIND_NAME = { d = "存入", w = "領出", r = "修裝", t = "買分頁領出", b = "買分頁", s = "公會獎勵", n = "公會改名",
    f = "改名退款", o = "其他" }
GB.INCOME = { d = true, s = true, f = true }
GB.SPEND = { w = true, r = true, t = true, b = true, n = true }
GB.ICON = {
    d = "Interface\\Icons\\INV_Misc_Coin_01", s = "Interface\\Icons\\INV_Misc_Coin_02", f = "Interface\\Icons\\INV_Misc_Coin_02",
    w = "Interface\\Icons\\INV_Misc_Coin_03", t = "Interface\\Icons\\INV_Misc_Bag_10", b = "Interface\\Icons\\INV_Misc_Bag_10",
    r = "Interface\\Icons\\Trade_BlackSmithing", n = "Interface\\Icons\\INV_Misc_Note_01", o = "Interface\\Icons\\INV_Misc_QuestionMark",
}

GB.TEXT = {
    none = ns.NO_GUILD_TEXT.guildBank,
    loading = "公會資料還在載入，稍等一下",
    never = "還沒有人打開過公會銀行", neverHint = "有人在遊戲裡打開公會銀行後，這裡就會顯示存款與收支",
    noapi = "這個遊戲版本讀不到公會銀行的存款", unread = "公會銀行的存款讀不到（遊戲沒有回答）",
    logNone = "還沒有收支紀錄", logUnread = "收支紀錄讀不到（遊戲沒有回答）",
    logEmpty = "公會銀行沒有給出收支紀錄：可能是權限不夠看收支，或銀行還沒有金幣進出",
}

local stats = { opens = 0, moneyReads = 0, logReads = 0, lines = 0, added = 0, matched = 0, published = 0,
    received = 0, refused = 0, combat = 0, queries = 0, noapi = 0,
    archived = 0, archMatched = 0, lateDropped = 0, purged = 0, badArchive = 0, parsed = 0, warned = 0,
    named = 0, collapsed = 0, cleaned = 0, nameRetries = 0 } -- GF-051-A
GB.stats = stats
GB.version = 0
GB.open = false

local function S() return ns.Share end
local function bump()
    GB.version = GB.version + 1
    if ns.GuildThanks then ns.GuildThanks.dirty() end -- GF-049-A: 感謝名單
    if GB.onChanged then GB.onChanged() end
end

---------------------------------------------------------------------------
-- Saved data: GreenFangToolkitDB.guildBank.guilds[<realm|guild>]
--   money, moneyAt   the balance I last read and when (server time)
--   logRead          "1" / "?" / "0" (read / unread / the game gave none) on my last read
--   log              { { k, t, p, a (copper), n (name) }, ... } newest first
---------------------------------------------------------------------------

local function guildData()
    local db = ns.db
    if not db or ns.guildState() ~= "guild" then return nil end
    if type(db.guildBank) ~= "table" then db.guildBank = { v = 1 } end
    local root = db.guildBank
    if type(root.guilds) ~= "table" then root.guilds = {} end
    local guild = str((ns.call(GetGuildInfo, "player")))
    if guild == "" then return nil end
    local key = ns.guildKey(ns.realm(), guild)
    local g = root.guilds[key]
    if type(g) ~= "table" then g = {}; root.guilds[key] = g end
    if type(g.log) ~= "table" then g.log = {} end
    return g
end
GB.guildData = guildData

---------------------------------------------------------------------------
-- Pure helpers (offline tests)
---------------------------------------------------------------------------

local function plainNum(v)
    if type(v) ~= "number" or ns.isSecret(v) or v ~= v then return nil end
    return v
end

-- years, months, days, hours ago, seen at now -> t, p.
function GB.whenOf(now, y, m, d, h)
    y, m, d, h = plainNum(y) or 0, plainNum(m) or 0, plainNum(d) or 0, plainNum(h) or 0
    if y < 0 or m < 0 or d < 0 or h < 0 then return nil end
    local ago = ((y * 365 + m * 30 + d) * 24 + h) * GB.HOUR
    local half = GB.HOUR / 2
    local p = half + m * 2 * GB.DAY + y * GB.DAY
    return math.floor(now - ago - half), math.floor(p)
end

-- How exact a time is, in words.
function GB.precisionText(p)
    p = tonumber(p) or 0
    if p <= GB.HOUR then return "準到小時" end
    if p <= 3 * GB.DAY then return "準到天" end
    return "大約"
end

-- "約 3 小時前" / "約 2 天前" / "不到 1 小時前".
function GB.agoText(t, now)
    local s = (tonumber(now) or 0) - (tonumber(t) or 0)
    if s < GB.HOUR then return "不到 1 小時前" end
    if s < GB.DAY then return string.format("約 %d 小時前", math.floor(s / GB.HOUR)) end
    return string.format("約 %d 天前", math.floor(s / GB.DAY))
end

local function cleanName(n)
    n = ns.cleanText(n, GB.MAX_NAME):gsub("[,/;]", "")
    return n
end
GB.cleanName = cleanName -- GF-049-A

local function sig(e) return e.k .. "|" .. e.a .. "|" .. ns.keyName(e.n) end
-- GF-051-A: kind and amount only. The name may come late: the first read of
-- a line can give no name (not loaded yet) and a later one the name, so a
-- line without a name may be the same line as one with a name.
local function kaSig(e) return e.k .. "|" .. e.a end
local function sameName(x, y) return ns.keyName(x.n) == ns.keyName(y.n) end
-- One of them has no name (and they are not both nameless).
local function nameLate(x, y) return (x.n == "") ~= (y.n == "") end
local function overlaps(x, y) return math.abs(x.t - y.t) <= x.p + y.p + GB.SLACK end
GB.overlaps = overlaps

local function validEntry(e)
    return type(e) == "table" and type(e.k) == "string" and GB.KIND_NAME[e.k] ~= nil
        and type(e.t) == "number" and type(e.p) == "number" and e.p >= 0
        and type(e.a) == "number" and e.a >= 0 and type(e.n) == "string"
end

-- Narrow kept entry e with a new sighting n of the same line.
local function refine(e, n)
    local lo = math.max(e.t - e.p, n.t - n.p)
    local hi = math.min(e.t + e.p, n.t + n.p)
    if lo <= hi then
        e.t, e.p = math.floor((lo + hi) / 2), math.max(60, math.floor((hi - lo) / 2))
    elseif n.p < e.p then
        e.t, e.p = n.t, n.p
    end
end

-- Keep the newest KEEP_MIN and everything of the last KEEP_DAYS days (at most KEEP_MAX).
-- GF-018-E: onRemove(list) gets what goes (oldest last), to be archived.
function GB.trim(log, now, onRemove)
    table.sort(log, function(x, y) if x.t ~= y.t then return x.t > y.t end return sig(x) < sig(y) end)
    local cut = now - GB.KEEP_DAYS * GB.DAY
    local removed
    for i = #log, 1, -1 do
        if i > GB.KEEP_MAX or (i > GB.KEEP_MIN and log[i].t < cut) then
            local e = table.remove(log, i)
            if onRemove then removed = removed or {}; removed[#removed + 1] = e end
        end
    end
    if removed and onRemove then onRemove(removed) end
    return log
end

-- Merge a read (a list of entries) into log. Returns added, matched.
-- GF-018-E: with g (the guild's saved data), a line that matches nothing in
-- log is compared with the archived month(s) around its time (matched there:
-- not added again); a line of a month whose detail is already gone (only its
-- totals left) is not added; what the trim drops is archived. shared: the
-- lines came from a member's record (kept as o = 1 for 來源 in exports).
--
-- GF-051-A: a line and a kept line of the same kind and amount also match
-- when one of them has no name (the name came late); first every line looks
-- for one with the same name, then the rest for one without (or with) a
-- name. A kept line without a name that matches gets the name. Two lines with
-- two different names never match. A member's record is their merged log,
-- not one read: an older version keeps a nameless copy next to the named line
-- and shares both, so its nameless copies go first (GB.collapse).
function GB.merge(log, incoming, now, g, shared)
    local byKA = {}
    for _, e in ipairs(log) do
        local s = kaSig(e)
        byKA[s] = byKA[s] or {}
        table.insert(byKA[s], e)
    end
    local list = {}
    for _, n in ipairs(incoming or {}) do if validEntry(n) then list[#list + 1] = n end end
    if shared then list = GB.collapse(list) end
    table.sort(list, function(x, y) return x.t > y.t end)
    local used, added, matched = {}, 0, 0
    local function find(n, fits)
        local best, bestD
        for _, e in ipairs(byKA[kaSig(n)] or {}) do
            if not used[e] and fits(e, n) then
                local d = math.abs(e.t - n.t)
                if d <= e.p + n.p + GB.SLACK and (not best or d < bestD) then best, bestD = e, d end
            end
        end
        return best
    end
    local rest = {}
    for _, n in ipairs(list) do
        local best = find(n, sameName)
        if best then
            used[best] = true
            refine(best, n)
            matched = matched + 1
        else
            rest[#rest + 1] = n
        end
    end
    for _, n in ipairs(rest) do
        local s = kaSig(n)
        local best = find(n, nameLate)
        if best then
            used[best] = true
            refine(best, n)
            if best.n == "" then best.n = n.n; stats.named = stats.named + 1 end
            matched = matched + 1
        elseif g and GB.archiveMatch(g, n, used) then
            matched = matched + 1
            stats.archMatched = stats.archMatched + 1
        elseif g and GB.frozen(g, GB.monthOf(n.t)) then
            stats.lateDropped = stats.lateDropped + 1
        else
            local e = { k = n.k, t = n.t, p = n.p, a = n.a, n = n.n }
            if shared then e.o = 1 end
            log[#log + 1] = e
            byKA[s] = byKA[s] or {}
            table.insert(byKA[s], e)
            used[e] = true
            added = added + 1
        end
    end
    GB.trim(log, now, g and function(list) GB.archiveLines(g, list, now) end or nil)
    return added, matched
end

-- GF-051-A: in a merged log (mine before 0.16.65, or a member's record), a
-- line without a name next to a line with a name, of the same kind and
-- amount, whose times overlap, is the same line read twice (the name came
-- late); the nameless copy goes, the named line keeps both windows (refine).
-- One to one, the closest times first; two nameless copies need two named
-- lines. skip(e): leave e alone (neither goes nor takes a copy). Returns the
-- list without the copies (a new table, same order) and the copies gone.
function GB.collapse(list, skip)
    local named, index = {}, {}
    for i, e in ipairs(list) do
        index[e] = i
        if e.n ~= "" and not (skip and skip(e)) then
            local s = kaSig(e)
            named[s] = named[s] or {}
            table.insert(named[s], e)
        end
    end
    local cand = {}
    for i, e in ipairs(list) do
        if e.n == "" and not (skip and skip(e)) then
            for _, x in ipairs(named[kaSig(e)] or {}) do
                if overlaps(e, x) then cand[#cand + 1] = { e = e, x = x, d = math.abs(e.t - x.t), i = i, j = index[x] } end
            end
        end
    end
    if #cand == 0 then return list, {} end
    table.sort(cand, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.i ~= b.i then return a.i < b.i end
        return a.j < b.j
    end)
    local gone, took = {}, {}
    local removed = {}
    for _, c in ipairs(cand) do
        if not gone[c.e] and not took[c.x] then
            gone[c.e], took[c.x] = true, true
            refine(c.x, c.e)
            removed[#removed + 1] = c.e
        end
    end
    local out = {}
    for _, e in ipairs(list) do if not gone[e] then out[#out + 1] = e end end
    stats.collapsed = stats.collapsed + #removed
    return out, removed
end

---------------------------------------------------------------------------
-- Wire value
---------------------------------------------------------------------------

function GB.encode(d)
    if type(d) ~= "table" or not plainNum(d.money) or d.money < 0 then return nil end
    local b36 = S().b36
    local parts = {}
    for i, e in ipairs(d.log or {}) do
        if i > GB.MAX_WIRE then break end
        if validEntry(e) then
            parts[#parts + 1] = e.k .. "," .. b36(math.floor(e.t)) .. "," .. b36(math.floor(e.p)) .. ","
                .. b36(math.floor(e.a)) .. "," .. cleanName(e.n)
        end
    end
    local v = GB.FORMAT .. ";" .. b36(math.floor(d.money)) .. ";" .. (d.logRead == "1" and "1" or "?") .. ";"
        .. table.concat(parts, "/")
    while #v > GB.MAX_VALUE and #parts > 0 do
        table.remove(parts)
        v = GB.FORMAT .. ";" .. b36(math.floor(d.money)) .. ";" .. (d.logRead == "1" and "1" or "?") .. ";"
            .. table.concat(parts, "/")
    end
    return v
end

-- nil for anything malformed (Share then neither stores nor relays it).
function GB.decode(_, v)
    if type(v) ~= "string" or #v > GB.MAX_VALUE then return nil end
    local m, logRead, body = v:match("^1;([0-9a-z]+);([1%?]);(.*)$")
    local unb36 = S().unb36
    local money = m and unb36(m)
    if not money then return nil end
    local d = { money = money, logRead = logRead, log = {} }
    if body ~= "" then
        local now = S().serverNow()
        for item in (body .. "/"):gmatch("([^/]*)/") do
            if #d.log >= GB.MAX_WIRE then return nil end
            local k, t, p, a, n = item:match("^(%a),([0-9a-z]+),([0-9a-z]+),([0-9a-z]+),([^,;/]*)$")
            t, p, a = t and unb36(t), p and unb36(p), a and unb36(a)
            if not k or not GB.KIND_NAME[k] or not t or not p or not a then return nil end
            if t < S().EPOCH or t > now + S().FUTURE then return nil end
            if p > 400 * GB.DAY then return nil end
            if n ~= cleanName(n) then return nil end
            d.log[#d.log + 1] = { k = k, t = t, p = p, a = a, n = n }
        end
    end
    return d
end

---------------------------------------------------------------------------
-- GF-018-E: months (local time), the archive, monthly totals, coverage
---------------------------------------------------------------------------

-- Days since 1970-01-01 of a calendar date (pure arithmetic; no time(table)).
local function daysFromCivil(y, m, d)
    y = m <= 2 and y - 1 or y
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end
GB.daysFromCivil = daysFromCivil

local function clock(t)
    if type(date) ~= "function" then return nil end
    local okDate, d = pcall(date, "*t", math.floor(t))
    if okDate and type(d) == "table" and d.year and d.month and d.day then return d end
    return nil
end

-- Seconds the local clock is ahead of UTC at time t (0 without date()).
local function tzOffset(t)
    local d = clock(t)
    if not d then return 0 end
    return daysFromCivil(d.year, d.month, d.day) * GB.DAY + (d.hour or 0) * 3600 + (d.min or 0) * 60 + (d.sec or 0) - math.floor(t)
end

-- "YYYY-MM" of the local month a time falls in.
function GB.monthOf(t)
    t = math.floor(tonumber(t) or 0)
    local days = math.floor((t + tzOffset(t)) / GB.DAY)
    -- civil from days (UTC arithmetic on the shifted time)
    local z = days + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local m = mp < 10 and mp + 3 or mp - 9
    local y = yoe + era * 400 + (m <= 2 and 1 or 0)
    return string.format("%04d-%02d", y, m)
end

local function ym(M)
    local y, m = tostring(M):match("^(%d%d%d%d)%-(%d%d)$")
    return tonumber(y), tonumber(m)
end
function GB.validMonth(M) local y, m = ym(M); return y ~= nil and m >= 1 and m <= 12 end
function GB.nextMonth(M) local y, m = ym(M); if m == 12 then y, m = y + 1, 1 else m = m + 1 end return string.format("%04d-%02d", y, m) end
function GB.prevMonth(M) local y, m = ym(M); if m == 1 then y, m = y - 1, 12 else m = m - 1 end return string.format("%04d-%02d", y, m) end
-- Server time where the local month starts.
function GB.monthStart(M)
    local y, m = ym(M)
    local base = daysFromCivil(y, m, 1) * GB.DAY
    return base - tzOffset(base)
end
function GB.monthText(M) local y, m = ym(M); return y and string.format("%d 年 %d 月", y, m) or tostring(M) end

local function histOf(g, create)
    if type(g) ~= "table" then return nil end
    local h = g.hist
    if type(h) ~= "table" then
        if not create then return nil end
        h = { v = 1 }
        g.hist = h
    end
    if type(h.arch) ~= "table" then h.arch = {} end
    if type(h.cnt) ~= "table" then h.cnt = {} end
    if type(h.mon) ~= "table" then h.mon = {} end
    return h
end
GB.histOf = histOf

-- One line as in the GB wire value (the same b36 numbers and name cleaning).
function GB.encodeLine(e)
    local b36 = S().b36
    return e.k .. "," .. b36(math.floor(e.t)) .. "," .. b36(math.floor(e.p)) .. "," .. b36(math.floor(e.a)) .. "," .. cleanName(e.n)
end

-- A month's archive string -> lines (src "a"), or nil when any item is broken.
function GB.parseLines(s)
    if type(s) ~= "string" then return nil end
    local out = {}
    if s == "" then return out end
    local unb36 = S().unb36
    for item in (s .. "/"):gmatch("([^/]*)/") do
        local k, t, p, a, n = item:match("^(%a),([0-9a-z]+),([0-9a-z]+),([0-9a-z]+),([^,;/]*)$")
        t, p, a = t and unb36(t), p and unb36(p), a and unb36(a)
        if not k or not GB.KIND_NAME[k] or not t or not p or not a then return nil end
        out[#out + 1] = { k = k, t = t, p = p, a = a, n = n, src = "a" }
    end
    return out
end

-- Parsed months, a few kept (each checked against the saved string).
local cache, cacheOrder = {}, {}
GB.badMonths = {}
function GB.monthLines(g, M)
    local h = histOf(g)
    local s = h and h.arch[M]
    if type(s) ~= "string" then return {}, false end
    local c = cache[M]
    if c and c.s == s then return c.list, false end
    local list = GB.parseLines(s)
    stats.parsed = stats.parsed + 1
    if not list then
        if not GB.badMonths[M] then stats.badArchive = stats.badArchive + 1 end
        GB.badMonths[M] = true
        return {}, true
    end
    cache[M] = { s = s, list = list }
    for i = #cacheOrder, 1, -1 do if cacheOrder[i] == M then table.remove(cacheOrder, i) end end
    cacheOrder[#cacheOrder + 1] = M
    while #cacheOrder > GB.CACHE_MONTHS do cache[table.remove(cacheOrder, 1)] = nil end
    return list, false
end
function GB.cachedMonths() return #cacheOrder end
function GB.resetCache() cache, cacheOrder = {}, {} end

-- Only its totals are left (the detail is gone).
function GB.frozen(g, M)
    local h = histOf(g)
    return h ~= nil and type(h.mon[M]) == "string"
end

-- A late line (from a member, older than my recent log keeps) against the
-- archived month(s) its time window touches. used: one to one within a merge.
function GB.archiveMatch(g, n, used)
    local h = histOf(g)
    if not h or not h.top or next(h.arch) == nil then return false end
    if n.t - n.p - GB.SLACK > h.top then return false end
    local s = kaSig(n) -- GF-051-A: a nameless line or one whose name came late matches too
    local M = GB.monthOf(n.t - n.p - GB.SLACK)
    local last = GB.monthOf(n.t + n.p + GB.SLACK)
    for _ = 1, 15 do
        if h.arch[M] then
            for _, e in ipairs((GB.monthLines(g, M))) do
                if not used[e] and kaSig(e) == s and (sameName(e, n) or nameLate(e, n)) and overlaps(e, n) then
                    used[e] = true
                    return true
                end
            end
        end
        if M == last then break end
        M = GB.nextMonth(M)
    end
    return false
end

-- What the trim dropped goes into its month's string (detail of a month that
-- has only totals left is not kept again: it was counted when they were made).
function GB.archiveLines(g, list, now)
    local h = histOf(g, true)
    local byMonth = {}
    for _, e in ipairs(list) do
        if validEntry(e) then
            local M = GB.monthOf(e.t)
            if type(h.mon[M]) == "string" then
                stats.lateDropped = stats.lateDropped + 1
            else
                byMonth[M] = byMonth[M] or {}
                table.insert(byMonth[M], GB.encodeLine(e))
                h.top = math.max(tonumber(h.top) or 0, e.t + e.p)
            end
        end
    end
    local total = 0
    for M, items in pairs(byMonth) do
        local old = h.arch[M]
        h.arch[M] = (type(old) == "string" and old ~= "") and (old .. "/" .. table.concat(items, "/")) or table.concat(items, "/")
        h.cnt[M] = (tonumber(h.cnt[M]) or 0) + #items
        stats.archived = stats.archived + #items
    end
    for _, n in pairs(h.cnt) do total = total + (tonumber(n) or 0) end
    -- Over the line limit: the oldest months go a little later (not inside
    -- this read or a member's record arriving, maybe at login).
    if total > GB.ARCHIVE_MAX then ns.coalesce("guildbank-purge", 5, function() GB.purge() end) end
end

function GB.archiveCount(g)
    local h = histOf(g)
    local n, months = 0, 0
    if not h then return 0, 0 end
    for _, c in pairs(h.cnt) do n = n + (tonumber(c) or 0); months = months + 1 end
    return n, months
end

-- GF-051-A: the copies already kept (before 0.16.65 a line read first without
-- its name and later with it was kept twice). Over the recent log and the
-- archived months together (a copy and its line may sit on both sides of the
-- trim). A month that has only its totals left is not touched: they were made
-- with the copies in, and which part of a total was a copy cannot be told.
-- The copies gone are kept in g.dedup (BACKUP_MAX lines, the archive item
-- encoding with the layer in front) so GB.restoreDedup can put them back.
-- Once per DEDUP_V (force: again); running it again changes nothing.
GB.DEDUP_V = 1
GB.BACKUP_MAX = 2000
function GB.cleanup(g, force)
    if type(g) ~= "table" or type(g.log) ~= "table" then return 0 end
    local dd = type(g.dedup) == "table" and g.dedup or nil
    if dd and dd.off then return 0 end
    if not force and dd and dd.v == GB.DEDUP_V then return 0 end
    local h = histOf(g)
    local all, monthOfLine = {}, {}
    for _, e in ipairs(g.log) do if validEntry(e) then all[#all + 1] = e end end
    local months = {}
    if h then
        for M, s in pairs(h.arch) do
            if GB.validMonth(M) and type(s) == "string" and not GB.frozen(g, M) then
                local list = GB.parseLines(s)
                if list then
                    months[M] = list
                    for _, e in ipairs(list) do all[#all + 1] = e; monthOfLine[e] = M end
                end
            end
        end
    end
    local frozenMonth = {}
    local function skip(e)
        if monthOfLine[e] then return false end
        local M = GB.monthOf(e.t)
        if frozenMonth[M] == nil then frozenMonth[M] = GB.frozen(g, M) end
        return frozenMonth[M]
    end
    table.sort(all, function(x, y) if x.t ~= y.t then return x.t > y.t end return sig(x) < sig(y) end)
    local _, removed = GB.collapse(all, skip)
    g.dedup = dd or {}
    g.dedup.v = GB.DEDUP_V
    if #removed == 0 then return 0 end
    local gone = {}
    for _, e in ipairs(removed) do gone[e] = true end
    local keep = {}
    for _, e in ipairs(g.log) do if not gone[e] then keep[#keep + 1] = e end end
    for i = #g.log, 1, -1 do g.log[i] = nil end
    for i, e in ipairs(keep) do g.log[i] = e end
    -- Archived months: written again (their named lines may be narrower too).
    for M, list in pairs(months) do
        local items = {}
        for _, e in ipairs(list) do if not gone[e] then items[#items + 1] = GB.encodeLine(e) end end
        local v = table.concat(items, "/")
        if v ~= h.arch[M] then h.arch[M] = v; cache[M] = nil end
        h.cnt[M] = #items
    end
    -- The backup: "l:" a recent line, "a:" an archived one.
    local back = {}
    if type(g.dedup.lines) == "string" and g.dedup.lines ~= "" then
        for item in (g.dedup.lines .. "/"):gmatch("([^/]*)/") do back[#back + 1] = item end
    end
    for _, e in ipairs(removed) do
        if #back >= GB.BACKUP_MAX then break end
        back[#back + 1] = (monthOfLine[e] and "a:" or "l:") .. GB.encodeLine(e)
    end
    g.dedup.lines = table.concat(back, "/")
    g.dedup.n = (tonumber(g.dedup.n) or 0) + #removed
    g.dedup.at = math.floor(S().serverNow())
    stats.cleaned = stats.cleaned + #removed
    bump()
    return #removed
end

-- Put the copies GB.cleanup took away back (as they were) and never clean
-- again on this computer (g.dedup.off). Returns how many came back.
function GB.restoreDedup(g)
    g = g or guildData()
    if type(g) ~= "table" or type(g.dedup) ~= "table" then return 0 end
    local n = 0
    local h = histOf(g, true)
    local s = g.dedup.lines
    if type(s) == "string" and s ~= "" then
        for item in (s .. "/"):gmatch("([^/]*)/") do
            local layer, rest = item:match("^([la]):(.*)$")
            local e = rest and (GB.parseLines(rest) or {})[1]
            if e then
                e.src = nil
                local M = GB.monthOf(e.t)
                if layer == "a" and not GB.frozen(g, M) then
                    h.arch[M] = (type(h.arch[M]) == "string" and h.arch[M] ~= "") and (h.arch[M] .. "/" .. rest) or rest
                    h.cnt[M] = (tonumber(h.cnt[M]) or 0) + 1
                    cache[M] = nil
                    n = n + 1
                elseif layer == "l" then
                    g.log[#g.log + 1] = e
                    n = n + 1
                end
            end
        end
    end
    table.sort(g.log, function(x, y) if x.t ~= y.t then return x.t > y.t end return sig(x) < sig(y) end)
    g.dedup.lines, g.dedup.off = "", true
    if n > 0 then bump() end
    return n
end

-- Totals: guild = { [letter] = { c, s } }, names = { [name] = { [letter] = { c, s } } }.
-- depositSummary (and lines without a name) go to the guild only; every
-- kind on its own (a repair is not also a withdrawal); which kinds are in
-- or out is GB.INCOME / GB.SPEND, read when shown.
GB.KIND_ORDER = { "d", "s", "w", "r", "t", "b", "n", "f", "o" }
local function addKind(map, k, a, c)
    local x = map[k]
    if not x then x = { c = 0, s = 0 }; map[k] = x end
    x.c, x.s = x.c + (c or 1), x.s + a
end
-- GF-051-A: buying a tab is two lines in the game's log, 「提領 … 購買一格公會
-- 銀行欄頁」 (withdrawForTab, t) and 「花費 … 購買一格公會銀行欄頁」 (buyTab,
-- b), for one 100 g (the owner's balance, 2026-12-25). Both stay listed; the
-- money goes once. A t and a b of the same amount whose times overlap (names
-- the same, or one of them nameless) are one purchase; one to one, the
-- closest first. A purchase whose other line is no longer in the game's log
-- (pushed out of the last 25) is a single line and counts once anyway.
-- Returns { c, s, names = { [name] = { c, s } } } (names: both lines of the
-- name, as GB.totalsOf keys them).
function GB.tabPairs(rows)
    local ts, bs = {}, {}
    for _, e in ipairs(rows or {}) do
        if not e.gap and not e.total then
            if e.k == "t" then ts[#ts + 1] = e elseif e.k == "b" then bs[#bs + 1] = e end
        end
    end
    local out = { c = 0, s = 0, names = {} }
    if #ts == 0 or #bs == 0 then return out end
    local cand = {}
    for i, x in ipairs(ts) do
        for j, y in ipairs(bs) do
            if x.a == y.a and (sameName(x, y) or nameLate(x, y)) and overlaps(x, y) then
                cand[#cand + 1] = { x = x, y = y, d = math.abs(x.t - y.t), i = i, j = j }
            end
        end
    end
    table.sort(cand, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.i ~= b.i then return a.i < b.i end
        return a.j < b.j
    end)
    local usedT, usedB = {}, {}
    for _, c in ipairs(cand) do
        if not usedT[c.x] and not usedB[c.y] then
            usedT[c.x], usedB[c.y] = true, true
            out.c, out.s = out.c + 1, out.s + c.x.a
            if c.x.n ~= "" and c.x.n == c.y.n then
                local m = out.names[c.x.n] or { c = 0, s = 0 }
                out.names[c.x.n] = m
                m.c, m.s = m.c + 1, m.s + c.x.a
            end
        end
    end
    return out
end

-- GF-051-A: pair = the tab purchases found in the lines (GB.tabPairs; on
-- totalsOf's result: .pair). Without it (a month with only its totals left:
-- t and b are kept as two kinds, the lines are gone) every b is taken as the
-- other line of a t: the lesser of the two sums is counted once.
function GB.totalsOf(rows)
    local out = { guild = {}, names = {} }
    for _, e in ipairs(rows or {}) do
        if not e.gap and not e.total then
            addKind(out.guild, e.k, e.a)
            if e.n ~= "" and e.k ~= "s" then
                out.names[e.n] = out.names[e.n] or {}
                addKind(out.names[e.n], e.k, e.a)
            end
        end
    end
    local p = GB.tabPairs(rows)
    out.pair = { guild = { c = p.c, s = p.s }, names = p.names }
    return out
end
-- The pair of one name of totalsOf's result (none: { c = 0, s = 0 }); nil without pairs (totals only).
function GB.pairOf(tot, name)
    if not tot or not tot.pair then return nil end
    if name == nil then return tot.pair.guild end
    return tot.pair.names[name] or { c = 0, s = 0 }
end
function GB.flows(kinds, pair)
    local inc, out = 0, 0
    for k, x in pairs(kinds or {}) do
        if GB.INCOME[k] then inc = inc + x.s elseif GB.SPEND[k] then out = out + x.s end
    end
    local t, b = kinds and kinds.t, kinds and kinds.b
    if t and b and GB.SPEND.t and GB.SPEND.b then
        local twice = pair and pair.s or math.min(t.s, b.s)
        out = out - math.min(twice, t.s, b.s)
    end
    return inc, out
end

local function kindsText(map)
    local b36 = S().b36
    local out = {}
    for _, k in ipairs(GB.KIND_ORDER) do
        local x = map[k]
        if x then out[#out + 1] = k .. b36(x.c) .. ":" .. b36(x.s) end
    end
    return table.concat(out, ",")
end
local function readKinds(fields, from)
    local unb36 = S().unb36
    local map = {}
    for i = from, #fields do
        local k, c, s = fields[i]:match("^(%a)([0-9a-z]+):([0-9a-z]+)$")
        c, s = c and unb36(c), s and unb36(s)
        if not k or not GB.KIND_NAME[k] or not c or not s then return nil end
        map[k] = { c = c, s = s }
    end
    return map
end
local function split(s, sep)
    local out = {}
    for x in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = x end
    return out
end

function GB.encodeTotals(tot, days)
    local b36 = S().b36
    local names = {}
    for n in pairs(tot.names) do names[#names + 1] = n end
    table.sort(names)
    local entries = {}
    for _, n in ipairs(names) do entries[#entries + 1] = cleanName(n) .. "," .. kindsText(tot.names[n]) end
    return "1;" .. b36(math.max(0, math.floor(days or 0))) .. ";" .. kindsText(tot.guild) .. ";" .. table.concat(entries, "/")
end
function GB.decodeTotals(s)
    if type(s) ~= "string" then return nil end
    local d, gk, body = s:match("^1;([0-9a-z]+);([^;]*);(.*)$")
    local days = d and S().unb36(d)
    if not days then return nil end
    local guild = gk == "" and {} or readKinds(split(gk, ","), 1)
    if not guild then return nil end
    local out = { days = days, guild = guild, names = {} }
    if body ~= "" then
        for _, item in ipairs(split(body, "/")) do
            local f = split(item, ",")
            local kinds = #f >= 2 and readKinds(f, 2)
            if not kinds or f[1] == "" then return nil end
            out.names[f[1]] = kinds
        end
    end
    return out
end

-- Coverage of my own reads: { { f, t, r, m }, ... } oldest first.
local covCache = {}
function GB.coverage(g)
    local h = histOf(g)
    local s = h and h.cov
    if type(s) ~= "string" or s == "" then return {} end
    if covCache.s == s then return covCache.list end
    local unb36 = S().unb36
    local list = {}
    for _, item in ipairs(split(s, "/")) do
        local f, t, r, m = item:match("^([0-9a-z]+),([0-9a-z]+),([0-9a-z]+)(,?m?)$")
        f, t, r = f and unb36(f), t and unb36(t), r and unb36(r)
        if f and t and r and f < t then list[#list + 1] = { f = f, t = t, r = r, m = m == ",m" or nil } end
    end
    table.sort(list, function(x, y) return x.f < y.f end)
    covCache = { s = s, list = list }
    return list
end
local function encodeCoverage(list)
    local b36 = S().b36
    local out = {}
    for _, x in ipairs(list) do out[#out + 1] = b36(x.f) .. "," .. b36(x.t) .. "," .. b36(x.r) .. (x.m and ",m" or "") end
    return table.concat(out, "/")
end
-- One read covers [from, to]; overlapping or touching segments join; past
-- COVER_MAX the two oldest join and are marked m (lossy: may hide a gap).
function GB.addCoverage(g, from, to)
    from, to = math.floor(tonumber(from) or 0), math.floor(tonumber(to) or 0)
    if from >= to then return end
    local h = histOf(g, true)
    local list = {}
    for _, x in ipairs(GB.coverage(g)) do list[#list + 1] = { f = x.f, t = x.t, r = x.r, m = x.m } end
    list[#list + 1] = { f = from, t = to, r = 1 }
    table.sort(list, function(x, y) return x.f < y.f end)
    local out = {}
    for _, x in ipairs(list) do
        local last = out[#out]
        if last and x.f <= last.t + GB.SLACK then
            last.t = math.max(last.t, x.t)
            last.r = last.r + x.r
            last.m = last.m or x.m
        else
            out[#out + 1] = x
        end
    end
    while #out > GB.COVER_MAX do
        local a, b = out[1], table.remove(out, 2)
        a.t, a.r, a.m = math.max(a.t, b.t), a.r + b.r, true
    end
    h.cov = encodeCoverage(out)
end

-- Days of [from, to) my reads covered (rounded).
function GB.coveredDays(g, from, to)
    local s = 0
    for _, x in ipairs(GB.coverage(g)) do
        local lo, hi = math.max(from, x.f), math.min(to, x.t)
        if hi > lo then s = s + hi - lo end
    end
    return math.floor(s / GB.DAY + 0.5)
end

-- Gaps between my reads inside [from, to): { { f, t }, ... } newest first.
function GB.gaps(g, from, to)
    local list = GB.coverage(g)
    local out = {}
    for i = #list - 1, 1, -1 do
        local a, b = list[i], list[i + 1]
        if b.f > a.t and b.f > from and a.t < to then out[#out + 1] = { f = a.t, t = b.f } end
    end
    return out
end

-- Every line of a month: recent ones in it and the archived ones, newest first.
function GB.monthRows(g, M)
    local out = {}
    if not g or not GB.validMonth(M) then return out, false end
    local ms, me = GB.monthStart(M), GB.monthStart(GB.nextMonth(M))
    for _, e in ipairs(g.log or {}) do if e.t >= ms and e.t < me then out[#out + 1] = e end end
    local arch, bad = GB.monthLines(g, M)
    for _, e in ipairs(arch) do out[#out + 1] = e end
    table.sort(out, function(x, y) if x.t ~= y.t then return x.t > y.t end return sig(x) < sig(y) end)
    return out, bad
end

-- A month's totals: { guild, names, days, frozen, income, spend, net, n }.
function GB.monthTotals(g, M)
    local h = histOf(g)
    local out
    if h and type(h.mon[M]) == "string" then
        out = GB.decodeTotals(h.mon[M])
        if not out then
            if not GB.badMonths[M] then stats.badArchive = stats.badArchive + 1 end
            GB.badMonths[M] = true
            out = { guild = {}, names = {}, days = 0, bad = true }
        end
        out.frozen = true
    else
        local rows = GB.monthRows(g, M)
        out = GB.totalsOf(rows)
        out.days = GB.coveredDays(g, GB.monthStart(M), GB.monthStart(GB.nextMonth(M)))
        out.frozen = false
    end
    out.income, out.spend = GB.flows(out.guild, GB.pairOf(out))
    out.net = out.income - out.spend
    local n = 0
    for _, x in pairs(out.guild) do n = n + x.c end
    out.n = n
    return out
end

-- Detail of month M goes: its totals first (detail + recent lines of it),
-- then the string. A broken string goes without totals (said in diag).
function GB.freeze(g, M)
    local h = histOf(g, true)
    if type(h.mon[M]) ~= "string" then
        local rows, bad = GB.monthRows(g, M)
        if not bad then
            h.mon[M] = GB.encodeTotals(GB.totalsOf(rows),
                GB.coveredDays(g, GB.monthStart(M), GB.monthStart(GB.nextMonth(M))))
        end
    end
    h.arch[M], h.cnt[M] = nil, nil
    cache[M] = nil
    stats.purged = stats.purged + 1
end

-- Past ARCHIVE_MAX lines the oldest whole months go (totals first). However
-- old, a month stays while the archive has room. A bad month key just goes.
function GB.purge(g)
    g = g or guildData()
    local h = histOf(g)
    if not h then return 0 end
    local months = {}
    for M in pairs(h.arch) do months[#months + 1] = M end
    table.sort(months)
    local n = 0
    for _, M in ipairs(months) do
        if not GB.validMonth(M) then h.arch[M], h.cnt[M] = nil, nil; n = n + 1 end
    end
    local total = GB.archiveCount(g)
    for _, M in ipairs(months) do
        if total <= GB.ARCHIVE_MAX then break end
        if h.arch[M] then
            total = total - (tonumber(h.cnt[M]) or 0)
            GB.freeze(g, M)
            n = n + 1
        end
    end
    if n > 0 then bump() end
    return n
end

-- The archive is WARN_RATIO full: the oldest months, as many as it takes to
-- get under that again, go first. { months = { "YYYY-MM", ... }, n = lines } or nil.
function GB.warnInfo(g)
    local h = histOf(g)
    if not h then return nil end
    local months = {}
    for M in pairs(h.arch) do months[#months + 1] = M end
    table.sort(months)
    local pick, n = {}, 0
    local total = GB.archiveCount(g)
    local left = total
    for _, M in ipairs(months) do
        local c = tonumber(h.cnt[M]) or 0
        if GB.validMonth(M) and left >= GB.ARCHIVE_MAX * GB.WARN_RATIO then
            pick[#pick + 1] = M
            n = n + c
            left = left - c
        end
    end
    if #pick == 0 then return nil end
    return { months = pick, n = n }
end

-- 40000 lines → 「4 萬筆」, otherwise 「12,345 筆」.
function GB.countText(n)
    if n >= 10000 and n % 10000 == 0 then return math.floor(n / 10000) .. " 萬筆" end
    local s = tostring(n)
    while true do
        local t, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        s = t
        if k == 0 then return s .. " 筆" end
    end
end

-- A notice holds 120 bytes (Notify.TEXT_MAX): a range of months in one year
-- is 「2025 年 10～11 月」; when it would be longer it becomes 「2024 年 12 月起」.
GB.WARN_TEXT = "公會銀行收支快滿 %s：%s的明細會先變成每月合計，要留請先匯出。"
function GB.warnText(info)
    if not info then return nil end
    local first, last = info.months[1], info.months[#info.months]
    local when = GB.monthText(first)
    if first ~= last then
        local y1, m1 = ym(first)
        local y2, m2 = ym(last)
        when = y1 == y2 and string.format("%d 年 %d～%d 月", y1, m1, m2) or (GB.monthText(first) .. "～" .. GB.monthText(last))
    end
    local full = GB.countText(GB.ARCHIVE_MAX)
    local text = string.format(GB.WARN_TEXT, full, when)
    local max = (ns.Notify and ns.Notify.TEXT_MAX) or 120
    if #text > max then text = string.format(GB.WARN_TEXT, full, GB.monthText(first) .. "起") end
    return text
end

-- Once a month (the first login that finds the archive WARN_RATIO full): one
-- notice. It also purges past ARCHIVE_MAX (normally done 5 s after archiving).
-- Nothing near the cap: nothing said.
local checkTries = 0
function GB.monthlyCheck()
    local st = ns.guildState()
    if st == "loading" and checkTries < 5 then
        checkTries = checkTries + 1
        ns.after(30, GB.monthlyCheck)
        return "wait"
    end
    local g = guildData()
    if g then GB.cleanup(g) end -- GF-051-A: the copies kept before (once)
    if not g or not histOf(g) then return "none" end
    local now = math.floor(S().serverNow())
    GB.purge(g)
    local info = GB.warnInfo(g)
    if not info then return "nothing" end
    local h = histOf(g)
    local M = GB.monthOf(now)
    if h.warned == M then return "already" end
    h.warned = M
    stats.warned = stats.warned + 1
    if ns.Notify then
        ns.Notify.push({ module = GB.NOTIFY, key = "purge|" .. M, text = GB.warnText(info),
            target = { page = "guildbank", tab = "guildbank", id = M }, ttl = 30 * GB.DAY }) -- GF-063-A: its own page (was page "bank")
    end
    bump()
    return "warned"
end

-- Months that have anything: archived, totals, or in the recent log; newest first.
function GB.months(g)
    local set = {}
    local h = histOf(g)
    if h then
        for M in pairs(h.arch) do if GB.validMonth(M) then set[M] = true end end
        for M in pairs(h.mon) do if GB.validMonth(M) then set[M] = true end end
    end
    local lo, hi
    for _, e in ipairs(g and g.log or {}) do
        if not lo or e.t < lo then lo = e.t end
        if not hi or e.t > hi then hi = e.t end
    end
    if lo then
        local M, last = GB.monthOf(lo), GB.monthOf(hi)
        for _ = 1, 40 do set[M] = true; if M >= last then break end; M = GB.nextMonth(M) end
    end
    local out = {}
    for M in pairs(set) do out[#out + 1] = M end
    table.sort(out, function(a, b) return a > b end)
    return out
end

-- Rows of a month that has only its totals: one per name and kind, then the
-- guild's own (公會獎勵, lines without a name); their sum is the guild's.
function GB.totalRows(tot, M)
    local out = {}
    local t = GB.monthStart(M)
    local named = {}
    local names = {}
    for n in pairs(tot.names) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
        for _, k in ipairs(GB.KIND_ORDER) do
            local x = tot.names[n][k]
            if x then
                out[#out + 1] = { total = true, k = k, n = n, a = x.s, c = x.c, t = t, p = 0 }
                named[k] = named[k] or { c = 0, s = 0 }
                named[k].c, named[k].s = named[k].c + x.c, named[k].s + x.s
            end
        end
    end
    for _, k in ipairs(GB.KIND_ORDER) do
        local x, y = tot.guild[k], named[k]
        if x and (x.c - (y and y.c or 0) > 0 or x.s - (y and y.s or 0) > 0) then
            out[#out + 1] = { total = true, k = k, n = "", a = x.s - (y and y.s or 0), c = x.c - (y and y.c or 0), t = t, p = 0 }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Reading the open guild bank
---------------------------------------------------------------------------

local function maxTabs()
    local n = plainNum(rawget(_G, "MAX_GUILDBANK_TABS"))
    return n or GB.TABS
end

local function haveApi() return type(GetGuildBankMoney) == "function" end

local moneyEvent = false -- GUILDBANK_UPDATE_MONEY came during this visit

-- Read the balance. Returns "ok", "unread", "noapi", "combat", "closed", "wait".
function GB.readMoney(fromEvent)
    if not GB.open then return "closed" end
    if ns.inCombat() then GB.pending = true; stats.combat = stats.combat + 1; return "combat" end
    if not haveApi() then stats.noapi = stats.noapi + 1; GB.lastMoney = "noapi"; return "noapi" end
    if fromEvent then moneyEvent = true end
    local ok, v = pcall(GetGuildBankMoney)
    v = ok and plainNum(v) or nil
    if not v or v < 0 then GB.lastMoney = "unread"; bump(); return "unread" end
    -- A 0 right after opening may be "not arrived yet": only taken after the money event.
    if v == 0 and not moneyEvent then GB.lastMoney = "wait"; return "wait" end
    local g = guildData()
    if not g then return "unread" end
    g.money, g.moneyAt = v, math.floor(S().serverNow())
    GB.lastMoney = "ok"
    stats.moneyReads = stats.moneyReads + 1
    GB.publish()
    bump()
    return "ok"
end

-- Ask for the money log once per visit (the game answers with GUILDBANKLOG_UPDATE).
local queried = false
function GB.query()
    if queried or not GB.open or ns.inCombat() then return false end
    if type(QueryGuildBankLog) ~= "function" then return false end
    queried = true
    stats.queries = stats.queries + 1
    pcall(QueryGuildBankLog, maxTabs() + 1)
    return true
end

-- GF-051-A: a line read without a name (the name not loaded yet) is read
-- again once, NAME_RETRY s later, while the bank is still open: at most
-- NAME_RETRY_MAX times a visit, no new log request, no polling.
GB.NAME_RETRY, GB.NAME_RETRY_MAX = 3, 1
local nameRetries = 0

-- Read the money log. Returns "ok", "empty", "unread", "noapi", "combat", "closed".
function GB.readLog()
    if not GB.open then return "closed" end
    if ns.inCombat() then GB.pending = true; stats.combat = stats.combat + 1; return "combat" end
    if type(GetNumGuildBankMoneyTransactions) ~= "function" or type(GetGuildBankMoneyTransaction) ~= "function" then
        GB.lastLog = "noapi"
        return "noapi"
    end
    local g = guildData()
    if not g then return "unread" end
    local ok, n = pcall(GetNumGuildBankMoneyTransactions)
    n = ok and plainNum(n) or nil
    if not n or n < 0 then GB.lastLog = "unread"; g.logRead = "?"; bump(); return "unread" end
    local now = math.floor(S().serverNow())
    local read = {}
    local nameless = false
    for i = 1, math.min(n, GB.MAX_READ) do
        local r = { pcall(GetGuildBankMoneyTransaction, i) }
        if r[1] then
            local kind, name, amount = r[2], r[3], plainNum(r[4])
            local letter = type(kind) == "string" and not ns.isSecret(kind) and (GB.LETTER[kind] or "o") or nil
            local t, p = GB.whenOf(now, r[5], r[6], r[7], r[8])
            local nm = (type(name) == "string" and not ns.isSecret(name)) and cleanName(name) or ""
            if letter and t and amount and amount >= 0 then
                read[#read + 1] = { k = letter, t = t, p = p, a = math.floor(amount), n = nm }
                if nm == "" and letter ~= "s" then nameless = true end -- 公會獎勵 has no name
            end
        end
    end
    stats.logReads = stats.logReads + 1
    stats.lines = stats.lines + #read
    local added, matched = GB.merge(g.log, read, now, g)
    stats.added, stats.matched = stats.added + added, stats.matched + matched
    -- GF-018-E: what this read covers: from the oldest line it gave to now.
    local oldest
    for _, e in ipairs(read) do if not oldest or e.t < oldest.t then oldest = e end end
    if oldest then GB.addCoverage(g, oldest.t + oldest.p, now) end
    if nameless and nameRetries < GB.NAME_RETRY_MAX then
        nameRetries = nameRetries + 1
        stats.nameRetries = stats.nameRetries + 1
        ns.coalesce("guildbank-names", GB.NAME_RETRY, function() if GB.open then GB.readLog() end end)
    end
    g.logRead = n == 0 and "0" or "1"
    g.logAt = now
    GB.lastLog = n == 0 and "empty" or "ok"
    GB.publish()
    bump()
    return GB.lastLog
end

---------------------------------------------------------------------------
-- Publishing my read, receiving the others'
---------------------------------------------------------------------------

-- My value now (only once I have read the balance), or nil.
function GB.ownValue()
    local g = guildData()
    if not g or not g.money then return nil end
    return GB.encode({ money = g.money, logRead = g.logRead == "1" and "1" or "?", log = g.log })
end

function GB.publish()
    local v = GB.ownValue()
    if not v or not S().store() then return "none" end
    local r = S().ownRecord(GB.GROUP, v)
    if r == "stored" or r == "same" then stats.published = stats.published + 1 end
    return r
end

-- A guild member's record that may be shown: decoded, from the roster (or me).
local function fromMember(a)
    if a == S().selfAuthor() then return true, nil end
    local m = S().memberFor(a)
    return m ~= nil, m
end

-- Merge a member's shared log into mine (once per value).
local mergedH = {}
function GB.absorb(a)
    if a == nil or a == S().selfAuthor() then return false end
    local rec = S().get(a, GB.GROUP)
    if not rec or mergedH[a] == rec.h then return false end
    local isMember = fromMember(a)
    local d = isMember and S().decoded(a, GB.GROUP)
    if not d then stats.refused = stats.refused + 1; return false end
    mergedH[a] = rec.h
    local g = guildData()
    if not g then return false end
    stats.received = stats.received + 1
    local added, matched = GB.merge(g.log, d.log, math.floor(S().serverNow()), g, true)
    stats.added, stats.matched = stats.added + added, stats.matched + matched
    return true
end
function GB.resetMerged() mergedH = {} end

-- The newest balance among me and the roster's members:
-- { money, at, by (short name), own, logRead } or nil when nobody has seen it.
function GB.best()
    local best
    local g = guildData()
    if g and g.money and g.moneyAt then
        best = { money = g.money, at = g.moneyAt, own = true, logRead = g.logRead }
    end
    local s = S().store()
    if s then
        local me = S().selfAuthor()
        for a, groups in pairs(s.rec) do
            local rec = groups[GB.GROUP]
            if rec and a ~= me and (not best or rec.t > best.at) then
                local isMember, m = fromMember(a)
                local d = isMember and S().decoded(a, GB.GROUP)
                if d then best = { money = d.money, at = rec.t, own = false, by = ns.shortName(m and m.name), logRead = d.logRead } end
            end
        end
    end
    if best and best.own then best.by = ns.shortName(str(ns.Data.player().name)) end
    return best
end

-- What the page shows: state ("none" / "loading" / "noapi" /
-- "never" / "ok"), the best balance, the log.
function GB.status()
    local st = ns.guildState()
    if st ~= "guild" then return { state = st == "loading" and "loading" or "none" } end
    local g = guildData()
    local best = GB.best()
    local out = { best = best, log = g and g.log or {}, logRead = g and g.logRead }
    if best then out.state = "ok"
    elseif not haveApi() then out.state = "noapi"
    elseif GB.lastMoney == "unread" then out.state = "unread"
    else out.state = "never" end
    return out
end

-- Totals over the last days: income, spend, net, covered days (nil = enough),
-- and whether there is any log at all.
function GB.summary(log, days, now)
    local cut = now - days * GB.DAY
    local inc, out, oldest = 0, 0, nil
    local tabs
    for _, e in ipairs(log or {}) do
        if not oldest or e.t < oldest then oldest = e.t end
        if e.t >= cut then
            if GB.INCOME[e.k] then inc = inc + e.a elseif GB.SPEND[e.k] then out = out + e.a end
            if e.k == "t" or e.k == "b" then tabs = tabs or {}; tabs[#tabs + 1] = e end
        end
    end
    -- GF-051-A: a tab bought is two lines, counted once.
    if tabs and GB.SPEND.t and GB.SPEND.b then out = out - GB.tabPairs(tabs).s end
    local covered
    if oldest and now - oldest < days * GB.DAY then covered = math.floor((now - oldest) / GB.DAY) end
    return { income = inc, spend = out, net = inc - out, covered = covered, any = oldest ~= nil }
end

-- Filtered rows: kind "all" / "in" / "out", a name search. Cached by key.
-- GF-018-E: month nil / "recent" = the recent log (as before); "YYYY-MM" =
-- that month's lines (recent and archived), or its totals rows when only
-- they are left. Between two of my reads that do not touch, a gap row
-- { gap = true, f, t, some } (some: lines are known inside it). Returns the
-- rows and how many are real lines (gap rows not counted).
local rowCache = {}
GB.GAP_TEXT = "%s～%s 這段期間沒人打開公會銀行，可能有漏"
GB.GAP_SOME_TEXT = "%s～%s 這段期間只讀到部分紀錄，可能有漏"
function GB.rows(kind, search, month)
    local st = GB.status()
    if month == "recent" then month = nil end
    local key = tostring(GB.version) .. "|" .. tostring(kind) .. "|" .. str(search) .. "|" .. tostring(month)
    if rowCache.key == key then return rowCache.rows, rowCache.n end
    local q = ns.keyName(str(search):gsub("^%s+", ""):gsub("%s+$", ""))
    local g = st.state ~= "none" and st.state ~= "other" and st.state ~= "loading" and guildData() or nil
    local base, from, to, frozen
    if month and g then
        if GB.frozen(g, month) then
            frozen = true
            base = GB.totalRows(GB.monthTotals(g, month), month)
        else
            base = GB.monthRows(g, month)
        end
        from, to = GB.monthStart(month), GB.monthStart(GB.nextMonth(month))
    else
        base = st.log or {}
        local lo = base[#base]
        from, to = lo and lo.t or 0, math.huge
    end
    local out = {}
    for _, e in ipairs(base) do
        local pass = kind == "in" and GB.INCOME[e.k] or kind == "out" and GB.SPEND[e.k] or (kind ~= "in" and kind ~= "out")
        if pass and (q == "" or ns.keyName(e.n):find(q, 1, true)) then out[#out + 1] = e end
    end
    local n = #out
    if g and not frozen and #base > 0 then
        local gaps = GB.gaps(g, from, to)
        if #gaps > 0 then
            local withGaps, gi = {}, 1
            for _, gp in ipairs(gaps) do
                -- inside: its whole window (a read's own oldest line ends where its segment starts)
                for _, e in ipairs(base) do if e.t - e.p > gp.f and e.t + e.p < gp.t then gp.some = true; break end end
            end
            for _, e in ipairs(out) do
                while gaps[gi] and e.t < gaps[gi].t do
                    local gp = gaps[gi]
                    withGaps[#withGaps + 1] = { gap = true, f = gp.f, t = gp.t, some = gp.some, k = "o", n = "", a = 0, p = 0 }
                    gi = gi + 1
                end
                withGaps[#withGaps + 1] = e
            end
            out = withGaps
        end
    end
    rowCache = { key = key, rows = out, n = n }
    return out, n
end
function GB.invalidate() rowCache = {} end

function GB.gapText(row)
    local function md(t) local okD, s = pcall(date, "%m/%d", t); return okD and s or "" end
    return string.format(row.some and GB.GAP_SOME_TEXT or GB.GAP_TEXT, md(row.f), md(row.t))
end

-- The page's warning (the same sentence as the notice), or nil.
function GB.warning()
    local g = (ns.guildState() == "guild") and guildData() or nil
    return g and GB.warnText(GB.warnInfo(g)) or nil
end

-- 同步與診斷: where this history is kept (one plain line).
GB.STORE_TEXT = {
    none = "公會銀行收支存在這台電腦，並和會友互相傳遞；這台電腦沒有 GF Sync，可用公會銀行頁的「匯出」自己保存。",
    sync = "公會銀行收支存在這台電腦，並和會友互相傳遞；目前還不會上傳到網站，可用公會銀行頁的「匯出」自己保存。",
    -- GF-059-A: a guild without the website and no GF Sync here.
    plain = "公會銀行收支存在這台電腦，並和會友互相傳遞；可用公會銀行頁的「匯出」自己保存。",
}
function GB.storageText()
    local W = ns.WebOrders
    local sig = W and W.gfSyncSignal and W.gfSyncSignal()
    if sig and sig.state == "seen" then return GB.STORE_TEXT.sync end
    return (ns.Sync and ns.Sync.siteGuild and ns.Sync.siteGuild()) and GB.STORE_TEXT.none or GB.STORE_TEXT.plain
end

function GB.diagText()
    local st = GB.status()
    local best = st.best
    local head
    if st.state == "ok" then
        head = string.format("存款 %d 銅，%s由%s看到", best.money, GB.agoText(best.at, S().serverNow()), best.own and "自己" or "會友")
    else
        head = (GB.TEXT[st.state] or st.state)
    end
    local line = string.format("%s｜本機收支 %d 筆｜開銀行 %d 次、讀存款 %d、讀紀錄 %d（%d 行，新增 %d、相符 %d）｜分享 %d、收到 %d、拒收 %d%s",
        head, #(st.log or {}), stats.opens, stats.moneyReads, stats.logReads, stats.lines, stats.added, stats.matched,
        stats.published, stats.received, stats.refused, haveApi() and "" or "｜讀不到存款函式")
    -- GF-051-A: names that came late, copies merged.
    local gd = st.state ~= "none" and st.state ~= "loading" and guildData() or nil
    local dd = gd and type(gd.dedup) == "table" and gd.dedup or nil
    line = line .. string.format("｜補上名字 %d、重讀名字 %d 次、併掉沒名字的重複 %d 筆%s", stats.named, stats.nameRetries,
        stats.collapsed, dd and dd.n and dd.n > 0 and string.format("（舊紀錄清掉 %d 筆，留有備份）", dd.n) or "")
    -- GF-018-E: the archive.
    local g = st.state ~= "none" and st.state ~= "other" and st.state ~= "loading" and guildData() or nil
    local h = histOf(g)
    if h then
        local n, months = GB.archiveCount(g)
        local frozen = 0
        for _ in pairs(h.mon) do frozen = frozen + 1 end
        local bad = 0
        for _ in pairs(GB.badMonths) do bad = bad + 1 end
        line = line .. string.format("｜封存明細 %d 筆（%d 個月）、只剩合計 %d 個月、讀到的區段 %d 段｜封存相符 %d、已只剩合計略過 %d、清掉 %d 個月%s",
            n, months, frozen, #GB.coverage(g), stats.archMatched, stats.lateDropped, stats.purged,
            bad > 0 and string.format("｜壞掉的月份 %d 個（略過）", bad) or "")
    end
    return line
end

---------------------------------------------------------------------------
-- Events. Always: the open / close events. Only while open: money, log and
-- the end of combat.
---------------------------------------------------------------------------

GB.ALWAYS = { "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED" }
GB.WHILE_OPEN = { "GUILDBANK_UPDATE_MONEY", "GUILDBANKLOG_UPDATE", "PLAYER_REGEN_ENABLED" }

local events = CreateFrame("Frame")
GB.events = events
for _, e in ipairs(GB.ALWAYS) do pcall(events.RegisterEvent, events, e) end

local function readSoon(what, delay)
    ns.coalesce("guildbank-" .. what, delay or GB.READ_DELAY, function()
        if what == "money" then GB.readMoney(false) else GB.readLog() end
    end)
end

function GB.setOpen(on)
    if on == GB.open then return end
    GB.open = on
    if ns.GuildStock then ns.GuildStock.setOpen(on) end -- GF-045-A: the item tabs
    if on then
        stats.opens = stats.opens + 1
        queried, moneyEvent, GB.pending, nameRetries = false, false, false, 0
        for _, e in ipairs(GB.WHILE_OPEN) do pcall(events.RegisterEvent, events, e) end
        if ns.inCombat() then GB.pending = true; stats.combat = stats.combat + 1; return end
        readSoon("money", GB.OPEN_READ_DELAY)
        GB.query()
    else
        for _, e in ipairs(GB.WHILE_OPEN) do pcall(events.UnregisterEvent, events, e) end
        GB.pending = false
    end
end

-- GF-018-E: the monthly check, a while after login (never during loading).
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        ns.after(GB.CHECK_DELAY, GB.monthlyCheck)
        return
    end
    if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if plainNum(arg1) ~= GB.GUILD_BANKER then return end
        GB.setOpen(event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    elseif event == "GUILDBANKFRAME_OPENED" then GB.setOpen(true)
    elseif event == "GUILDBANKFRAME_CLOSED" then GB.setOpen(false)
    elseif not GB.open then return
    elseif event == "GUILDBANK_UPDATE_MONEY" then
        moneyEvent = true
        readSoon("money")
    elseif event == "GUILDBANKLOG_UPDATE" then readSoon("log")
    elseif event == "PLAYER_REGEN_ENABLED" and GB.pending then
        GB.pending = false
        readSoon("money")
        if not GB.query() then readSoon("log") end
    end
end)

---------------------------------------------------------------------------
-- The share group. local = true: GF Sync does not upload it.
---------------------------------------------------------------------------

ns.Share.registerGroup({
    name = "GUILD_BANK_MONEY",
    ["local"] = true,
    match = function(g) return g == GB.GROUP end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = GB.decode,
})

-- Only a change of someone's GB record (its value or time) merges and redraws.
local gbSig = {}
ns.Share.onUpdate(function(a)
    if a == nil then return end
    local rec = S().get(a, GB.GROUP)
    local sigNow = rec and (tostring(rec.h) .. "|" .. tostring(rec.t)) or false
    local old = gbSig[a]
    if old == nil then old = false end
    if old == sigNow then return end
    gbSig[a] = sigNow
    if rec and a ~= S().selfAuthor() then GB.absorb(a) end
    bump()
end)
function GB.resetSignatures() gbSig = {} end
