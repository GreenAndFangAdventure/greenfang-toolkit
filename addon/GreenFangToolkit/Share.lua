-- Share (GF-001-D10, D-014): automatic in-game sharing and relaying of guild
-- members' data. Design: docs/research/share-design-d014.md.
--
-- Every piece of data is a record keyed by (author, group):
--   B  level and class            P  profession skill points
--   Z  location (only while the author shares it)
--   R<skillLineID>  learned recipe IDs of one profession (phase 2 reads them)
-- A record carries t, the author's GetServerTime() when they observed the
-- value, and h, a hash of the value. Anyone may relay a record; the original
-- author and t never change. Newest t wins; same h with a newer t only moves
-- t forward (a confirmation, no data needed). Tombstones (h = "x") exist only
-- for "R<id>": a profession was given up (D-015: no privacy withdrawals).
--
-- Wire (prefix GFTKS, GUILD only, <= 250 bytes): "S1~<type>~..."
--   I~a~n~g.t.h~...          index of one author's records (n items in all)
--   Q~qid~count~digest~b<buckets>  who holds what? (asked after login)
--   C~qid~part~parts~[k<buckets>~]a.d.m~  catalog: one digest per author
--                            (one replier); with k only the listed buckets
--   A~a~a~...                please send these authors' indexes
--   G~a.g.t~...              please send these records
--   V~a~g~t~h~value          a value that fits in one message
--   B~a~g~t~h~parts / D~a~g~t~part~chunk   a longer value
--   X~a~R<id>~t              a profession was given up
--   K~to~a.g~a.g~...         "I am answering <to> with these records" (D12)
--
-- GF-001-D12 (EVAL-1000-members §3.2): GUILD carries only short messages
-- (I/Q/C summaries, A/G requests, K claims and the author's own changes).
-- Data sent to answer somebody (V/B/D/X replies to G, and pushes of newer
-- copies after their I or V) goes by WHISPER to that member only, if they
-- marked their requests with the field "w2" (0.9.2+). Older clients get
-- GUILD replies as before. A short GUILD claim K goes out right before the
-- whisper, so other holders drop the same reply (design: whisper-replies.md).
-- Numbers are base 36. a is the author's GUID without "Player-".
--
-- D-015: installing the toolkit means sharing; there is no switch. The old
-- GFTK messages (Comm.lua) are still sent and read; received ones become
-- B/P/Z records here.

local _, ns = ...
local str = ns.str
local unpack = unpack or table.unpack

local Share = {}
ns.Share = Share

Share.PREFIX = "GFTKS"
Share.VERSION = "S1"
Share.MAX_BYTES = 250
-- GF-FIX-A (review 中-2): 600 let a forged record sit ten minutes ahead of the
-- author's own. Every t is the author's GetServerTime() (one clock for the
-- whole realm), so two minutes is plenty.
Share.FUTURE = 120                -- seconds a t may be ahead of our server time
Share.EPOCH = 1700000000          -- 2023-11; anything older is a broken clock
Share.ALLOWANCE = 8               -- messages we may send in a burst
Share.REFILL = 0.9                -- messages per second
Share.STALE = 300                 -- queued data older than this is dropped
-- GF-FIX-A (review 中-1): GUILD indexes, catalog parts and claims sent as
-- replies to someone else's request are dropped after this long in the
-- queue, and at most this many wait at once; with that many GUILD non-data
-- items waiting a catalog request (Q) is left to the others. Our own data,
-- our own index and our own requests are never dropped or capped.
Share.CONTROL_STALE = 120
Share.MAX_GUILD_CONTROL = 120
Share.BUSY_CONTROL = 60
Share.SESSION_PRUNE = 60          -- seconds between clean-ups of the session tables
Share.HEAL_DELAY = 2              -- GF-FIX-A: re-publish my own data this long after a forgery
Share.ZONE_BYTES = 64             -- GF-FIX-A (review 中-3): longest zone / subzone kept
Share.RESEND = 60                 -- a record goes out at most once a minute
Share.PART_TIMEOUT = 60
Share.TOMB_KEEP = 60 * 86400
Share.GONE_KEEP = 14 * 86400      -- author missing from the roster this long
Share.LOGIN_DELAY = 20
Share.ZONE_EVERY = 300
Share.CHANGE_DELAY = 30
-- GF-001-D25 (owner 2026-11-30: 「下單跟做變動，感覺要一段時間才會更新」): an
-- own change made by hand (刊登, 交易條件, 申領, 核准, 備註, 保管人名單, 職責,
-- 天賦) goes out QUICK_DELAY after it instead of CHANGE_DELAY; clicks within
-- that second are one message. The same group goes again no sooner than
-- QUICK_GAP after its last quick send, so a run of changes is at most one
-- send of that record every QUICK_GAP seconds (the client allows 10 messages
-- a prefix, then 1 a second; our queue keeps to 8, then 0.9 a second).
-- What the game changes by itself (bags, recipe lists, skill points, the
-- supply snapshot) keeps CHANGE_DELAY: it can change often and is long.
Share.QUICK_DELAY = 1
Share.QUICK_GAP = 5
-- Per-login catch-up and storage scale with the roster (GF-001-D14,
-- EVAL-1000 §3.1 and §3.4); these are the minimums.
Share.MAX_INDEX_ASKS = 60         -- or 0.6 per roster member
Share.MAX_RECORD_ASKS = 120       -- or 2 per roster member
Share.MAX_RECORDS = 2000          -- or 10 per roster member
Share.ASK_EVERY = 10              -- seconds between rounds of requests
Share.ASK_A_PER_ROUND = 2         -- A messages (15 authors each) per round
Share.ASK_G_PER_ROUND = 6         -- G messages (8 records each) per round
Share.MARK = "w2"                 -- "send my data by WHISPER" (requests and indexes, D12)
Share.CAPABLE_KEEP = 600          -- a w2 mark is trusted this long
Share.TARGET_FRESH = 120          -- only whisper someone heard from this recently
Share.MAX_QUEUE = 300             -- queued replies beyond this are dropped
Share.MAX_PER_TARGET = 60         -- queued whispers per member
-- GF-001-D28: was 30. On this realm the "No player named" line comes about
-- 110 s after the whisper (GF-020-B §2), too late to be matched, so the next
-- way of writing the name was never tried and the line showed in chat.
Share.GONE_HIDE = 150             -- seconds a "player not found" may follow our whisper
-- GF-001-D28 (GF-020-B 丙, D-025): one-to-one whispers (Share and the
-- ledgers together) go at most WHISPER_PER_MIN in any minute; when the
-- server says too fast, or a whisper fails, whispers wait WHISPER_PAUSE.
-- GUILD messages are not held by this. To undo: a large WHISPER_PER_MIN
-- and WHISPER_PAUSE = 0.
Share.WHISPER_PER_MIN = 15
Share.WHISPER_PAUSE = 60
-- GF-001-D28 (review): a whisper whose send failed (not too fast: that one
-- simply waits) stays queued and is tried again after the pause; after this
-- many failed tries it is dropped.
Share.WHISPER_TRIES = 3
-- GF-001-D16: this realm writes names 「名字 姓氏」 (no realm). A whisper goes
-- to the name the server itself put on that member's last message; when the
-- server answers "No player named", the next way of writing it is tried
-- (the roster name, the part before the space), and only then GUILD.
Share.BAD_FORM_KEEP = 600         -- a name form the server did not know is not used again this long
-- GF-001-D16: a record asked for by G (with the WHISPER mark) that has not
-- come after this long is asked again once without the mark (the reply then
-- comes on GUILD). If no whispered data came at all this session, every later
-- request goes without the mark: whispers do not reach this character.
Share.WHISPER_WAIT = 40
-- Catalog buckets (GF-001-D14, EVAL-1000 §3.3): authors are split into 64
-- buckets by a hash of their id. A 0.10 Q carries every bucket's digest
-- (3 characters each, 192 in all); a 0.10 replier answers only the buckets
-- that differ. 1,000 members: about 16 authors, 3 messages per bucket.
Share.BUCKETS = 64
Share.BUCKET_WIDTH = 3

Share.rand = function(a, b) return a + math.random() * (b - a) end -- tests replace it

local stats = { sent = 0, received = 0, throttled = 0, dropped = 0, relayed = 0, whispered = 0, evicted = 0,
    cancelled = 0, healed = 0,
    -- GF-001-D16 (同步與診斷): records taken by kind, whispered data that came
    -- in, "No player named" answers to our whispers, records asked again.
    inRecipe = 0, inStock = 0, inOther = 0, whisperIn = 0, notFound = 0, reasked = 0, outStock = 0,
    -- GF-001-D17 (同步與診斷): 調貨看板 listing records (L) of mine sent, of
    -- others taken, and when one came last (server time; 0 = not this session).
    outList = 0, inList = 0, lastListAt = 0,
    -- GF-001-D25 (同步與診斷): when a message of ours last went (ns.now; 0 = not yet).
    lastSentAt = 0 } -- GF-FIX-A: replies dropped after someone else answered; own data re-published
Share.stats = stats

-- GF-001-D16: one received record, by kind (配方 R<n>, 黑箱庫存 KS*, other).
function Share.countIn(g)
    g = str(g)
    if g:match("^R%d+$") then stats.inRecipe = stats.inRecipe + 1
    elseif g:sub(1, 2) == "KS" then stats.inStock = stats.inStock + 1
    else stats.inOther = stats.inOther + 1 end
    if g == "L" then stats.inList = stats.inList + 1; stats.lastListAt = math.floor(Share.serverNow()) end -- GF-001-D17
end

---------------------------------------------------------------------------
-- Encoding (pure)
---------------------------------------------------------------------------

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

function Share.b36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local out = {}
    while n > 0 do
        local d = n % 36
        out[#out + 1] = DIGITS:sub(d + 1, d + 1)
        n = (n - d) / 36
    end
    return string.reverse(table.concat(out))
end

function Share.unb36(s)
    if type(s) ~= "string" or s == "" or s:find("[^0-9a-z]") then return nil end
    return tonumber(s, 36)
end

-- 24-bit polynomial hash of a string, base 36. Same everywhere.
local function hashNum(s)
    local h = #s % 16777213
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 16777213 end
    return h
end
function Share.hash(s) return Share.b36(hashNum(s)) end

-- Bucket (0 .. BUCKETS-1) of an author id.
function Share.bucketOf(a) return hashNum(a) % Share.BUCKETS end

-- Fixed-width hash for a bucket digest ("0000" for an empty bucket).
local function fixed(s)
    if s == "" then return string.rep("0", Share.BUCKET_WIDTH) end
    local v = Share.b36(hashNum(s) % (36 ^ Share.BUCKET_WIDTH))
    return string.rep("0", Share.BUCKET_WIDTH - #v) .. v
end

-- A set of buckets <-> a string of 2-character base-36 bucket numbers (a
-- 64-bit mask would not fit a Lua number exactly).
local function two(b) local v = Share.b36(b); return #v < 2 and ("0" .. v) or v end
function Share.maskOf(set)
    local list = {}
    for b in pairs(set) do list[#list + 1] = b end
    table.sort(list)
    for i, b in ipairs(list) do list[i] = two(b) end
    return table.concat(list)
end
function Share.inMask(mask, b)
    local want = two(b)
    for i = 1, #mask - 1, 2 do if mask:sub(i, i + 1) == want then return true end end
    return false
end

-- Escape separators and control bytes. Explicit byte tests: "%c" depends on
-- the C locale and can match bytes inside UTF-8 characters.
local SPECIAL = { [37] = true, [59] = true, [61] = true, [44] = true, [47] = true, [126] = true, [124] = true, [46] = true }
local function esc(v)
    return (str(v):gsub(".", function(c)
        local b = c:byte()
        if b < 32 or b == 127 or SPECIAL[b] then return string.format("%%%02X", b) end
        return c
    end))
end
local function unesc(v)
    return (v:gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end))
end

-- Sorted IDs: first as is, then differences; base 36, "." separated.
function Share.encodeIDs(ids)
    local list = {}
    for _, id in ipairs(ids or {}) do
        id = tonumber(id)
        if id and id > 0 then list[#list + 1] = math.floor(id) end
    end
    table.sort(list)
    local out, prev = {}, 0
    for _, id in ipairs(list) do
        if id ~= prev then out[#out + 1] = Share.b36(id - prev); prev = id end
    end
    return table.concat(out, ".")
end

function Share.decodeIDs(s)
    local ids, prev = {}, 0
    if s == "" then return ids end
    for part in (s .. "."):gmatch("([^%.]*)%.") do
        local d = Share.unb36(part)
        if not d or d == 0 then return nil end
        prev = prev + d
        ids[#ids + 1] = prev
    end
    return ids
end

-- GF-009 (v2.0 §11): record groups registered by other modules. A group is
-- one whole snapshot per author, relayed with the same rules as B/P/Z/R
-- (author and t never change; newest t wins). Clients that do not know a
-- group ignore it (validGroup). codec = { match = function(g) -> bool,
-- encode = function(g, d) -> string or nil, decode = function(g, v) -> value
-- or nil (nil: rejected, never stored or relayed), local = true when GF Sync
-- must not upload it }. Group names: letters and digits only.
Share.codecs = {}
function Share.registerGroup(codec)
    assert(type(codec) == "table" and type(codec.match) == "function"
        and type(codec.encode) == "function" and type(codec.decode) == "function", "group codec")
    Share.codecs[#Share.codecs + 1] = codec
    return codec
end
function Share.codecFor(g)
    if type(g) ~= "string" or g == "" or g:find("[^%w]") then return nil end
    if g == "B" or g == "P" or g == "Z" or g:match("^R%d+$") then return nil end
    for _, c in ipairs(Share.codecs) do
        if c.match(g) then return c end
    end
    return nil
end
-- GF-010 (v2.0 §5.2, §11): two more optional codec fields. tomb = true: the
-- author may withdraw the group (a tombstone, like a profession given up).
-- own = function(g) -> this character's value now, or nil when it is not
-- shared; read in Share.observeOwn (a withdrawable group whose own value is
-- nil gets a tombstone). Codecs with own() list their groups in ownGroups.
-- Groups GF Sync leaves out of member.share (registered with local = true).
function Share.isLocalGroup(g)
    local c = Share.codecFor(g)
    return c ~= nil and c["local"] == true
end

-- Value of a group <-> its wire string.
function Share.encodeValue(g, d)
    if g == "B" then
        if type(d.level) ~= "number" then return nil end
        return tostring(math.floor(d.level)) .. "." .. esc(d.classToken or "")
    elseif g == "P" then
        local list = {}
        for _, p in ipairs(d or {}) do
            if type(p.skillLineID) == "number" then list[#list + 1] = p end
        end
        -- Author's order (GetProfessions order) is kept; everyone relays the string as is.
        local out = {}
        for _, p in ipairs(list) do
            out[#out + 1] = string.format("%d,%d,%d", p.skillLineID, tonumber(p.rank) or 0, tonumber(p.max) or 0)
        end
        return table.concat(out, "/")
    elseif g == "Z" then
        if type(d) ~= "table" or str(d.zone) == "" then return nil end
        return esc(d.zone) .. "/" .. esc(d.subZone or "")
    elseif g:match("^R%d+$") then
        return Share.encodeIDs(d)
    end
    local codec = Share.codecFor(g) -- GF-009: groups other modules registered
    if codec then return codec.encode(g, d) end
    return nil
end

function Share.decodeValue(g, v)
    if type(v) ~= "string" then return nil end
    if g == "B" then
        local level, class = v:match("^(%d+)%.(.*)$")
        level = tonumber(level)
        if not level or level < 1 or level > 200 then return nil end
        class = unesc(class)
        -- GF-FIX-A (review 中-3): a class token is A-Z only (DRUID, DEATHKNIGHT).
        if #class > 16 or not class:match("^[A-Z]*$") then class = "" end
        return { level = level, classToken = class ~= "" and class or nil }
    elseif g == "P" then
        local list = {}
        if v == "" then return list end
        for item in (v .. "/"):gmatch("([^/]*)/") do
            local id, rank, max = item:match("^(%d+),(%d+),(%d+)$")
            if not id then return nil end
            list[#list + 1] = { skillLineID = tonumber(id), rank = tonumber(rank), max = tonumber(max) }
        end
        return list
    elseif g == "Z" then
        local zone, sub = v:match("^([^/]*)/([^/]*)$")
        if not zone or zone == "" then return nil end
        -- GF-FIX-A (review 中-3): shown on the roster and uploaded: no |T / |H /
        -- |c escapes, no control characters, at most Share.ZONE_BYTES bytes.
        zone, sub = ns.cleanText(unesc(zone), Share.ZONE_BYTES), ns.cleanText(unesc(sub), Share.ZONE_BYTES)
        if zone == "" then return nil end
        return { zone = zone, subZone = (sub ~= "" and sub ~= zone) and sub or nil }
    elseif g:match("^R%d+$") then
        return Share.decodeIDs(v)
    end
    local codec = Share.codecFor(g) -- GF-009
    if codec then
        local ok, value = pcall(codec.decode, g, v)
        if ok then return value end
    end
    return nil
end

local function validGroup(g)
    return g == "B" or g == "P" or g == "Z" or (type(g) == "string" and g:match("^R%d+$") ~= nil)
        or Share.codecFor(g) ~= nil -- GF-009
end

function Share.authorOf(guid)
    guid = str(guid)
    local a = guid:match("^Player%-(.+)$") or guid
    if a == "" or a:find("[~%.]") then return nil end
    return a
end
function Share.guidOf(a) return "Player-" .. a end

---------------------------------------------------------------------------
-- Clock
---------------------------------------------------------------------------

function Share.serverNow()
    local t = ns.num((ns.call(GetServerTime)))
    return t or ns.now()
end

---------------------------------------------------------------------------
-- Storage: GreenFangToolkitDB.share.guilds[<realm|guild>]
---------------------------------------------------------------------------

local function guildKey()
    -- Sync.player keeps the session's guild when the client briefly reports
    -- none (logout, /reload): the logout writes need the store (GF-001-D14).
    -- GF-FIX-A: Sync.guildKey reuses the last key while the guild is unchanged.
    return ns.Sync.guildKey()
end

-- GF-FIX-A: the per-guild tables, one list for every store() call.
local STORE_TABLES = { "rec", "tomb", "gone", "queued", "idsSent", "named" }

-- GF-001-D23: records kept under "|<guild>" while the realm was empty,
-- merged into the realm's store g (newer wins).
local mergeChecked
-- GF-FIX-H: set below (needs the caches declared further down).
local scrubStore
local checkedRec = setmetatable({}, { __mode = "k" })
function Share.mergeLost(g, old)
    scrubStore(old)
    for a, groups in pairs(type(old.rec) == "table" and old.rec or {}) do
        g.rec[a] = g.rec[a] or {}
        for gr, rec in pairs(groups) do
            local mine = g.rec[a][gr]
            if type(rec) == "table" and (not mine or (ns.num(rec.t) or 0) > (ns.num(mine.t) or 0)) then
                g.rec[a][gr] = rec
            end
        end
    end
    for a, groups in pairs(type(old.tomb) == "table" and old.tomb or {}) do
        g.tomb[a] = g.tomb[a] or {}
        for gr, t in pairs(groups) do
            if type(t) == "number" and t > (g.tomb[a][gr] or 0) then g.tomb[a][gr] = t end
        end
    end
    if Share.recount then Share.recount() end
end

local function store()
    local db = ns.db
    if not db then return nil end
    if type(db.share) ~= "table" then db.share = { v = 1 } end
    if type(db.share.guilds) ~= "table" then db.share.guilds = {} end
    if type(db.share.seenIDs) ~= "table" then db.share.seenIDs = {} end
    local key = guildKey()
    if not key then return nil end
    local g = db.share.guilds[key]
    if type(g) ~= "table" then g = {}; db.share.guilds[key] = g end
    -- queued/idsSent/named: what this client last wrote to the outbox (phase 4).
    for i = 1, #STORE_TABLES do
        local k = STORE_TABLES[i]
        if type(g[k]) ~= "table" then g[k] = {} end
    end
    -- GF-FIX-H: a damaged save is checked once per rec table (see scrubStore).
    if not checkedRec[g.rec] then
        checkedRec[g.rec] = true
        scrubStore(g)
    end
    -- GF-001-D23: while GetRealmName() gave "", 0.9.5/0.9.6 kept this guild's
    -- data under "|<guild>". Merge it in once the realm is known (newer wins).
    -- What was written to the outbox from it (queued/idsSent/named) is not
    -- merged: those members are simply written again.
    -- Checked once per store key: store() is called very often.
    if key ~= mergeChecked then
        mergeChecked = key
        local lost = "|" .. ns.str(ns.Sync.player().guild)
        if key ~= lost and type(db.share.guilds[lost]) == "table" then
            Share.mergeLost(g, db.share.guilds[lost])
            db.share.guilds[lost] = nil
        end
    end
    return g
end
Share.store = store

function Share.get(a, g)
    local s = store()
    return s and s.rec[a] and s.rec[a][g] or nil
end

function Share.records(a)
    local s = store()
    return s and s.rec[a] or nil
end

-- Newest tombstone covering group g of author a, or nil.
local function tombFor(s, a, g)
    local t = s.tomb[a]
    if not t then return nil end
    local best = t["*"]
    if t[g] and (not best or t[g] > best) then best = t[g] end
    return best
end

local function rosterSize()
    local snap = ns.Roster.current()
    return snap and (tonumber(snap.total) or #snap.members) or 0
end
function Share.maxRecords() return math.max(Share.MAX_RECORDS, rosterSize() * 10) end
function Share.maxIndexAsks() return math.max(Share.MAX_INDEX_ASKS, math.ceil(rosterSize() * 0.6)) end
function Share.maxRecordAsks() return math.max(Share.MAX_RECORD_ASKS, rosterSize() * 2) end

-- Record count, cached in memory (recounted after deletions). GF-001-D11.
local recordCount
local function countRecords(s)
    if recordCount then return recordCount end
    local n = 0
    for _, groups in pairs(s.rec) do for _ in pairs(groups) do n = n + 1 end end
    recordCount = n
    return n
end
-- After records were merged in (GF-001-D23): count again, rebuild indexes.
function Share.recount()
    recordCount = nil
    Share.version = (Share.version or 0) + 1
end

-- Digest of everything we know about author a: records and tombstones.
-- Cached per author; changed() and deletions clear it (GF-001-D14).
local digestCache = {}
function Share.digest(a)
    local c = digestCache[a]
    if c then return c.d, c.m end
    local d, m = Share.digestNow(a)
    digestCache[a] = { d = d, m = m }
    return d, m
end
-- GF-FIX-H: a damaged save (an author's records that are a string, one
-- record without t/h/v, a tombstone that is not a time, ...) is checked once
-- per rec table: the broken entries are dropped, everything else stays. What
-- is stored afterwards went through offer()/tombstone and is well formed.
local function dropBad(t, ok)
    if type(t) ~= "table" then return false end
    local dropped = false
    for a, inner in pairs(t) do
        if type(a) ~= "string" or type(inner) ~= "table" then
            t[a] = nil; dropped = true
        else
            for k, v in pairs(inner) do
                if type(k) ~= "string" or not ok(v) then inner[k] = nil; dropped = true end
            end
        end
    end
    return dropped
end
local function goodRec(r)
    return type(r) == "table" and type(r.t) == "number" and type(r.h) == "string" and type(r.v) == "string"
end
local function isNumber(v) return type(v) == "number" end
local function isTable(v) return type(v) == "table" end
scrubStore = function(g)
    local dropped = dropBad(g.rec, goodRec)
    dropped = dropBad(g.tomb, isNumber) or dropped
    dropBad(g.queued, isTable)
    dropBad(g.idsSent, isTable)
    if type(g.gone) == "table" then
        for a, at in pairs(g.gone) do
            if type(at) ~= "number" then g.gone[a] = nil end
        end
    end
    if dropped then
        recordCount, digestCache = nil, {}
        Share.version = (Share.version or 0) + 1
    end
end

function Share.digestNow(a)
    local s = store()
    local items, maxT = {}, 0
    if not s then return "0", 0 end
    for g, r in pairs(s.rec[a] or {}) do
        items[#items + 1] = g .. "." .. Share.b36(r.t) .. "." .. r.h
        if r.t > maxT then maxT = r.t end
    end
    for g, t in pairs(s.tomb[a] or {}) do
        items[#items + 1] = g .. "." .. Share.b36(t) .. ".x"
        if t > maxT then maxT = t end
    end
    if #items == 0 then return "0", 0 end
    table.sort(items)
    return Share.hash(table.concat(items, ";")), maxT
end

function Share.authors()
    local s = store()
    local set, list = {}, {}
    if not s then return list end
    for a in pairs(s.rec) do set[a] = true end
    for a in pairs(s.tomb) do set[a] = true end
    for a in pairs(set) do list[#list + 1] = a end
    table.sort(list)
    return list
end

-- Totals and bucket digests, cached until the data changes (Share.version).
local totalsCache = {}
local function totals()
    if totalsCache.version == Share.version and totalsCache.version then return totalsCache end
    local parts, buckets = {}, {}
    for b = 0, Share.BUCKETS - 1 do buckets[b] = {} end
    for _, a in ipairs(Share.authors()) do
        local item = a .. "." .. (Share.digest(a))
        parts[#parts + 1] = item
        local list = buckets[Share.bucketOf(a)]
        list[#list + 1] = item
    end
    local digests = {}
    for b = 0, Share.BUCKETS - 1 do digests[b + 1] = fixed(table.concat(buckets[b], ";")) end
    totalsCache = {
        version = Share.version,
        count = #parts,
        digest = #parts == 0 and "0" or Share.hash(table.concat(parts, ";")),
        buckets = table.concat(digests),
    }
    return totalsCache
end

function Share.totalDigest()
    local t = totals()
    return t.count, t.digest
end

-- All bucket digests in one string (BUCKETS x BUCKET_WIDTH characters).
function Share.bucketDigests() return totals().buckets end

-- Buckets whose digest differs from theirs: a set, or nil when theirs is
-- not a bucket string (then everything is answered).
function Share.differingBuckets(theirs)
    local w = Share.BUCKET_WIDTH
    if type(theirs) ~= "string" or #theirs ~= Share.BUCKETS * w or theirs:find("[^0-9a-z]") then return nil end
    local mine = Share.bucketDigests()
    local set, any = {}, false
    for b = 0, Share.BUCKETS - 1 do
        if theirs:sub(b * w + 1, b * w + w) ~= mine:sub(b * w + 1, b * w + w) then set[b] = true; any = true end
    end
    return any and set or nil
end

---------------------------------------------------------------------------
-- Roster lookups
---------------------------------------------------------------------------

-- author -> roster member, rebuilt only when the roster snapshot changes.
local indexFor, indexByA
local function rosterIndex()
    local snap = ns.Roster.current()
    if not snap then return nil end
    if indexFor == snap then return indexByA, snap end
    local byA = {}
    for _, m in ipairs(snap.members) do
        local a = m.guid and Share.authorOf(m.guid)
        if a then byA[a] = m end
    end
    indexFor, indexByA = snap, byA
    return byA, snap
end

-- Decoded value of a record, cached by hash (recipe lists are decoded often).
local decodedCache = {}
function Share.decoded(a, g)
    local rec = Share.get(a, g)
    if not rec then return nil end
    local key = a .. "|" .. g
    local c = decodedCache[key]
    if c and c.h == rec.h then return c.value end
    local value = Share.decodeValue(g, rec.v)
    decodedCache[key] = { h = rec.h, value = value }
    return value
end

-- GF-007-B: forget one record that ran out (a campfire). Its group refuses
-- it on receipt, so an old copy cannot come back.
function Share.dropRecord(a, g)
    local s = store()
    if not (s and s.rec[a] and s.rec[a][g]) then return false end
    s.rec[a][g] = nil
    if not next(s.rec[a]) then s.rec[a] = nil end
    digestCache[a], recordCount = nil, nil
    Share.version = Share.version + 1
    return true
end

function Share.memberFor(a)
    local byA = rosterIndex()
    return byA and byA[a] or nil
end

-- GF-FIX-A: one game call (the GUID, read live); the author id is only
-- worked out again when the GUID changes.
local authorGuid, authorId
function Share.selfAuthor()
    local guid = ns.selfGUID()
    if guid ~= authorGuid then authorGuid, authorId = guid, Share.authorOf(guid) end
    return authorId
end

---------------------------------------------------------------------------
-- Accepting records
---------------------------------------------------------------------------

local listeners = {}
function Share.onUpdate(fn) listeners[#listeners + 1] = fn end

-- Rebuild ns.db.peers[name] (the roster window's data) from a's records.
local function updatePeer(a, direct)
    if a == Share.selfAuthor() then return end
    local m = Share.memberFor(a)
    local recs = Share.records(a)
    if not m or not ns.db then return end
    if type(ns.db.peers) ~= "table" then ns.db.peers = {} end
    local key = ns.keyName(m.name)
    if not recs or not next(recs) then ns.db.peers[key] = nil; return end
    local peer = { name = m.name, guid = m.guid, guild = ns.currentGuildName(), receivedAt = ns.now() }
    peer.realm = m.name:match("^.-%-(.+)$") or ns.realm()
    local newest = 0
    for g, r in pairs(recs) do
        if r.t > newest and (g == "B" or g == "P" or g == "Z") then newest = r.t end
    end
    local b = recs.B and Share.decoded(a, "B")
    if b then peer.level, peer.classToken = b.level, b.classToken end
    local p = recs.P and ns.copy(Share.decoded(a, "P"))
    if p then
        for _, prof in ipairs(p) do
            prof.name = ns.Data.skillName(nil, prof.skillLineID) or ("專業 " .. prof.skillLineID)
        end
        peer.professions = p
    end
    peer.location = recs.Z and ns.copy(Share.decoded(a, "Z")) or nil
    peer.reportedAt = newest > 0 and newest or nil
    if not peer.reportedAt then ns.db.peers[key] = nil; return end
    ns.db.peers[key] = peer
end

-- Bumped on every change, so pages can cache what they build (GF-001-D11).
Share.version = 0

local function changed(a, direct)
    digestCache[a] = nil
    Share.version = Share.version + 1
    updatePeer(a, direct)
    -- GF-FIX-A (review 低-1): a page's error must not stop the message handling.
    for _, fn in ipairs(listeners) do pcall(fn, a) end
end

-- Offer one record. Returns a result string:
--   "new" (stored), "confirm" (t moved forward), "same", "older", "tomb",
--   "future", "invalid".
function Share.offer(a, g, t, h, v, fromAuthor, via)
    local s = store()
    if not s then return "invalid" end
    if type(a) ~= "string" or not validGroup(g) or type(t) ~= "number" or type(h) ~= "string" then
        return "invalid"
    end
    if t > Share.serverNow() + Share.FUTURE then return "future" end
    if t < Share.EPOCH then return "invalid" end
    local tomb = tombFor(s, a, g)
    if tomb and tomb >= t then return "tomb" end
    local rec = s.rec[a] and s.rec[a][g]
    if rec then
        if t < rec.t then return "older" end
        if h == rec.h then
            -- GF-031-B (R13-11): the same value straight from its author: now known
            -- to be the author's (a 會長 approval the custodian had only relayed).
            local direct = fromAuthor and not rec.fromAuthor
            if direct then rec.fromAuthor = true end
            if t == rec.t then
                rec.heardAt = ns.now()
                if direct then changed(a, fromAuthor) end
                return "same"
            end
            rec.t, rec.heardAt = t, ns.now()
            changed(a, fromAuthor)
            return "confirm"
        end
        if t == rec.t then
            -- Same second, different value: the author's own copy wins, else the larger hash.
            if not fromAuthor and (rec.fromAuthor or h < rec.h) then return "same" end
        end
    end
    local value = type(v) == "string" and Share.hash(v) == h and Share.decodeValue(g, v) or nil
    if value == nil then return "invalid" end
    if not rec and countRecords(s) >= Share.maxRecords() and not Share.evict(s) then return "full" end
    if not rec and recordCount then recordCount = recordCount + 1 end
    s.rec[a] = s.rec[a] or {}
    s.rec[a][g] = { t = t, h = h, v = v, heardAt = ns.now(), via = via, fromAuthor = fromAuthor or nil }
    changed(a, fromAuthor)
    return "new"
end

-- Apply a tombstone. Returns true when it was new.
function Share.applyTomb(a, g, t)
    local s = store()
    if not s or type(a) ~= "string" or type(t) ~= "number" then return false end
    -- D-015: only "a profession was given up" (R<id>); no privacy withdrawals.
    -- GF-010 (v2.0 §5.2, §11): a registered group with tomb = true may be withdrawn.
    -- GF-FIX-A (D-019): the location (Z) may be withdrawn once its owner turns sharing off.
    local codec = type(g) == "string" and not g:match("^R%d+$") and Share.codecFor(g) or nil
    if type(g) ~= "string" or not (g == "Z" or g:match("^R%d+$") or (codec and codec.tomb)) then return false end
    if t > Share.serverNow() + Share.FUTURE or t < Share.EPOCH then return false end
    s.tomb[a] = s.tomb[a] or {}
    local old = s.tomb[a][g]
    if old and old >= t then return false end
    s.tomb[a][g] = t
    recordCount = nil
    for rg, r in pairs(s.rec[a] or {}) do
        if (g == "*" or rg == g) and r.t <= t then s.rec[a][rg] = nil end
    end
    if s.rec[a] and not next(s.rec[a]) then s.rec[a] = nil end
    changed(a, false)
    return true
end

---------------------------------------------------------------------------
-- Own records
---------------------------------------------------------------------------

local mayShare -- defined with the sending code below

-- Observe this character now. Returns the list of groups whose value changed.
function Share.observeOwn()
    local a = Share.selfAuthor()
    local s = store()
    if not a or not s then return {} end
    local p = ns.Sync.player()
    local now = Share.serverNow()
    local out = {}
    local function put(g, v)
        if not v then return end
        local h = Share.hash(v)
        local before = s.rec[a] and s.rec[a][g]
        local tomb = tombFor(s, a, g)
        local t = now
        if tomb and tomb >= t then t = tomb + 1 end
        -- GF-FIX-A (review 中-2): like ownRecord, a changed value goes after the
        -- record we hold (which may carry a forged, later t).
        if before and before.h ~= h and before.t >= t then t = before.t + 1 end
        local r = Share.offer(a, g, t, h, v, true, a)
        if r == "new" and not (before and before.h == h) then out[#out + 1] = g end
    end
    put("B", Share.encodeValue("B", { level = p.level, classToken = p.classToken ~= "" and p.classToken or nil }))
    local profs = {}
    for _, prof in ipairs((ns.Data.ownProfessionsDetailed())) do
        profs[#profs + 1] = { skillLineID = prof.skillLineID, rank = prof.rank, max = prof.max }
    end
    put("P", Share.encodeValue("P", profs))
    if ns.Sync.shareLocation() then
        local loc = ns.Data.location()
        if loc then put("Z", Share.encodeValue("Z", loc)) end
    end
    -- GF-010: registered groups with an own() value (nil = not shared). A
    -- withdrawable group that is no longer shared gets a tombstone.
    for _, codec in ipairs(Share.codecs) do
        if type(codec.own) == "function" then
            for _, g in ipairs(codec.ownGroups or {}) do
                local v = codec.own(g)
                if v then
                    put(g, v)
                elseif codec.tomb and s.rec[a] and s.rec[a][g] then
                    Share.applyTomb(a, g, now)
                    out[#out + 1] = g
                end
            end
        end
    end
    -- A profession given up: withdraw its recipes (only when the list is known).
    if #profs > 0 then
        local have = {}
        for _, prof in ipairs(profs) do if prof.skillLineID then have[prof.skillLineID] = true end end
        for g in pairs(s.rec[a] or {}) do
            local id = tonumber(g:match("^R(%d+)$"))
            if id and not have[id] then
                Share.applyTomb(a, g, now)
                out[#out + 1] = g
            end
        end
    end
    return out
end

-- GF-001-D25: when my own records go out. ownDue[key] = the time (ns.now)
-- the one pending send of key fires; a sooner request replaces a later one, a
-- later request waits for the sooner one. quickAt[key] = the last quick send.
-- sentT[g] = the t of my record g that last went out this way, so a slower
-- timer firing after a quick send does not send the same record again.
local ownDue, quickAt, sentT = {}, {}, {}
local function ownSchedule(key, quick, fn)
    local now = ns.now()
    local due
    if quick then
        due = math.max(now + Share.QUICK_DELAY, (quickAt[key] or -math.huge) + Share.QUICK_GAP)
    else
        due = now + Share.CHANGE_DELAY
    end
    local cur = ownDue[key]
    if cur and cur <= due then return end -- one comes sooner already
    ownDue[key] = due
    ns.after(due - now, function()
        if ownDue[key] ~= due then return end -- replaced by a sooner one
        ownDue[key] = nil
        if quick then quickAt[key] = ns.now() end
        fn()
    end)
end
-- 同步與診斷: own sends waiting, and how soon the first one goes.
function Share.ownPending()
    local n, soonest = 0, nil
    local now = ns.now()
    for _, due in pairs(ownDue) do
        n = n + 1
        if not soonest or due - now < soonest then soonest = due - now end
    end
    return n, soonest and math.max(0, soonest) or nil
end

-- A group whose own changes are made by hand (its codec says quick = true).
function Share.isQuick(g)
    local codec = type(g) == "string" and Share.codecFor(g) or nil
    return codec ~= nil and codec.quick == true
end

-- Store one of our own records (recipes, phase 2). Returns "stored" when the
-- value changed (it goes out after Share.CHANGE_DELAY, or Share.QUICK_DELAY
-- when quick or the group is a quick one: GF-001-D25), "same" when only the
-- time moved forward, or another Share.offer result.
function Share.ownRecord(g, v, quick)
    local a = Share.selfAuthor()
    if not a or not v or not store() then return "unknown" end
    local s = store()
    local before = s.rec[a] and s.rec[a][g]
    local t = Share.serverNow()
    local tomb = tombFor(s, a, g)
    if tomb and tomb >= t then t = tomb + 1 end
    if before and before.t >= t then t = before.t + 1 end
    local h = Share.hash(v)
    local r = Share.offer(a, g, t, h, v, true, a)
    if r == "confirm" then return "same" end
    if r ~= "new" then return r end
    if before and before.h == h then return "same" end
    if mayShare() then
        ownSchedule("rec|" .. g, quick or Share.isQuick(g), function()
            local cur = store() and Share.get(a, g)
            if cur and sentT[g] == cur.t then return end -- this copy went out already
            sentT[g] = cur and cur.t or nil
            Share.sendRecord(a, g, true)
        end)
    end
    return "stored"
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local queue = {}       -- { msg, at, kind, to = { a, name } or nil, tag }
local controlQueued = 0 -- GF-FIX-A: GUILD items in the queue that are not data
local tagged = {}       -- GF-FIX-A: [tag] = queued items with that tag
local allowance = Share.ALLOWANCE
local lastTick
local draining = false
local lastSent = {}    -- ["a|g"] = time a record went out (by anyone)
local pending = {}     -- [key] = true while a delayed reply is waiting
local capable = {}     -- [author] = time their last request carried Share.MARK
local lastHeard = {}   -- [author] = time we last heard anything from them
local claimed = {}     -- ["to|a|g"] = time someone claimed (or we sent) that reply
local gone = {}        -- [author] = time "player not found" came for them
local recentWhisper = {} -- [lower full name] = { at, a }
local noteSentWhisper   -- GF-001-D16 (below)
local heardAs = {}      -- GF-001-D16: [author] = the sender name of their last message
local badForm = {}      -- GF-001-D16: [author] = { [lower name form] = time the server did not know it }
local whisperOff = false -- GF-001-D16: whispers never reached us this session: ask for GUILD replies

-- GF-001-D16: the WHISPER mark, or nil once whispers are known not to reach us.
local function mark() if whisperOff then return nil end return Share.MARK end
function Share.whisperOff() return whisperOff end

-- GF-001-D17: what a session learnt about whispers is kept for the next
-- logins (db.share.noWhisper = server time), so a new login asks for GUILD
-- replies at once and answers everybody on GUILD too (a member on an older
-- version, who still asks for whispers, then gets the records). Kept
-- Share.NO_WHISPER_KEEP; the first whisper that does arrive clears it.
Share.NO_WHISPER_KEEP = 3 * 86400
local function noteWhisperOff(on)
    whisperOff = on and true or false
    local db = ns.db
    if type(db) ~= "table" or type(db.share) ~= "table" then return end
    db.share.noWhisper = on and math.floor(Share.serverNow()) or nil
end
function Share.loadWhisperOff()
    local db = ns.db
    local t = type(db) == "table" and type(db.share) == "table" and tonumber(db.share.noWhisper) or nil
    if t and Share.serverNow() - t < Share.NO_WHISPER_KEEP then whisperOff = true
    elseif t then db.share.noWhisper = nil end
    return whisperOff
end

-- GF-001-D28 (GF-020-B 甲): the ways to write one name for WHISPER, best
-- first: without the realm (「名字 姓氏」, what other addons on this realm
-- whisper and what reaches people), then 「名字-姓氏」, then as given
-- (「名字 姓氏-伺服器」, which this realm drops without a word). Works when
-- the realm name cannot be read: everything after the first "-" is dropped.
-- To undo: return { n } first again.
function Share.nameForms(n)
    n = str(n)
    if n == "" then return {} end
    local short = n:match("^(.-)%-") or n
    short = short:match("^%s*(.-)%s*$")
    if short == "" then short = n end
    local list = { short }
    if short:find("%s") then list[#list + 1] = (short:gsub("%s+", "-")) end
    if n ~= short then list[#list + 1] = n end
    return list
end

-- The ways to write a member's name for WHISPER, best first: as the server
-- wrote it on their last message, the roster name (each without the realm
-- first, GF-001-D28), the part before a space.
local function formsOf(a, m)
    local list, seen = {}, {}
    local function add(n)
        n = str(n)
        local k = ns.keyName(n)
        if n ~= "" and not seen[k] then seen[k] = true; list[#list + 1] = n end
    end
    for _, n in ipairs(Share.nameForms(heardAs[a])) do add(n) end
    for _, n in ipairs(Share.nameForms(m and m.name)) do add(n) end
    add(m and str(m.name):match("^(%S+)%s"))
    return list
end
local function usableForm(a, m)
    local bad = badForm[a]
    local now = ns.now()
    for _, n in ipairs(formsOf(a, m)) do
        local at = bad and bad[ns.keyName(n)]
        if not at or now - at > Share.BAD_FORM_KEEP then return n end
    end
    return nil
end
Share.usableForm = usableForm

-- GF-001-D16: the name to WHISPER a member the ledgers (orders, adventure,
-- prices) heard as name: the best form the server has not refused.
-- GF-001-D28: the forms of that name in Share.nameForms order come first.
function Share.whisperName(name)
    local m = ns.Comm.memberFor(name)
    local a = m and Share.authorOf(m.guid)
    local bad = a and badForm[a]
    local now = ns.now()
    for _, n in ipairs(Share.nameForms(name)) do
        local at = bad and bad[ns.keyName(n)]
        if not at or now - at > Share.BAD_FORM_KEEP then return n end
    end
    return (a and usableForm(a, m)) or name
end

local function canSend()
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return false end
    if ns.inCombat() then return false end
    -- GF-028-B (GF-028-A §6.1 P1-7, §11.3 P2): a boss fight or the client's chat
    -- lockdown in an instance: wait (the queues keep the messages).
    if ns.Raid and ns.Raid.chatLocked and ns.Raid.chatLocked() then return false end
    -- GuildForge (Forever): AreOutgoingAddonChatMessagesRestricted() is true
    -- nearly all the time while messages still go out; only trust it in
    -- instances (combat is already handled above).
    if ns.call(IsInInstance) == true and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted then
        if ns.call(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) == true then return false end
    end
    return true
end

-- GF-006-B: the order and price ledgers (Ledger.lua) use the same rules.
Share.canSend = canSend

local function throttledCode(r)
    if r == false then return true end
    if type(r) ~= "number" or r == 0 then return false end
    local codes = Enum and Enum.SendAddonMessageResult
    return r == 3 or r == 8 or (codes and (r == codes.AddonMessageThrottle or r == codes.ChannelThrottle)) or false
end

Share.isThrottled = throttledCode

-- GF-001-D28 (GF-020-B 丙): the one-to-one whisper pace, shared by Share and
-- the ledgers. sent = times of the whispers of the last minute.
local whisperGate = { sent = {}, pausedUntil = 0, reason = nil, pauses = 0 }
Share.whisperGate = whisperGate

-- Code 12 (the player is not online) is about that one member, not the pace.
local function whisperFailed(r)
    if r == false then return true end
    return type(r) == "number" and r ~= 0 and r ~= 12
end

-- May a whisper go now? (GUILD messages never ask.)
function Share.whisperReady(now)
    now = now or ns.now()
    if now < whisperGate.pausedUntil then return false end
    local s = whisperGate.sent
    while s[1] and now - s[1] >= 60 do table.remove(s, 1) end
    return #s < Share.WHISPER_PER_MIN
end

-- After each WHISPER SendAddonMessage (r = its result): count it, or pause.
function Share.whisperSent(r, now)
    now = now or ns.now()
    if whisperFailed(r) then
        whisperGate.pausedUntil = now + Share.WHISPER_PAUSE
        whisperGate.reason = throttledCode(r) and "throttle" or "fail"
        whisperGate.pauses = whisperGate.pauses + 1
        return false
    end
    local s = whisperGate.sent
    s[#s + 1] = now
    return true
end

-- GF-001-D28 (review): the time a queued whisper waits only for the whisper
-- pace (the minute's 15 used up, or the pause) does not count towards
-- TARGET_FRESH / STALE: those would otherwise drop what the pace holds back
-- from a member who asked once and is quiet since. Called once per drain for
-- each queued whisper with closed = not Share.whisperReady(now) at its start;
-- returns the seconds held so far.
function Share.holdTick(item, now, closed)
    if item.checkAt and item.wasHeld then item.held = (item.held or 0) + (now - item.checkAt) end
    item.checkAt, item.wasHeld = now, closed and true or false
    return item.held or 0
end

-- GF-006-B2 (review 1-3): a ledger whispered name: hide its "No player named
-- X" line like ours, and drop the ledgers' queues when it comes.
-- GF-001-D16: whispers to one name within GONE_HIDE are counted, so each
-- "No player named" line one of them causes is hidden (a burst of several,
-- not only the first), and never more lines than whispers.
noteSentWhisper = function(key, a, name)
    local now = ns.now()
    local w = recentWhisper[key]
    if w and now - w.at <= Share.GONE_HIDE then
        w.at, w.n, w.a, w.name = now, (w.n or 1) + 1, a or w.a, name or w.name
    else
        recentWhisper[key] = { at = now, a = a, name = name, n = 1 }
    end
end

-- GF-001-D28: heard = the name the ledger heard them as ("名字-姓氏" alone
-- may not find the member).
function Share.noteWhisper(name, heard)
    local m = ns.Comm.memberFor(heard or name) or ns.Comm.memberFor(name)
    local a = m and Share.authorOf(m.guid)
    noteSentWhisper(ns.keyName(name), a, name)
end

local drain
local function schedule(delay)
    if draining then return end
    draining = true
    ns.after(delay or 0.5, function() draining = false; drain() end)
end

local heldSince -- GF-030-A
drain = function()
    local now = ns.now()
    if lastTick then allowance = math.min(Share.ALLOWANCE, allowance + (now - lastTick) * Share.REFILL) end
    lastTick = now
    -- GF-030-A (GF-REVIEW-13 R13-6, as the ledgers since GF-028-B): time held
    -- by combat or a boss fight / the chat lockdown does not make queued data
    -- stale (own changes made during the fight go out after it). Replies to
    -- someone's request still expire (CONTROL_STALE; whispers: TARGET_FRESH).
    if ns.inCombat() or (ns.Raid and ns.Raid.chatLocked and ns.Raid.chatLocked()) then
        local dt = now - (heldSince or now)
        if dt > 0 then for _, it in ipairs(queue) do if it.kind == "data" then it.at = it.at + dt end end end
        heldSince = now
    else
        heldSince = nil
    end
    local gk = guildKey()
    local control = 0
    local closed = not Share.whisperReady(now) -- GF-001-D28 (review)
    for i = #queue, 1, -1 do
        local item = queue[i]
        local held = item.to and Share.holdTick(item, now, closed) or 0
        local stale = item.kind == "data" and now - held - item.at > Share.STALE
        -- GF-FIX-A (review 中-1): an index / catalog part / claim for someone
        -- else's request is no use once that request is two minutes old.
        local guildControl = not item.to and item.kind ~= "data"
        -- Our own index and requests (no tag) never expire here.
        local reply = guildControl and (item.tag ~= nil or item.kind == "claim")
        if reply and now - item.at > Share.CONTROL_STALE then stale = true end
        -- Whisper only someone who asked just now and is still online.
        local unwanted = item.to and (gone[item.to.a]
            or now - held - (lastHeard[item.to.a] or 0) > Share.TARGET_FRESH)
        -- GF-030-A (R13-25): queued in another guild (no guild now: kept until there is one).
        if gk and item.gk and item.gk ~= gk then unwanted = true end
        if stale or unwanted then
            table.remove(queue, i); stats.dropped = stats.dropped + 1
            if item.tag then tagged[item.tag] = (tagged[item.tag] or 1) - 1 end
        elseif guildControl then
            control = control + 1
        end
    end
    controlQueued = control
    if #queue == 0 then return end
    if canSend() then
        while #queue > 0 and allowance >= 1 do
            -- GF-001-D28: the first item that may go; whispers wait for the
            -- whisper pace, GUILD messages behind them go meanwhile.
            local idx, wOk
            for i, it in ipairs(queue) do
                if not it.to then idx = i; break end
                if wOk == nil then wOk = Share.whisperReady(now) end
                if wOk then idx = i; break end
            end
            if not idx then break end
            local item = queue[idx]
            local r
            local whisperOk = true
            if item.to then
                r = ns.call(C_ChatInfo.SendAddonMessage, Share.PREFIX, item.msg, "WHISPER", item.to.name)
                whisperOk = Share.whisperSent(r, now)
            else
                r = ns.call(C_ChatInfo.SendAddonMessage, Share.PREFIX, item.msg, "GUILD")
            end
            ns.Comm.noteSend(Share.PREFIX, r) -- GF-001-D15
            if throttledCode(r) then
                allowance = 0; stats.throttled = stats.throttled + 1
                break
            end
            if not whisperOk then
                -- GF-001-D28 (review): a failed whisper stays queued for after
                -- the pause (whispers now wait; GUILD items still go).
                item.tries = (item.tries or 0) + 1
                if item.tries >= Share.WHISPER_TRIES then
                    table.remove(queue, idx); stats.dropped = stats.dropped + 1
                    if item.tag then tagged[item.tag] = (tagged[item.tag] or 1) - 1 end
                end
            else
                table.remove(queue, idx)
                if not item.to and item.kind ~= "data" then controlQueued = math.max(0, controlQueued - 1) end
                if item.tag then tagged[item.tag] = (tagged[item.tag] or 1) - 1 end
                allowance = allowance - 1
                stats.sent = stats.sent + 1
                stats.lastSentAt = now -- GF-001-D25
                if item.to then
                    stats.whispered = stats.whispered + 1
                    noteSentWhisper(ns.keyName(item.to.name), item.to.a)
                end
            end
        end
    end
    if #queue > 0 then schedule(1) end
end

function Share.queued() return #queue end

-- GF-001-D28: true when all that is queued is whispers waiting for the
-- whisper pace (the ledgers then do not wait for Share).
function Share.whispersHeld()
    if #queue == 0 or Share.whisperReady() then return false end
    for _, item in ipairs(queue) do if not item.to then return false end end
    return true
end

-- GF-001-D28 (同步與診斷): one-to-one whispers waiting (Share and the
-- ledgers) and why whispers last paused. No names.
Share.PAUSE_TEXT = { throttle = "伺服器說太快", fail = "送出失敗" }
function Share.whisperQueueText()
    local n = 0
    for _, item in ipairs(queue) do if item.to then n = n + 1 end end
    for _, l in ipairs(ns.Ledger and ns.Ledger.list or {}) do
        for _, item in ipairs(l.queue or {}) do if item.to then n = n + 1 end end
    end
    local why = whisperGate.reason and Share.PAUSE_TEXT[whisperGate.reason] or "沒有"
    local left = whisperGate.pausedUntil - ns.now()
    local now = left > 0 and string.format("（暫停中，還要 %d 秒）", math.ceil(left)) or ""
    return string.format("一對一密語：排隊 %d 則（每分鐘最多 %d 則）｜上次暫停：%s%s",
        n, Share.WHISPER_PER_MIN, why, now)
end

local function queuedFor(a)
    local n = 0
    for _, item in ipairs(queue) do if item.to and item.to.a == a then n = n + 1 end end
    return n
end
Share.queuedFor = queuedFor

-- to = { a = author, name = "Name-Realm" } sends by WHISPER; nil by GUILD.
-- GF-FIX-A (review 中-1): tag names the delayed reply a GUILD message belongs
-- to ("catalog|<q>", "index|<a>"); when someone else answers first
-- (cancel(tag)), what is still queued under it is dropped as well.
local function enqueue(msg, kind, to, tag)
    if #msg > Share.MAX_BYTES then return false end
    kind = kind or "data"
    -- Replies must never pile up: drop them beyond the caps (own changes,
    -- requests and summaries always go in; they are few).
    if to and (#queue >= Share.MAX_QUEUE or queuedFor(to.a) >= Share.MAX_PER_TARGET) then
        stats.dropped = stats.dropped + 1
        return false
    end
    if not to and (tag or kind == "claim") and controlQueued >= Share.MAX_GUILD_CONTROL then
        stats.dropped = stats.dropped + 1
        return false
    end
    -- GF-030-A (GF-REVIEW-13 R13-25): the guild it was queued in; sent only there.
    queue[#queue + 1] = { msg = msg, at = ns.now(), kind = kind, to = to, tag = tag, gk = guildKey() }
    if not to and kind ~= "data" then controlQueued = controlQueued + 1 end
    if tag then tagged[tag] = (tagged[tag] or 0) + 1 end
    schedule(0)
    return true
end
Share.enqueue = enqueue

local function msg(...) return Share.VERSION .. "~" .. table.concat({ ... }, "~") end

-- Pack items into as few messages as fit: header .. item ~ item ~ ...
local function packed(header, items, kind, tag)
    local chunk
    for _, item in ipairs(items) do
        if chunk and #chunk + 1 + #item <= Share.MAX_BYTES then
            chunk = chunk .. "~" .. item
        else
            if chunk then enqueue(chunk, kind, nil, tag) end
            chunk = header .. "~" .. item
        end
    end
    if chunk then enqueue(chunk, kind, nil, tag) end
end

-- Split s into pieces of at most n bytes without cutting a UTF-8 character.
local function splitBytes(s, n)
    local out, i = {}, 1
    while i <= #s do
        local j = math.min(#s, i + n - 1)
        while j < #s and j > i do
            local b = s:byte(j + 1)
            if b < 0x80 or b >= 0xC0 then break end
            j = j - 1
        end
        out[#out + 1] = s:sub(i, j)
        i = j + 1
    end
    return out
end

local function recordKey(a, g) return a .. "|" .. g end

mayShare = function() return ns.Sync.isEnabled() and ns.guildState() == "guild" end

-- Send one record (value or tombstone) unless it went out recently. With
-- to, it goes by WHISPER to that member only (the caller sent the claim).
function Share.sendRecord(a, g, force, to)
    if not mayShare() then return false end
    local s = store()
    if not s then return false end
    local key = to and (to.a .. "|" .. recordKey(a, g)) or recordKey(a, g)
    local now = ns.now()
    if not force and lastSent[key] and now - lastSent[key] < Share.RESEND then return false end
    local rec = s.rec[a] and s.rec[a][g]
    if not rec then
        local tomb = s.tomb[a] and s.tomb[a][g]
        if not tomb then return false end
        lastSent[key] = now
        return enqueue(msg("X", a, g, Share.b36(tomb)), "data", to)
    end
    lastSent[key] = now
    -- GF-001-D16 (同步與診斷): my own 黑箱 stock records sent.
    if a == Share.selfAuthor() and g:sub(1, 2) == "KS" then stats.outStock = stats.outStock + 1 end
    if a == Share.selfAuthor() and g == "L" then stats.outList = stats.outList + 1 end -- GF-001-D17
    local t = Share.b36(rec.t)
    local single = msg("V", a, g, t, rec.h, rec.v)
    if a ~= Share.selfAuthor() then stats.relayed = stats.relayed + 1 end
    if #single <= Share.MAX_BYTES then return enqueue(single, "data", to) end
    local head = #msg("D", a, g, t, "zz", "")
    local parts = splitBytes(rec.v, Share.MAX_BYTES - head)
    enqueue(msg("B", a, g, t, rec.h, Share.b36(#parts)), "data", to)
    for i, piece in ipairs(parts) do enqueue(msg("D", a, g, t, Share.b36(i), piece), "data", to) end
    return true
end

function Share.indexItems(a)
    local s = store()
    local items = {}
    if not s then return items end
    for g, r in pairs(s.rec[a] or {}) do items[#items + 1] = g .. "." .. Share.b36(r.t) .. "." .. r.h end
    for g, t in pairs(s.tomb[a] or {}) do items[#items + 1] = g .. "." .. Share.b36(t) .. ".x" end
    table.sort(items)
    return items
end

-- tag (GF-FIX-A): set when this is a delayed reply someone else may answer first.
function Share.sendIndex(a, tag)
    if not mayShare() then return false end
    local items = Share.indexItems(a)
    if #items == 0 then return false end
    local m = mark()
    if m then packed(msg("I", a, Share.b36(#items), m), items, "index", tag)
    else packed(msg("I", a, Share.b36(#items)), items, "index", tag) end
    return true
end

-- A reply after a random delay, cancelled if someone else answers first.
local function later(key, minDelay, maxDelay, fn)
    if pending[key] then return end
    pending[key] = true
    ns.after(Share.rand(minDelay, maxDelay), function()
        if pending[key] == "cancel" then pending[key] = nil; return end
        pending[key] = nil
        fn()
    end)
end
local function cancel(key)
    if pending[key] then pending[key] = "cancel" end
    -- GF-FIX-A (review 中-1): our reply may already sit in the queue.
    if (tagged[key] or 0) > 0 then
        for i = #queue, 1, -1 do
            local item = queue[i]
            if item.tag == key and not item.to then
                table.remove(queue, i)
                if item.kind ~= "data" then controlQueued = math.max(0, controlQueued - 1) end
                stats.cancelled = stats.cancelled + 1
            end
        end
        tagged[key] = nil
    end
end
Share.pendingReplies = pending

-- The member to whisper a reply to, or nil (an older client: GUILD as before).
-- Their roster name is the full "Name-Realm" form the server addresses.
local function targetFor(senderA)
    if whisperOff then return nil end -- GF-001-D17: whispers do not reach anyone here: GUILD
    local at = capable[senderA]
    if not at or ns.now() - at > Share.CAPABLE_KEEP or gone[senderA] then return nil end
    local m = Share.memberFor(senderA)
    if not m or str(m.name) == "" then return nil end
    local name = usableForm(senderA, m) -- GF-001-D16
    if not name then return nil end
    return { a = senderA, name = name }
end
Share.targetFor = targetFor

-- Send records to one member: drop what someone already claimed or sent,
-- claim the rest on GUILD (one short K), then whisper them.
local function answer(to, items)
    if not mayShare() then return end
    local now = ns.now()
    local send = {}
    for _, it in ipairs(items) do
        local key = to.a .. "|" .. recordKey(it.a, it.g)
        local claimAt = claimed[key]
        local heardOnGuild = lastSent[recordKey(it.a, it.g)]
        local fresh = (claimAt and now - claimAt < Share.RESEND)
            or (heardOnGuild and now - heardOnGuild < Share.RESEND and it.a ~= Share.selfAuthor())
        if not fresh and (Share.get(it.a, it.g) or (store().tomb[it.a] or {})[it.g]) then
            send[#send + 1] = it
            claimed[key] = now
        end
    end
    if #send == 0 then return end
    local list = {}
    for _, it in ipairs(send) do list[#list + 1] = it.a .. "." .. it.g end
    packed(msg("K", to.a), list, "claim")
    for _, it in ipairs(send) do Share.sendRecord(it.a, it.g, true, to) end
end
Share.answer = answer

-- Pushes to one member are gathered for a moment and answered together.
local pushes = {} -- [to.a] = { to, items, seen }
local function pushTo(to, a, g)
    local job = pushes[to.a]
    if not job then
        job = { to = to, items = {}, seen = {} }
        pushes[to.a] = job
        later("pushto|" .. to.a, 2, 6, function()
            pushes[to.a] = nil
            answer(job.to, job.items)
        end)
    end
    local key = recordKey(a, g)
    if not job.seen[key] then
        job.seen[key] = true
        job.items[#job.items + 1] = { a = a, g = g }
    end
end

-- A newer copy goes to whoever showed an older one: by WHISPER to a 0.9.2+
-- member, else on GUILD as before (cancelled when someone else sends it).
local function push(to, a, g)
    if not mayShare() then return end
    if to then pushTo(to, a, g)
    else later("push|" .. recordKey(a, g), 2, 6, function() Share.sendRecord(a, g) end) end
end

---------------------------------------------------------------------------
-- GF-FIX-A (review 中-2): my own data, sent by someone else
---------------------------------------------------------------------------
-- The addon channel cannot prove who wrote a record, so anyone can send a
-- record or a withdrawal (X) under my author id. While I am online I know
-- my level, class, professions and location myself: a different, newer
-- value or a withdrawal from someone else is not stored, and my own data
-- goes out again Share.HEAL_DELAY later with a t after theirs, so everyone
-- (who had taken the forgery) moves back to mine.

local healFloor = {} -- [g] = the latest t a forgery for my group g carried
local guardedCodec -- GF-001-D18 (set below with LIVE)

function Share.healOwn(g, t)
    if type(g) ~= "string" then return end
    if type(t) == "number" and t > (healFloor[g] or 0) then healFloor[g] = t end
    if not healFloor[g] then healFloor[g] = 0 end
    stats.healed = stats.healed + 1
    ns.coalesce("share-heal", Share.HEAL_DELAY, function()
        local a, s = Share.selfAuthor(), store()
        if not (a and s and mayShare()) then
            for k in pairs(healFloor) do healFloor[k] = nil end
            return
        end
        Share.observeOwn()
        for hg, floor in pairs(healFloor) do
            healFloor[hg] = nil
            local rec = s.rec[a] and s.rec[a][hg]
            local codec = guardedCodec(hg) -- GF-001-D18
            if rec then
                if rec.t <= floor then Share.offer(a, hg, floor + 1, rec.h, rec.v, true, a) end
            elseif codec then
                local v = type(codec.ownValue) == "function" and codec.ownValue(hg) or nil
                if v then Share.offer(a, hg, math.max(floor + 1, math.floor(Share.serverNow())), Share.hash(v), v, true, a)
                elseif codec.guardNone and codec.tomb then
                    -- GF-010-D: I share nothing in this group: my withdrawal goes after theirs.
                    s.tomb[a] = s.tomb[a] or {}
                    if (s.tomb[a][hg] or 0) <= floor then s.tomb[a][hg] = math.max(floor + 1, Share.serverNow()) end
                    changed(a, true)
                end
            elseif hg == "Z" then
                -- Location not shared (D-019): my withdrawal goes after theirs.
                s.tomb[a] = s.tomb[a] or {}
                if (s.tomb[a].Z or 0) <= floor then s.tomb[a].Z = math.max(floor + 1, Share.serverNow()) end
                changed(a, true)
            end
            Share.sendRecord(a, hg, true)
        end
    end)
end

-- Groups I observe myself (B level and class, P professions, Z location).
local LIVE = { B = true, P = true, Z = true }

-- GF-001-D18: a registered group with guard = true is guarded the same way
-- (only I write it: the 黑箱 notes). codec.ownValue(g) gives my value now
-- (nil = not known yet) for when I hold no record of it.
-- GF-010-D: guardNone = true (with tomb = true): ownValue nil means "I share
-- nothing here", so a value under my id from someone else while I share
-- nothing is a forgery too (my withdrawal goes out), and so is a withdrawal
-- from someone else while I share a value (主分身 AL).
guardedCodec = function(g)
    if LIVE[g] then return nil end
    local codec = Share.codecFor(g)
    return (codec and codec.guard == true) and codec or nil
end

-- A value for my author id from someone else: true = do not store it (my own
-- goes out again). An older one or the same value takes the usual path.
local function guardOwn(senderA, a, g, t, h)
    if senderA == a or a ~= Share.selfAuthor() then return false end
    local codec = guardedCodec(g)
    if not LIVE[g] and not codec then return false end
    local s = store()
    if not s then return false end
    local rec = s.rec[a] and s.rec[a][g]
    if rec and (h == rec.h or (type(t) == "number" and t <= rec.t)) then return false end
    if codec and not rec then
        local mine = type(codec.ownValue) == "function" and codec.ownValue(g) or nil
        if (mine == nil and not (codec.guardNone and codec.tomb)) or (mine ~= nil and Share.hash(mine) == h) then return false end
        -- GF-010-D: an old copy my own withdrawal already covers takes the usual path (refused there).
        if mine == nil and type(t) == "number" and s.tomb[a] and (s.tomb[a][g] or 0) >= t then return false end
    end
    if g == "Z" and not rec and ns.Sync.shareLocation() and not ns.Data.location() then return false end
    Share.healOwn(g, t)
    return true
end
Share.guardOwn = guardOwn

-- A withdrawal of my own data from someone else: true = not applied. My
-- location while I share it, or the recipes of a profession I still have.
local function guardOwnTomb(senderA, a, g, t)
    if senderA == a or type(g) ~= "string" or a ~= Share.selfAuthor() then return false end
    if g == "Z" then
        if not ns.Sync.shareLocation() then return false end
        Share.healOwn(g, t)
        return true
    end
    local codec = guardedCodec(g) -- GF-010-D
    if codec and codec.guardNone and codec.tomb and type(codec.ownValue) == "function" then
        if codec.ownValue(g) == nil then return false end
        Share.healOwn(g, t)
        return true
    end
    local id = tonumber(g:match("^R(%d+)$"))
    local s = store()
    if not (id and s and s.rec[a] and s.rec[a][g]) then return false end
    for _, prof in ipairs((ns.Data.ownProfessionsDetailed())) do
        if prof.skillLineID == id then
            Share.healOwn(g, t)
            return true
        end
    end
    return false
end
Share.guardOwnTomb = guardOwnTomb

---------------------------------------------------------------------------
-- GF-FIX-A (D-019): location sharing can be turned off
---------------------------------------------------------------------------

-- Withdraw my shared location (Z): a tombstone now, sent on GUILD.
function Share.withdrawLocation()
    local a, s = Share.selfAuthor(), store()
    if not (a and s) then return false end
    local rec = s.rec[a] and s.rec[a].Z
    if not rec and not (s.tomb[a] and s.tomb[a].Z) then return false end
    local t = Share.serverNow()
    if rec and rec.t >= t then t = rec.t + 1 end
    Share.applyTomb(a, "Z", t)
    if mayShare() then Share.sendRecord(a, "Z", true) end
    return true
end

-- Share my location again (after the switch is turned back on): at once.
function Share.publishLocation()
    if not mayShare() then return false end
    local a = Share.selfAuthor()
    for _, g in ipairs(Share.observeOwn()) do Share.sendRecord(a, g, true) end
    return true
end

---------------------------------------------------------------------------
-- Login and changes
---------------------------------------------------------------------------

local qid
local catalogParts = {}
local asks = { index = 0, records = 0 }
local wantIndex, wantRecords = {}, {}

-- Catch-up order (GF-001-D14, EVAL-1000 §3.4): members online now first,
-- then the most recently changed, then the rest of the roster. wants maps
-- key -> { a = author, t = newest time we know they have }.
local function byPriority(wants)
    local list = {}
    for k, w in pairs(wants) do
        local m = Share.memberFor(w.a)
        list[#list + 1] = { k = k, online = m and m.online == true or false, t = w.t or 0 }
    end
    table.sort(list, function(x, y)
        if x.online ~= y.online then return x.online end
        if x.t ~= y.t then return x.t > y.t end
        return x.k < y.k
    end)
    return list
end
Share.byPriority = byPriority

-- GF-001-D16: records asked for by G, until they come (or WHISPER_WAIT).
-- One one-shot timer at a time, only while something is being waited for.
local askedG = {} -- ["a.g.t"] = { a, g, t, at, marked, again }
local checkPending = false
local flushSoon
local checkAskedSoon
local function checkAsked()
    checkPending = false
    local s = store()
    if not s then return end
    local now = ns.now()
    local n, waiting = 0, false
    for k, it in pairs(askedG) do
        local rec = s.rec[it.a] and s.rec[it.a][it.g]
        local tomb = s.tomb[it.a] and s.tomb[it.a][it.g]
        if (rec and rec.t >= it.t) or (tomb and tomb >= it.t) then
            askedG[k] = nil
        elseif now - it.at >= Share.WHISPER_WAIT then
            askedG[k] = nil
            -- Once again, on GUILD, only for what was asked with the mark.
            if it.marked and not it.again then
                wantRecords[k] = { a = it.a, g = it.g, t = it.t, again = true }
                n = n + 1
            end
        else
            waiting = true
        end
    end
    if n > 0 then
        stats.reasked = stats.reasked + n
        if stats.whisperIn == 0 then noteWhisperOff(true) end
        flushSoon()
    end
    if waiting then checkAskedSoon() end
end
checkAskedSoon = function()
    if checkPending then return end
    checkPending = true
    ns.after(Share.WHISPER_WAIT, checkAsked)
end
Share.checkAsked = checkAsked

local flushPending = false
-- One round of requests: a few A and G messages, most important first. What
-- is left waits Share.ASK_EVERY seconds, so a big catch-up is spread out;
-- beyond the per-login caps it waits for the next login (or the next Q/C).
local function flushWants()
    local list = {}
    local roundA = Share.ASK_A_PER_ROUND * 15
    for _, it in ipairs(byPriority(wantIndex)) do
        if asks.index >= Share.maxIndexAsks() then wantIndex[it.k] = nil
        elseif #list < roundA then
            list[#list + 1] = it.k; asks.index = asks.index + 1; wantIndex[it.k] = nil
        end
    end
    for i = 1, #list, 15 do
        local chunk = {}
        for j = i, math.min(#list, i + 14) do chunk[#chunk + 1] = list[j] end
        chunk[#chunk + 1] = mark()
        enqueue(msg("A", unpack(chunk)), "ask")
    end
    -- GF-001-D16: records asked again go in their own G without the mark.
    local recs, again = {}, {}
    local roundG = Share.ASK_G_PER_ROUND * 8
    local now = ns.now()
    for _, it in ipairs(byPriority(wantRecords)) do
        local w = wantRecords[it.k]
        if not w.again and asks.records >= Share.maxRecordAsks() then wantRecords[it.k] = nil
        elseif #recs + #again < roundG then
            local marked = not w.again and mark() ~= nil
            table.insert(marked and recs or again, it.k)
            if not w.again then asks.records = asks.records + 1 end
            wantRecords[it.k] = nil
            if w.g then askedG[it.k] = { a = w.a, g = w.g, t = w.t, at = now, marked = marked, again = w.again } end
        end
    end
    local function sendG(list, withMark)
        for i = 1, #list, 8 do
            local chunk = {}
            for j = i, math.min(#list, i + 7) do chunk[#chunk + 1] = list[j] end
            if withMark then chunk[#chunk + 1] = Share.MARK end
            enqueue(msg("G", unpack(chunk)), "ask")
        end
    end
    sendG(recs, true)
    sendG(again, false)
    if next(askedG) then checkAskedSoon() end
    if next(wantIndex) or next(wantRecords) then flushSoon(Share.ASK_EVERY) end
end
flushSoon = function(delay)
    if flushPending then return end
    flushPending = true
    ns.after(delay or 1, function() flushPending = false; flushWants() end)
end
function Share.waiting()
    local n = 0
    for _ in pairs(wantIndex) do n = n + 1 end
    for _ in pairs(wantRecords) do n = n + 1 end
    return n
end

function Share.login()
    if ns.guildState() ~= "guild" then return false end
    if not ns.Roster.current() then return false end
    Share.prune()
    asks.index, asks.records = 0, 0
    Share.loadWhisperOff() -- GF-001-D17
    if mayShare() then
        Share.observeOwn()
        Share.sendIndex(Share.selfAuthor())
    end
    local count, digest = Share.totalDigest()
    qid = Share.b36(math.floor(Share.rand(0, 1679615)))
    catalogParts = {}
    local m = mark()
    if m then enqueue(msg("Q", qid, Share.b36(count), digest, "b" .. Share.bucketDigests(), m), "ask")
    else enqueue(msg("Q", qid, Share.b36(count), digest, "b" .. Share.bucketDigests()), "ask") end
    return true
end

-- GF-001-D25: quick = a change made by hand (職責, 天賦): it goes out
-- Share.QUICK_DELAY after it (Share.QUICK_GAP after the last quick one), not
-- Share.CHANGE_DELAY. A new zone (at most every ZONE_EVERY) goes after 1 s,
-- as before. Whichever is due first observes everything and sends what changed.
local lastZoneAt
function Share.ownChanged(zoneOnly, quick)
    if not mayShare() then return end
    if zoneOnly then
        if lastZoneAt and ns.now() - lastZoneAt < Share.ZONE_EVERY then return end
        lastZoneAt = ns.now()
    end
    ownSchedule("own", zoneOnly or quick, function()
        if not mayShare() then return end
        local a = Share.selfAuthor()
        for _, g in ipairs(Share.observeOwn()) do Share.sendRecord(a, g, true) end
    end)
end

-- Drop everything about author a (records, tombstones, upload state).
function Share.forget(s, a)
    s.rec[a], s.tomb[a], s.gone[a], s.queued[a], s.idsSent[a] = nil, nil, nil, nil, nil
    -- GF-FIX-A (review 低-3): the roster window's copy goes too.
    local peers = ns.db and ns.db.peers
    if type(peers) == "table" then
        local guid = Share.guidOf(a)
        for k, peer in pairs(peers) do
            if type(peer) == "table" and peer.guid == guid then peers[k] = nil end
        end
    end
    digestCache[a] = nil
    Share.version = Share.version + 1
    local prefix = a .. "|"
    for k in pairs(s.named) do
        if k:sub(1, #prefix) == prefix then s.named[k] = nil end
    end
    recordCount = nil
end

-- Storage full (GF-001-D14, design §5): forget the author not on the roster
-- whose records were heard least recently. Returns false when everyone
-- stored is on the roster (then the new record is not kept).
function Share.evict(s)
    local byA = rosterIndex()
    local pick, pickAt
    for a, groups in pairs(s.rec) do
        if not (byA and byA[a]) then
            local newest = 0
            for _, r in pairs(groups) do
                if (r.heardAt or 0) > newest then newest = r.heardAt or 0 end
            end
            if not pickAt or newest < pickAt then pick, pickAt = a, newest end
        end
    end
    if not pick then return false end
    Share.forget(s, pick)
    stats.evicted = stats.evicted + 1
    countRecords(s)
    return true
end

-- Old records: authors gone from the roster for 14 days; old tombstones.
function Share.prune()
    recordCount = nil
    digestCache = {}
    Share.version = Share.version + 1
    local s = store()
    local byA = rosterIndex()
    if not s or not byA then return end
    local now = ns.now()
    for _, a in ipairs(Share.authors()) do
        if byA[a] then
            s.gone[a] = nil
        else
            s.gone[a] = s.gone[a] or now
            if now - s.gone[a] >= Share.GONE_KEEP then Share.forget(s, a) end
        end
    end
    local serverNow = Share.serverNow()
    for a, groups in pairs(s.tomb) do
        for g, t in pairs(groups) do
            if serverNow - t > Share.TOMB_KEEP then groups[g] = nil end
        end
        if not next(groups) then s.tomb[a] = nil end
    end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local partials = {}

-- Compare one index item with ours; queue asks or pushes.
local function compareItem(a, g, t, h, to)
    local s = store()
    if h == "x" then
        -- GF-FIX-A (review 中-2): an index listing my own data as withdrawn.
        if not guardOwnTomb(nil, a, g, t) then Share.applyTomb(a, g, t) end
        return
    end
    if not validGroup(g) then return end
    local tomb = tombFor(s, a, g)
    local rec = s.rec[a] and s.rec[a][g]
    if tomb and tomb >= t then
        push(to, a, g)
        return
    end
    if not rec or rec.t < t then
        if rec and rec.h == h then
            Share.offer(a, g, t, h, nil, false, nil)
        else
            wantRecords[a .. "." .. g .. "." .. Share.b36(t)] = { a = a, g = g, t = t }
            flushSoon()
        end
    elseif rec.t > t then
        push(to, a, g)
    end
end

-- An index may span several messages: n is the total number of items.
local indexParts = {} -- ["sender|a"] = { listed = {}, count, n, at }

local function handleIndex(senderA, a, n, items, to)
    local key = senderA .. "|" .. a
    local now = ns.now()
    local acc = indexParts[key]
    if not acc or now - acc.at > Share.PART_TIMEOUT or acc.count >= acc.n then
        acc = { listed = {}, count = 0, n = n, at = now }
        indexParts[key] = acc
    end
    for _, item in ipairs(items) do
        local g, t, h = item:match("^([^%.]+)%.([0-9a-z]+)%.([0-9a-z]+)$")
        t = t and Share.unb36(t)
        if g and t then
            if not acc.listed[g] then acc.count = acc.count + 1 end
            acc.listed[g] = true
            compareItem(a, g, t, h, to)
        end
    end
    if acc.count < acc.n then return end
    indexParts[key] = nil
    local listed = acc.listed
    -- Whole index in: anything we hold for a that they did not list, they lack.
    if mayShare() then
        for _, item in ipairs(Share.indexItems(a)) do
            local g = item:match("^([^%.]+)")
            if not listed[g] then push(to, a, g) end
        end
    end
    -- Someone answered for a; same digest as ours means our reply is not needed.
    cancel("index|" .. a)
end

local function handleCatalog(fields)
    local q, part, total = fields[1], Share.unb36(fields[2]), Share.unb36(fields[3])
    cancel("catalog|" .. str(q))
    if q ~= qid or not part or not total then return end
    catalogParts[part] = true
    local seen = catalogParts.seen or {}
    catalogParts.seen = seen
    -- A bucketed reply (0.10) lists only some buckets: k<mask>.
    local first = 4
    local mask = fields[4] and fields[4]:match("^k([0-9a-z]+)$")
    if mask and #mask % 2 == 0 then
        catalogParts.mask = mask
        first = 5
    end
    for i = first, #fields do
        local a, d, m = fields[i]:match("^([^%.]+)%.([0-9a-z]+)%.([0-9a-z]+)$")
        m = m and Share.unb36(m)
        if a and m then
            seen[a] = true
            local mine, myMax = Share.digest(a)
            if mine ~= d then
                if myMax > m and mayShare() then
                    later("index|" .. a, 2, 6, function() Share.sendIndex(a, "index|" .. a) end)
                else
                    wantIndex[a] = { a = a, t = m }
                end
            end
        end
    end
    flushSoon()
    for i = 1, total do if not catalogParts[i] then return end end
    -- Whole catalog in: authors only we know about go out as indexes (only
    -- in the buckets the reply covered).
    local covered = catalogParts.mask
    if mayShare() then
        for _, a in ipairs(Share.authors()) do
            if not seen[a] and (not covered or Share.inMask(covered, Share.bucketOf(a))) then
                later("index|" .. a, 2, 6, function() Share.sendIndex(a, "index|" .. a) end)
            end
        end
    end
    qid = nil
end

-- buckets: set of buckets to answer, or nil for the whole catalog.
local function sendCatalog(q, buckets)
    local items = {}
    for _, a in ipairs(Share.authors()) do
        if not buckets or buckets[Share.bucketOf(a)] then
            local d, m = Share.digest(a)
            items[#items + 1] = a .. "." .. d .. "." .. Share.b36(m)
        end
    end
    local mask = buckets and ("k" .. Share.maskOf(buckets)) or nil
    -- Count parts first so each carries "part~parts" (and the mask).
    local header = #msg("C", q, "zz", "zz") + (mask and #mask + 1 or 0)
    local groups, cur, len = {}, {}, header
    for _, item in ipairs(items) do
        if #cur > 0 and len + 1 + #item > Share.MAX_BYTES then
            groups[#groups + 1] = cur; cur, len = {}, header
        end
        cur[#cur + 1] = item; len = len + 1 + #item
    end
    if #cur > 0 or (mask and #groups == 0) then groups[#groups + 1] = cur end
    local tag = "catalog|" .. str(q)
    for i, list in ipairs(groups) do
        if mask then
            enqueue(msg("C", q, Share.b36(i), Share.b36(#groups), mask, unpack(list)), "index", nil, tag)
        else
            enqueue(msg("C", q, Share.b36(i), Share.b36(#groups), unpack(list)), "index", nil, tag)
        end
    end
end

local function onValue(senderA, a, g, t, h, v, channel)
    local rec = Share.get(a, g)
    if channel == "GUILD" then
        -- Everyone heard it: our GUILD reply is not needed, and nobody needs a whisper of it.
        cancel("push|" .. recordKey(a, g))
        cancel("give|" .. recordKey(a, g))
        if rec and rec.t <= t then lastSent[recordKey(a, g)] = ns.now() end
    end
    local r = Share.offer(a, g, t, h, v, senderA == a, senderA)
    if r == "new" or r == "confirm" then stats.received = stats.received + 1; Share.countIn(g) end
    if r == "older" then push(targetFor(senderA), a, g) end
    return r
end

local function item1(items) return items[1].a .. "." .. items[1].g .. "." .. #items end

-- GF-FIX-A (review 低-2): the session tables only keep what can still matter
-- (each entry is only ever read within the time it is dropped after).
local lastPrune = 0
local function pruneSession(now)
    if now - lastPrune < Share.SESSION_PRUNE then return end
    lastPrune = now
    for k, at in pairs(lastSent) do if now - at > Share.RESEND then lastSent[k] = nil end end
    for k, at in pairs(claimed) do if now - at > Share.RESEND then claimed[k] = nil end end
    for k, at in pairs(capable) do if now - at > Share.CAPABLE_KEEP then capable[k] = nil end end
    for k, at in pairs(lastHeard) do if now - at > Share.TARGET_FRESH then lastHeard[k] = nil end end
    for k, p in pairs(partials) do if now - p.at > Share.PART_TIMEOUT then partials[k] = nil end end
end
Share.pruneSession = function(now) lastPrune = 0; pruneSession(now or ns.now()) end

-- Returns a result string (for tests and diagnostics).
function Share.onMessage(prefix, text, channel, sender)
    if prefix ~= Share.PREFIX then return "prefix" end
    if channel ~= "GUILD" and channel ~= "WHISPER" then return "channel" end
    if ns.guildState() ~= "guild" then return "other-guild" end
    local senderM = ns.Comm.memberFor(sender)
    if not senderM then return "not-in-roster" end
    local senderA = Share.authorOf(senderM.guid)
    if not senderA then return "not-in-roster" end
    if senderA == Share.selfAuthor() then return "self" end
    local fields = {}
    for f in (str(text) .. "~"):gmatch("([^~]*)~") do fields[#fields + 1] = f end
    if fields[1] ~= Share.VERSION then return "version" end
    local kind = fields[2]
    table.remove(fields, 1); table.remove(fields, 1)
    local byA = rosterIndex()
    local function known(a) return a and byA and byA[a] ~= nil end
    lastHeard[senderA] = ns.now()
    gone[senderA] = nil
    heardAs[senderA] = str(sender) -- GF-001-D16: the form the server knows them by
    pruneSession(ns.now())
    -- Only data comes by WHISPER (replies to our own requests).
    if channel == "WHISPER" and kind ~= "V" and kind ~= "B" and kind ~= "D" and kind ~= "X" then
        return "channel"
    end
    if channel == "WHISPER" then
        stats.whisperIn = stats.whisperIn + 1
        if whisperOff then noteWhisperOff(false) end -- GF-001-D17: they do arrive after all
    end
    -- Requests from 0.9.2+ end with the mark; an index carries it right after
    -- its item count (each part of a long index starts with that header).
    -- Marked senders get their data by WHISPER.
    if kind == "I" and fields[3] == Share.MARK then
        table.remove(fields, 3)
        capable[senderA] = ns.now()
    elseif (kind == "Q" or kind == "A" or kind == "G") and fields[#fields] == Share.MARK then
        table.remove(fields)
        capable[senderA] = ns.now()
    elseif kind == "Q" or kind == "A" or kind == "G" then
        -- GF-001-D16: a request without the mark wants its replies on GUILD
        -- (whispers do not reach them, or an old client).
        capable[senderA] = nil
    end

    if kind == "I" then
        local a = fields[1]
        if not known(a) then return "unknown-author" end
        local n = Share.unb36(fields[2])
        if not n then return "malformed" end
        handleIndex(senderA, a, n, { unpack(fields, 3) }, targetFor(senderA))
        return "ok"
    elseif kind == "Q" then
        local q, count, digest = fields[1], Share.unb36(fields[2]), fields[3]
        if not q or not count then return "malformed" end
        if not mayShare() then return "disabled" end
        -- GF-FIX-A (review 中-1): with this many replies still waiting, leave it to the others.
        if controlQueued >= Share.BUSY_CONTROL then return "busy" end
        local myCount, myDigest = Share.totalDigest()
        if myCount == 0 or (myCount == count and myDigest == digest) then return "same" end
        -- 0.10 requesters send bucket digests: answer only what differs.
        local theirs = fields[4] and fields[4]:match("^b([0-9a-z]+)$")
        local buckets = theirs and Share.differingBuckets(theirs) or nil
        later("catalog|" .. q, 2, 8, function() sendCatalog(q, buckets) end)
        return "ok"
    elseif kind == "C" then
        handleCatalog(fields)
        return "ok"
    elseif kind == "A" then
        if not mayShare() then return "disabled" end
        for _, a in ipairs(fields) do
            if known(a) and #Share.indexItems(a) > 0 then
                local mine = a == Share.selfAuthor()
                later("index|" .. a, mine and 0 or 2, mine and 1 or 6, function()
                    Share.sendIndex(a, (not mine) and ("index|" .. a) or nil)
                end)
            end
        end
        return "ok"
    elseif kind == "G" then
        if not mayShare() then return "disabled" end
        local to = targetFor(senderA)
        local own, others = {}, {}
        for _, item in ipairs(fields) do
            local a, g, t = item:match("^([^%.]+)%.([^%.]+)%.([0-9a-z]+)$")
            t = t and Share.unb36(t)
            local rec = a and Share.get(a, g)
            if rec and t and rec.t >= t and known(a) then
                local mine = a == Share.selfAuthor()
                if to then
                    table.insert(mine and own or others, { a = a, g = g })
                else
                    later("give|" .. recordKey(a, g), mine and 0 or 2, mine and 1 or 6,
                        function() Share.sendRecord(a, g) end)
                end
            end
        end
        -- The author answers about themselves first; other holders wait and
        -- skip what a claim (K) already covered.
        if #own > 0 then later("own|" .. senderA .. "|" .. item1(own), 0, 1, function() answer(to, own) end) end
        if #others > 0 then later("give|" .. senderA .. "|" .. item1(others), 2, 6, function() answer(to, others) end) end
        return "ok"
    elseif kind == "K" then
        local toA = fields[1]
        -- GF-FIX-A (review 低-2): keys only for members and groups we know.
        if not known(toA) then return "malformed" end
        local now = ns.now()
        for i = 2, #fields do
            local a, g = fields[i]:match("^([^%.]+)%.(.+)$")
            if a and known(a) and validGroup(g) then claimed[toA .. "|" .. recordKey(a, g)] = now end
        end
        return "claim"
    elseif kind == "V" then
        local a, g, t, h, v = fields[1], fields[2], Share.unb36(fields[3]), fields[4], table.concat(fields, "~", 5)
        if not known(a) then return "unknown-author" end
        if not t then return "malformed" end
        if guardOwn(senderA, a, g, t, h) then return "healed" end
        return onValue(senderA, a, g, t, h, v, channel)
    elseif kind == "B" then
        local a, g, t, h, n = fields[1], fields[2], Share.unb36(fields[3]), fields[4], Share.unb36(fields[5])
        if not known(a) or not t or not n or n < 1 or n > 64 then return "malformed" end
        local key = senderA .. "|" .. a .. "|" .. g .. "|" .. fields[3]
        partials[key] = { h = h, n = n, parts = {}, at = ns.now(), channel = channel }
        if channel == "GUILD" then
            cancel("give|" .. recordKey(a, g))
            cancel("push|" .. recordKey(a, g))
        end
        return "partial"
    elseif kind == "D" then
        local a, g, tRaw, part = fields[1], fields[2], fields[3], Share.unb36(fields[4])
        local key = senderA .. "|" .. str(a) .. "|" .. str(g) .. "|" .. str(tRaw)
        local p = partials[key]
        if not p or not part or part < 1 or part > p.n then return "malformed" end
        local now = ns.now()
        for k, other in pairs(partials) do
            if now - other.at > Share.PART_TIMEOUT then partials[k] = nil end
        end
        if not partials[key] then return "timeout" end
        p.parts[part] = table.concat(fields, "~", 5)
        for i = 1, p.n do if not p.parts[i] then return "partial" end end
        partials[key] = nil
        if guardOwn(senderA, a, g, Share.unb36(tRaw), p.h) then return "healed" end
        return onValue(senderA, a, g, Share.unb36(tRaw), p.h, table.concat(p.parts), p.channel)
    elseif kind == "X" then
        local a, g, t = fields[1], fields[2], Share.unb36(fields[3])
        if not known(a) or not t then return "malformed" end
        if channel == "GUILD" then cancel("push|" .. recordKey(a, g)) end
        if guardOwnTomb(senderA, a, g, t) then return "healed" end
        return Share.applyTomb(a, g, t) and "tomb" or "same"
    end
    return "unknown-type"
end

---------------------------------------------------------------------------
-- Old GFTK messages (Comm.lua, 0.8.x): the sender is the author.
---------------------------------------------------------------------------

-- d: decoded GFTK body. Returns true when any record was stored or confirmed.
function Share.fromV1(member, d)
    local a = member and member.guid and Share.authorOf(member.guid)
    if not a or type(d.capturedAt) ~= "number" then return false, "invalid" end
    -- GF-FIX-A (review 低-5): 0.8.x stamps its own computer's time(); never
    -- later than the realm's clock.
    d.capturedAt = math.min(d.capturedAt, Share.serverNow())
    local any, why = false, "older"
    local function try(g, v)
        if not v then return end
        local r = Share.offer(a, g, d.capturedAt, Share.hash(v), v, true, a)
        if r == "new" or r == "confirm" then any = true; Share.countIn(g) elseif r == "future" then why = "future" end
    end
    try("B", d.level and Share.encodeValue("B", d) or nil)
    try("P", d.professions and Share.encodeValue("P", d.professions) or nil)
    try("Z", d.location and Share.encodeValue("Z", d.location) or nil)
    return any, any and nil or why
end

---------------------------------------------------------------------------
-- A whispered member went offline (D12): the client prints "No player named
-- X is currently playing." Hide that line only for names we whispered in the
-- last Share.GONE_HIDE seconds, and drop whatever we still had queued for them.
---------------------------------------------------------------------------

local notFoundPattern
local function notFound()
    if notFoundPattern then return notFoundPattern end
    local fmt = type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and ERR_CHAT_PLAYER_NOT_FOUND_S
        or "No player named '%s' is currently playing."
    local i, j = fmt:find("%s", 1, true)
    if not i then return nil end
    local function lit(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    notFoundPattern = "^" .. lit(fmt:sub(1, i - 1)) .. "(.+)" .. lit(fmt:sub(j + 1)) .. "$"
    return notFoundPattern
end

-- The recent whisper target a name from the system line refers to, or nil.
local function whisperedTarget(name)
    local n = ns.keyName(name)
    local now = ns.now()
    for full, w in pairs(recentWhisper) do
        if now - w.at > Share.GONE_HIDE then
            recentWhisper[full] = nil
        elseif full == n or full:sub(1, #n + 1) == n .. "-" or n:sub(1, #full + 1) == full .. "-" then
            return full, w
        end
    end
    return nil
end

function Share.targetGone(a, name)
    gone[a or ""] = ns.now()
    if name and ns.Ledger then
        for _, l in ipairs(ns.Ledger.list) do l:dropTarget(name) end
    end
    for i = #queue, 1, -1 do
        if queue[i].to and queue[i].to.a == a then table.remove(queue, i); stats.dropped = stats.dropped + 1 end
    end
end

-- ChatFrame message filter: true hides the line.
function Share.systemFilter(_, _, text, ...)
    local pattern = notFound()
    local name = pattern and type(text) == "string" and text:match(pattern)
    if not name then return false, text, ... end
    local full, w = whisperedTarget(name)
    if not full then return false, text, ... end
    w.n = (w.n or 1) - 1 -- GF-001-D16: one line per whisper sent
    if w.n <= 0 then recentWhisper[full] = nil end
    stats.notFound = stats.notFound + 1
    -- GF-001-D16: maybe only this way of writing the name is unknown to the
    -- server: what is still queued for them goes to the next form.
    local m = w.a and Share.memberFor(w.a)
    if m then
        badForm[w.a] = badForm[w.a] or {}
        badForm[w.a][full] = ns.now()
        local nextName = usableForm(w.a, m)
        if nextName then
            for _, item in ipairs(queue) do
                if item.to and item.to.a == w.a then item.to = { a = w.a, name = nextName } end
            end
            -- The ledgers' queues stay: Share.whisperName picks the next form when they send.
            return true
        end
    end
    Share.targetGone(w.a, w.name or full)
    return true
end

function Share.register()
    ns.Comm.registerPrefix(Share.PREFIX) -- GF-001-D15: the result shows in 同步與診斷
    -- FA relocated.md: ChatFrame_AddMessageEventFilter is a Blizzard_Deprecated
    -- shim on Forever; ChatFrameUtil.AddMessageEventFilter is the current name.
    if not Share.filterAdded then
        local add = (type(ChatFrameUtil) == "table" and type(ChatFrameUtil.AddMessageEventFilter) == "function"
            and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
        if type(add) == "function" then
            ns.call(add, "CHAT_MSG_SYSTEM", Share.systemFilter)
            Share.filterAdded = true
        end
    end
end

-- GF-030-A (GF-REVIEW-13 R13-25): the guild changed in this session. What
-- waits to go and the catch-up state belong to the old guild; Init runs
-- Share.login again for the new one.
function Share.resetGuild()
    stats.dropped = stats.dropped + #queue
    queue, partials, indexParts, tagged, controlQueued = {}, {}, {}, {}, 0
    for k in pairs(pending) do pending[k] = "cancel" end
    qid, catalogParts, wantIndex, wantRecords = nil, {}, {}, {}
    recordCount, indexFor, indexByA, decodedCache = nil, nil, nil, {}
    digestCache, totalsCache = {}, {}
    for k in pairs(healFloor) do healFloor[k] = nil end
    heldSince = nil
end

-- Tests: forget session state (queue, timers' bookkeeping, partials).
function Share.resetSession()
    queue, partials, lastSent, indexParts = {}, {}, {}, {}
    capable, lastHeard, claimed, gone, recentWhisper, pushes = {}, {}, {}, {}, {}, {}
    heardAs, badForm, whisperOff, askedG, checkPending = {}, {}, false, {}, false -- GF-001-D16
    recordCount, indexFor, indexByA, decodedCache = nil, nil, nil, {}
    digestCache, totalsCache = {}, {}
    for k in pairs(pending) do pending[k] = nil end
    allowance, lastTick, draining = Share.ALLOWANCE, nil, false
    whisperGate.sent, whisperGate.pausedUntil, whisperGate.reason, whisperGate.pauses = {}, 0, nil, 0 -- GF-001-D28
    qid, catalogParts, wantIndex, wantRecords = nil, {}, {}, {}
    lastZoneAt, flushPending = nil, false
    for _, t in ipairs({ ownDue, quickAt, sentT }) do for k in pairs(t) do t[k] = nil end end -- GF-001-D25
    controlQueued, tagged, lastPrune = 0, {}, 0 -- GF-FIX-A
    for k in pairs(healFloor) do healFloor[k] = nil end
    heldSince = nil -- GF-030-A
    for k in pairs(stats) do stats[k] = 0 end
end
