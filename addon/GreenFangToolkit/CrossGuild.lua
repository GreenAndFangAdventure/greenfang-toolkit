-- CrossGuild (GF-035-A, contract docs/contracts/cross-guild.md X0): the
-- cross-guild layer's transport core. Everyone with the toolkit, any guild
-- or none, on one hidden channel; only the bank stays inside the guild
-- (D-030, D-031, D-032). This file is the transport and the shared rules;
-- the features (listings, tickets, orders, camp fires, ratings, recipes)
-- register their kinds here and keep their own files (X1 to X6).
--
-- Off by default (db.xg.cfg.on). While off nothing here runs: no channel,
-- no prefix, no events, no db.xg table; everything is as in 0.16.53.
--
-- Wire (prefix GFTKX, at most 250 bytes a message):
--   X1~<kind>~<field>~...           one message
--   X1~P~<id>~<part>~<parts>~<chunk> a long one cut in up to 8 parts
-- Fields are escaped with CrossGuild.esc; new fields only ever go last and
-- a reader ignores what it does not know. "@<author key>" as the first
-- field = only that author handles it.
-- Identity is the sender the server puts in CHAT_MSG_ADDON, nothing else
-- (contract §5): the author key is keyName(fullName(sender)).
--
-- Nothing a player can read is ever sent (D-024): addon messages only, on
-- a channel whose lines are hidden by chat filters; the chat frames'
-- channel lists are never changed (ChatFrame_RemoveChannel taints the chat
-- code, GF-020-C §2e). Not verified in game.

local _, ns = ...
local str, keyName = ns.str, ns.keyName

local XG = {}
ns.CrossGuild = XG

XG.PREFIX = "GFTKX"
XG.PROTO = "1"
XG.HEAD = "X" .. XG.PROTO
XG.MAX_BYTES = 250
XG.MAX_PARTS = 8
XG.PART_TIMEOUT = 30
XG.CHANNEL_BASE = "GFTKX" .. XG.PROTO
XG.SPARES = { "B", "C", "D", "E" }
-- A fixed string from the protocol version (contract §2.1). It keeps out
-- players who type the name by chance, nobody who reads this file: the
-- channel's content is never trusted.
XG.PASSWORD = "gftk" .. XG.PROTO .. "x"
XG.MAX_CHANNELS_DEFAULT = 10

-- Timing (contract §2.2, §2.6, §2.7; seconds).
XG.LOGIN_WAIT = 30         -- after login before joining
XG.UI_SETTLE = 10          -- CHANNEL_UI_UPDATE quiet this long
XG.JOIN_TRIES = 3          -- join attempts, XG.JOIN_RETRY apart
XG.JOIN_RETRY = 10
XG.CHECK_SEND = 3          -- the self check's H goes out this long after joining
XG.CHECK_WAIT = 30         -- and its echo must come within this
XG.FULL_MAIN = 600         -- NOT_ALLOWED: the main channel again after this
XG.FULL_SPARE = 300        -- a spare after this
XG.SILENT_RETRY = 300      -- no echo
XG.BAD_NAME = 86400        -- wrong password, banned, kicked, taken
XG.LEAVE_DELAY = 5         -- after the withdraws when switched off
XG.MAIN_RETRY = 600        -- on a spare: try the main channel again
XG.DOWN_RETRY = 600        -- every name failed
XG.FOREIGN_LIMIT = 100     -- other prefixes on our channel within XG.FOREIGN_WINDOW
XG.FOREIGN_WINDOW = 300
XG.SEND_GAP = 1            -- channel: one message a second
XG.RECIPE_GAP = 3
XG.RELAY_GAP = 5
XG.WHISPER_PER_MIN = 6
XG.INVALID_CHANNEL_PAUSE = 120 -- send result 7
XG.RETRY_MAX = 5           -- send results 3, 8, 11
XG.CHANGE_DELAY = 1
XG.HEARTBEAT = 900
XG.HELLO_EVERY = 900
XG.Q_GAP, XG.Q_GAP_BUSY, XG.Q_BUSY_AT = 300, 600, 100
XG.Q_DELAY_MIN, XG.Q_DELAY_MAX = 2, 20
XG.U_BUCKETS, XG.U_EVERY, XG.U_QUIET = 16, 60, 600
XG.U_DELAY_MIN, XG.U_DELAY_MAX = 2, 10
XG.MAINTAIN_EVERY = 60
XG.ONLINE = 300            -- heard within this = online (relay, §8)

-- Receiving (contract §2.6).
XG.DUP_WINDOW = 5
XG.KIND_GAP = 10           -- one full message of a kind per sender per 10 s
XG.PER_MIN = { data = 12, recipe = 20, relay = 10 }

-- Keeping (contract §5.3, §7.5, §8, §10).
XG.CHECK_KEEP = 7 * 86400
XG.WHO_MAX, XG.WHO_KEEP = 500, 7 * 86400
XG.GOT_MAX, XG.GOT_KEEP = 300, 5 * 86400
XG.RELAY_KEEP = 3 * 86400
XG.RELAY_MAX_AUTHORS = 20
XG.BLACK_MAX = 200
XG.NOTE_MAX = 40
XG.GUILD_MAX_CHARS = 24
XG.SEEN_KEEP = 365 * 86400
XG.PEND_KEEP = 5 * 86400
XG.FUTURE = 600
-- Strangers' open items kept per author (contract §10.2, D-030 補充 5).
XG.CAPS = { L = 10, T = 3, O = 5, F = 1 }

-- Send priority (contract §2.6): smaller goes first.
XG.PRIO = { camp = 1, withdraw = 1, data = 2, hello = 3, recipe = 4, relay = 5 }
-- Rate class of each kind on the receiving side.
local RECIPE_KINDS = { B = true, G = true, g = true, Y = true, Z = true, U = true }

XG.DEFAULTS = {
    on = false,
    scope = { L = "g", T = "g", O = "g" },
    camp = false,
    recipes = true,
    relay = true,
    filter = { g = true, o = true, n = true, b = false },
}
XG.SCOPE_KINDS = { "L", "T", "O" }

---------------------------------------------------------------------------
-- Session state (never saved)
---------------------------------------------------------------------------

local mem
local function resetMem()
    mem = {
        gen = 0, state = "off", loginAt = nil, uiAt = 0,
        queue = {}, wqueue = {}, seq = 0, lastSend = 0, lastRecipe = 0, lastRelay = 0,
        pauseUntil = 0, whispers = {}, pumping = false,
        partials = {}, recent = {}, rate = {}, foreign = {},
        lastSent = {}, sentVer = {}, sentEmpty = {}, changeQueued = {},
        lastHello = 0, lastQAnswer = 0, qAnswerQueued = false, lastU = 0, uHeard = {},
        relayHeard = {}, lastRelayRound = 0, whisperedAt = {},
        listeners = {}, joinTries = 0, fullNoticed = false,
    }
end
resetMem()
XG.random = function(a, b) return math.random(a, b) end

XG.stats = nil
function XG.resetStats()
    XG.stats = { sent = 0, parts = 0, whispers = 0, rx = 0, ok = 0, drop = {}, joins = 0, switches = 0,
        noteBlocked = 0, sendFail = 0 }
    return XG.stats
end
XG.resetStats()
local function drop(why)
    XG.stats.drop[why] = (XG.stats.drop[why] or 0) + 1
    return false, why
end

---------------------------------------------------------------------------
-- Registry: what the feature lines (X1 to X6) give the core
---------------------------------------------------------------------------

XG.kinds = {}
-- def (all optional):
--   snapshot = function() return { itemString, ... } end   newest first; my "不限定" items
--   parse    = function(itemString, msg) return id, rec, keepUntil end   an item from outside (nil = drop it)
--   onData   = function(author, msg) end   after a snapshot (or a relay) of this kind was stored
--   onMessage= function(msg) return result end   a kind that is not a snapshot (S, D, J, C, G, g, Y, Z)
--   cap      = strangers' items kept per author (XG.CAPS by default)
--   prio     = "camp" | "data" | "recipe" | ...   (send priority, default "data")
--   interval = heartbeat seconds (default XG.HEARTBEAT for snapshots; 0 = none)
--   minGap   = shortest time between two sends of this snapshot (seconds)
--   gate     = cfg key that must be true to send (camp, recipes)
--   relay    = true: may be relayed (contract §8: O and B only)
--   keepSameGuild = true: keep it from my own guild's members too
--   store    = "got" (default) or "rc"; maxAuthors for a store other than got
--   keep     = longest a received item is kept (default XG.GOT_KEEP)
--   noInstance = true: not sent inside an instance (camp fires)
--   hello    = function() return text end   (B only: the recipe summary in H)
--   whisper  = true: may arrive by whisper (G, g)
XG.RELAY_KINDS = { O = true, B = true }
function XG.register(kind, def)
    kind = str(kind)
    if not kind:match("^[A-Za-z]$") or kind == "P" or kind == "H" or kind == "Q" or kind == "U" or kind == "R" then
        return false, "reserved"
    end
    def = def or {}
    if def.relay and not XG.RELAY_KINDS[kind] then def.relay = nil end
    -- The switches of contract §1: recipes gate B, camp gates F.
    if def.gate == nil then def.gate = (kind == "B" and "recipes") or (kind == "F" and "camp") or nil end
    XG.kinds[kind] = def
    return true
end

-- Listeners: "seen"(key) any valid message from key; "hello"(key);
-- "offline"(key) a whisper came back 「找不到玩家」; "data"(kind, author);
-- "state"(state) the channel state changed; "cfg"(key) a setting changed.
function XG.on(event, fn)
    mem.listeners[event] = mem.listeners[event] or {}
    table.insert(mem.listeners[event], fn)
end
local function emit(event, ...)
    for _, fn in ipairs(mem.listeners[event] or {}) do pcall(fn, ...) end
end
XG.emit = emit

---------------------------------------------------------------------------
-- Encoding
---------------------------------------------------------------------------

function XG.esc(v)
    return (str(v):gsub("[%%~%^;=,|%z\1-\31\127]", function(c) return string.format("%%%02X", c:byte()) end))
end
function XG.unesc(v)
    return (str(v):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
local function b36(n) return ns.Share.b36(n) end
local function unb36(s) return ns.Share.unb36(s) end

local function split(s, sep)
    local out = {}
    if s == "" then return out end
    local i = 1
    while true do
        local j = s:find(sep, i, true)
        if not j then out[#out + 1] = s:sub(i); break end
        out[#out + 1] = s:sub(i, j - 1)
        i = j + 1
    end
    return out
end
XG.split = split

function XG.encode(kind, fields)
    local t = { XG.HEAD, kind }
    for _, f in ipairs(fields or {}) do t[#t + 1] = str(f) end
    return table.concat(t, "~")
end

-- One message or its parts; nil when it would need more than MAX_PARTS.
function XG.cut(text, msgID)
    if #text <= XG.MAX_BYTES then return { text } end
    local body = text:sub(#XG.HEAD + 2)
    local room = XG.MAX_BYTES - #string.format("%s~P~%s~%d~%d~", XG.HEAD, msgID, XG.MAX_PARTS, XG.MAX_PARTS)
    local chunks, i = {}, 1
    while i <= #body do
        local j = math.min(#body, i + room - 1)
        while j < #body and j > i do
            local b = body:byte(j + 1)
            if b < 0x80 or b >= 0xC0 then break end
            j = j - 1
        end
        chunks[#chunks + 1] = body:sub(i, j)
        i = j + 1
    end
    if #chunks > XG.MAX_PARTS then return nil end
    local out = {}
    for n, c in ipairs(chunks) do
        out[n] = string.format("%s~P~%s~%d~%d~%s", XG.HEAD, msgID, n, #chunks, c)
    end
    return out
end

-- Characters (not bytes) of a UTF-8 string.
local function chars(s)
    local n = 0
    for i = 1, #s do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then n = n + 1 end
    end
    return n
end
local function cutChars(s, max)
    local n, i = 0, 1
    while i <= #s do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then
            n = n + 1
            if n > max then return s:sub(1, i - 1) end
        end
        i = i + 1
    end
    return s
end
XG.chars, XG.cutChars = chars, cutChars

---------------------------------------------------------------------------
-- Saved data: GreenFangToolkitDB.xg (contract §10.4). Made only when
-- something is written (the switch turned on, a black list entry); while
-- the switch was never on there is no such table.
---------------------------------------------------------------------------

local SUBTABLES = { "cfg", "own", "got", "who", "black", "rc", "rl", "seen", "pend", "ch" }
function XG.store(create)
    local db = ns.db
    if not db then return nil end
    if type(db.xg) ~= "table" then
        if not create then return nil end
        db.xg = { v = 1 }
    end
    local x = db.xg
    for _, k in ipairs(SUBTABLES) do if type(x[k]) ~= "table" then x[k] = {} end end
    return x
end

local function cfgRaw()
    local x = ns.db and type(ns.db.xg) == "table" and ns.db.xg or nil
    return x and type(x.cfg) == "table" and x.cfg or nil
end

-- A setting, with its default. Sub-tables (scope, filter) come back merged.
function XG.get(key)
    local c = cfgRaw()
    local d = XG.DEFAULTS[key]
    local v = c and c[key]
    if type(d) == "table" then
        local out = {}
        for k, dv in pairs(d) do
            local cv
            if type(v) == "table" then cv = v[k] end
            if cv == nil then out[k] = dv else out[k] = cv end
        end
        return out
    end
    if v == nil then return d end
    return v
end

function XG.isOn() return XG.get("on") == true end
-- On, and not stopped for this session (INVALID_NAME).
function XG.active() return XG.isOn() and mem.state ~= "disabled" end

---------------------------------------------------------------------------
-- Identity (contract §5)
---------------------------------------------------------------------------

function XG.fullName(sender)
    if ns.Comm.fullName then return ns.Comm.fullName(sender) end
    return str(sender)
end
-- The author key of a sender: keyName(fullName(sender)).
function XG.keyOf(sender) return keyName(XG.fullName(sender)) end

local function whoOf(key)
    local x = XG.store(false)
    return x and x.who[key] or nil
end

-- The short name to show ("名字 姓氏"), from the sender as the server gave it.
function XG.short(key)
    local w = whoOf(key)
    return ns.shortName(w and w.n or key)
end

-- My own key: learnt from my echo (the server's form of my name), else built.
function XG.myKey()
    if mem.myKey then return mem.myKey end
    local guid = ns.selfGUID()
    local full = guid and ns.Data and ns.Data.fullName and ns.Data.fullName(guid) or nil
    if not full or full == "" then full = str((ns.call(UnitName, "player"))) end
    if full == "" then return nil end
    return XG.keyOf(full)
end

function XG.isMe(key)
    if key == nil then return false end
    if mem.myKey and key == mem.myKey then return true end
    return ns.Comm.isSelf and ns.Comm.isSelf(key) or false
end

-- In my guild's roster (only while I am in a guild).
function XG.sameGuild(key)
    if ns.guildState() ~= "guild" then return false end
    return ns.Comm.memberFor(key) ~= nil
end

-- { key, short, class = "g"|"o"|"n"|"u", claimed, check = "ok"|"bad"|nil,
--   notInRoster, lastHeard, black }
function XG.identity(key)
    local w = whoOf(key)
    local id = { key = key, short = XG.short(key), lastHeard = w and w.at or nil }
    if XG.sameGuild(key) then
        id.class = "g"
    elseif not (w and w.h) then
        id.class = "u"
    elseif str(w.g) ~= "" then
        id.class, id.claimed = "o", w.g
    else
        id.class = "n"
    end
    if id.class ~= "g" and id.claimed and id.claimed == ns.currentGuildName() then id.notInRoster = true end
    if id.class ~= "g" and w and w.h and type(w.chk) == "table" and ns.now() - (w.chk.at or 0) < XG.CHECK_KEEP then
        id.check = (str(w.chk.g) == str(w.g)) and "ok" or "bad"
        id.real = w.chk.g
    end
    id.black = XG.isBlack(key)
    return id
end

-- What the source tag says, and its colour name (ns.COLOR).
function XG.label(key, relayedBy)
    local id = XG.identity(key)
    local text, color
    if id.class == "g" then
        text, color = "同公會", "good"
    elseif id.check == "bad" then
        text, color = id.claimed and ("自稱：" .. id.claimed .. "，公會不符") or "自稱沒有公會，公會不符", "bad"
    elseif id.class == "o" and id.notInRoster then
        text, color = "自稱：" .. id.claimed .. "（不在名冊上）", "warn"
    elseif id.class == "o" then
        text = id.check == "ok" and ("其他公會（已核對：" .. id.claimed .. "）") or ("其他公會（自稱：" .. id.claimed .. "）")
        color = "warn"
    elseif id.class == "n" then
        text, color = id.check == "ok" and "沒有公會（已核對）" or "沒有公會", "muted"
    else
        text, color = "未知", "muted"
    end
    if id.black then text, color = "黑名單｜" .. text, "bad" end
    if relayedBy then
        text = text .. "｜轉述，未經本人確認（" .. XG.short(relayedBy) .. "）"
        if not id.black then color = "disabled" end
    end
    return text, color, id
end

-- Seconds since anything was heard from key, or nil.
function XG.lastHeard(key)
    local w = whoOf(key)
    return w and w.at or nil
end
function XG.online(key)
    local t = XG.lastHeard(key)
    return t ~= nil and ns.now() - t < XG.ONLINE
end

---------------------------------------------------------------------------
-- Black list (contract §10.1), filter (§1), notes (§10.3)
---------------------------------------------------------------------------

local function ignoredByGame(key)
    local short = ns.shortName(XG.short(key))
    local w = whoOf(key)
    local names = { short, w and w.n or nil }
    local fns = {}
    if type(C_FriendList) == "table" and type(C_FriendList.IsIgnored) == "function" then fns[#fns + 1] = C_FriendList.IsIgnored end
    if type(IsIgnored) == "function" then fns[#fns + 1] = IsIgnored end
    for _, fn in ipairs(fns) do
        for _, n in ipairs(names) do
            if n and n ~= "" then
                local okCall, r = pcall(fn, n)
                if okCall and r == true then return true end
            end
        end
    end
    return false
end

-- On my list (and not in my guild now), or ignored in the game.
function XG.isBlack(key)
    if key == nil then return false end
    local x = XG.store(false)
    if x and x.black[key] and not XG.sameGuild(key) then return true end
    return ignoredByGame(key)
end

-- Only people outside my guild (D-032 第 2 點). Returns true or false, why.
function XG.addBlack(key, note)
    key = str(key)
    if key == "" then return false, "no-key" end
    if XG.sameGuild(key) then return false, "same-guild" end
    if XG.isMe(key) then return false, "self" end
    local x = XG.store(true)
    if not x.black[key] then
        local n = 0
        for _ in pairs(x.black) do n = n + 1 end
        if n >= XG.BLACK_MAX then return false, "full" end
    end
    local text = cutChars(ns.cleanText(note, 400), XG.NOTE_MAX)
    x.black[key] = { at = ns.now(), note = text ~= "" and text or nil, n = (whoOf(key) or {}).n }
    emit("cfg", "black")
    return true
end
function XG.setBlackNote(key, note)
    local x = XG.store(false)
    if not (x and x.black[key]) then return false end
    local text = cutChars(ns.cleanText(note, 400), XG.NOTE_MAX)
    x.black[key].note = text ~= "" and text or nil
    emit("cfg", "black")
    return true
end
function XG.removeBlack(key)
    local x = XG.store(false)
    if not (x and x.black[key]) then return false end
    mem.lastBlack = { key = key, e = x.black[key], at = ns.now() }
    x.black[key] = nil
    emit("cfg", "black")
    return true
end
-- 5 seconds to take the last removal back (contract §11).
XG.UNDO = 5
function XG.undoRemoveBlack()
    local u = mem.lastBlack
    if not u or ns.now() - u.at > XG.UNDO then return false end
    mem.lastBlack = nil
    XG.store(true).black[u.key] = u.e
    emit("cfg", "black")
    return true
end
-- { { key, short, note, at, inGuild }, ... } newest first.
function XG.blackList()
    local out = {}
    local x = XG.store(false)
    if not x then return out end
    for k, e in pairs(x.black) do
        out[#out + 1] = { key = k, short = ns.shortName(e.n or k), note = e.note, at = e.at, inGuild = XG.sameGuild(k) }
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

-- The filter's class of a key: g, o or n (unknown counts as n).
function XG.filterClass(key)
    local c = XG.identity(key).class
    return c == "u" and "n" or c
end
-- Does key pass the filter (contract §1, §10.1)?
function XG.passes(key, relayedBy)
    local f = XG.get("filter")
    local id = XG.identity(key)
    local c = id.class == "u" and "n" or id.class
    if not f[c] then return false end
    if (id.black or (relayedBy and XG.isBlack(relayedBy))) and not f.b then return false end
    return true
end

-- Notes from outside (and mine before they go out): 40 characters, no web
-- addresses, gold selling or power levelling. Returns the cleaned text or
-- nil, why. Nothing is rewritten: a blocked note blocks its whole item.
local URL_WORDS = { "http", "www", "://", ".com", ".net", ".org", ".tw", ".cn", ".gg", "點com", "dotcom", "discord" }
local BAD_WORDS = { "賣金", "卖金", "收金", "金幣", "金币", "g幣", "代練", "代练", "代打", "代刷", "代儲", "代储",
    "代農", "工作室", "微信", "wechat", "qq", "vx", "加賴", "加line", "wtsgold", "wtbgold", "goldsell",
    "cheapgold", "powerlevel" }
-- ASCII only (PM19 from X1): %s and lower() follow the C locale, which can
-- take a UTF-8 byte (「加」's 0xA0 as a space, 0x8A lowered) and break the
-- text. Only these bytes are dropped, only A-Z is lowered, by byte value.
local function lowerByte(c) return string.char(c:byte() + 32) end
local function normalize(s)
    s = s:gsub("\239\188([\129-\191])", function(c) return string.char(c:byte() - 0x60) end)
    s = s:gsub("\239\189([\128-\158])", function(c) return string.char(c:byte() - 0x20) end)
    s = s:gsub("\227\128\128", ""):gsub("[ \t\r\n\v\f]", "")
    return (s:gsub("[A-Z]", lowerByte))
end
XG.normalize = normalize
function XG.noteCheck(text)
    local s = ns.cleanText(text, 400)
    if s == "" then return "" end
    if chars(s) > XG.NOTE_MAX then return nil, "long" end
    local n = normalize(s)
    for _, w in ipairs(URL_WORDS) do if n:find(w, 1, true) then return nil, "url" end end
    local bare = n:gsub("[%.%-_%*/\\,:;'\"`~%+]", ""):gsub("\227\128[\129\130]", ""):gsub("\239\188\140", "")
    for _, w in ipairs(BAD_WORDS) do
        if bare:find(w, 1, true) or n:find(w, 1, true) then return nil, "word" end
    end
    return s
end
-- For receivers: the note, or nil (and counted) when it must not be shown.
function XG.note(text)
    local s, why = XG.noteCheck(text)
    if not s then XG.stats.noteBlocked = XG.stats.noteBlocked + 1; drop("note-" .. why) end
    return s
end

---------------------------------------------------------------------------
-- Settings (contract §1)
---------------------------------------------------------------------------

function XG.set(key, value)
    if key == "on" then return XG.setOn(value) end
    local x = XG.store(true)
    x.cfg[key] = value
    if key == "relay" and value == false then x.rl = {} end
    if (key == "recipes" or key == "camp") then
        for kind, def in pairs(XG.kinds) do if def.gate == key then XG.changed(kind) end end
    end
    emit("cfg", key)
    return true
end
function XG.setFilter(k, v)
    local x = XG.store(true)
    x.cfg.filter = XG.get("filter")
    x.cfg.filter[k] = v and true or false
    emit("cfg", "filter")
    return true
end
-- "g" (only in the guild) or "x" (anyone) for a new L, T or O. Without a
-- guild always "x" (D-030 補充).
function XG.defaultScope(kind)
    if ns.guildState() == "none" then return "x" end
    return XG.get("scope")[kind] == "x" and "x" or "g"
end
function XG.setScope(kind, v)
    local x = XG.store(true)
    x.cfg.scope = XG.get("scope")
    x.cfg.scope[kind] = v == "x" and "x" or "g"
    emit("cfg", "scope")
    return true
end

---------------------------------------------------------------------------
-- Channel (contract §2.1 to §2.3)
---------------------------------------------------------------------------

-- E (PvE), P, R, H; E when it cannot be read (not verified in game).
function XG.realmType()
    if ns.Config and type(ns.Config.xgRealmType) == "string" then return ns.Config.xgRealmType end
    if type(C_GameRules) == "table" and type(C_GameRules.IsHardcoreActive) == "function" then
        local okCall, r = pcall(C_GameRules.IsHardcoreActive)
        if okCall and r == true then return "H" end
    end
    return "E"
end
function XG.channelNames()
    local main = XG.CHANNEL_BASE .. XG.realmType()
    local list = { main }
    for _, s in ipairs(XG.SPARES) do list[#list + 1] = main .. s end
    return list
end

-- "4. GFTKX1E" / "GFTKX1E" -> "gftkx1e".
local function baseName(v)
    if type(v) ~= "string" or ns.isSecret(v) then return nil end
    return (v:gsub("^%d+%.%s*", ""):lower())
end
-- Any of our names (current or not): the chat filters hide all of them.
local function isOurName(v)
    local b = baseName(v)
    return b ~= nil and b:find("^" .. XG.CHANNEL_BASE:lower()) ~= nil
end
XG.isOurName = isOurName
-- The channel name among an event's arguments (4 and 9), when it is ours.
local function channelArg(...)
    for _, i in ipairs({ 4, 9, 8, 5 }) do
        local v = select(i, ...)
        if isOurName(v) then return baseName(v) end
    end
    return nil
end
XG.channelArg = channelArg

local function channelID(name)
    if not name or type(GetChannelName) ~= "function" then return nil end
    local okCall, id = pcall(GetChannelName, name)
    id = okCall and ns.num(id) or nil
    return (id and id > 0) and id or nil
end
XG.channelID = channelID

local function channelCount()
    if type(GetChannelList) ~= "function" then return 0 end
    local r = { pcall(GetChannelList) }
    if not r[1] then return 0 end
    local n = 0
    -- (id, name, disabled) for each channel.
    for i = 2, #r, 3 do if r[i] ~= nil then n = n + 1 end end
    return n
end
XG.channelCount = channelCount
function XG.maxChannels()
    local m = ns.num(rawget(_G, "MAX_WINDOW_CHANNELS")) or ns.num(rawget(_G, "MAX_CHANNEL_BUTTONS"))
    return m or XG.MAX_CHANNELS_DEFAULT
end

local function chStore() return XG.store(true).ch end
local function badUntil(name)
    local x = XG.store(false)
    local b = x and x.ch.bad and x.ch.bad[name:lower()]
    if type(b) == "table" and (b.untilAt or 0) > ns.now() then return b end
    return nil
end
-- Do not try name again for secs; why is kept for 同步與診斷.
function XG.markBad(name, secs, why)
    local ch = chStore()
    ch.bad = ch.bad or {}
    ch.bad[name:lower()] = { untilAt = ns.now() + secs, why = why }
end

local function setState(s, hint)
    local changed = mem.state ~= s
    mem.state, mem.hint = s, hint
    if changed then emit("state", s) end
end

local function leave(name)
    if not name then return end
    if type(LeaveChannelByName) == "function" then pcall(LeaveChannelByName, name) end
end

-- Chat filters (installed once, the first time the switch is on): our
-- channel's lines and notices never show. Nothing else is touched.
local filtersOn = false
local HIDE_EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER",
    "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }
XG.HIDE_EVENTS = HIDE_EVENTS
local function addFilter(event, fn)
    local add = (type(ChatFrameUtil) == "table" and type(ChatFrameUtil.AddMessageEventFilter) == "function"
        and ChatFrameUtil.AddMessageEventFilter) or rawget(_G, "ChatFrame_AddMessageEventFilter")
    if type(add) ~= "function" then return false end
    return (pcall(add, event, fn))
end
function XG.chatFilter(_, _, ...) return channelArg(...) ~= nil end
-- 「找不到玩家」 for a name we whispered in the last 3 minutes.
local notFoundPattern
local function notFoundName(text)
    if type(text) ~= "string" or ns.isSecret(text) then return nil end
    if not notFoundPattern then
        local fmt = type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and ERR_CHAT_PLAYER_NOT_FOUND_S
            or "No player named '%s' is currently playing."
        local i, j = fmt:find("%s", 1, true)
        if not i then return nil end
        local function lit(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
        notFoundPattern = "^" .. lit(fmt:sub(1, i - 1)) .. "(.+)" .. lit(fmt:sub(j + 1)) .. "$"
    end
    return text:match(notFoundPattern)
end
local function whisperedKey(name)
    local n = keyName(name)
    local now = ns.now()
    for k, at in pairs(mem.whisperedAt) do
        if now - at > 180 then mem.whisperedAt[k] = nil
        elseif k == n or k == XG.keyOf(name) or k:sub(1, #n + 1) == n .. "-" then return k end
    end
    return nil
end
function XG.systemFilter(_, _, text)
    local name = notFoundName(text)
    if not name then return false end
    local k = whisperedKey(name)
    if not k then return false end
    emit("offline", k)
    return true
end
local function installFilters()
    if filtersOn then return end
    for _, e in ipairs(HIDE_EVENTS) do if addFilter(e, XG.chatFilter) then filtersOn = true end end
    addFilter("CHAT_MSG_SYSTEM", XG.systemFilter)
end

---------------------------------------------------------------------------
-- Events (registered only while the switch is on)
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
XG.frame = frame
XG.EVENTS = { "CHANNEL_UI_UPDATE", "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER",
    "CHAT_MSG_ADDON", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE",
    "PLAYER_REGEN_ENABLED" }
local eventsOn = false
local function registerEvents(on)
    if on == eventsOn then return end
    eventsOn = on
    for _, e in ipairs(XG.EVENTS) do
        if on then pcall(frame.RegisterEvent, frame, e) else pcall(frame.UnregisterEvent, frame, e) end
    end
end
XG.eventsOn = function() return eventsOn end

---------------------------------------------------------------------------
-- Sending (contract §2.4 to §2.7)
---------------------------------------------------------------------------

local pump -- below

local function schedulePump(delay)
    if mem.pumping then return end
    mem.pumping = true
    local gen = mem.gen
    ns.after(delay or XG.SEND_GAP, function()
        if gen ~= mem.gen then return end
        mem.pumping = false
        pump()
    end)
end

local function enqueue(e)
    mem.seq = mem.seq + 1
    e.seq = mem.seq
    e.tries = e.tries or 0
    local q = e.whisper and mem.wqueue or mem.queue
    if e.dedupe then
        for i = #q, 1, -1 do if q[i].dedupe == e.dedupe and not q[i].parts then table.remove(q, i) end end
    end
    q[#q + 1] = e
    schedulePump(0)
    return true
end
XG.queue = function() return mem.queue, mem.wqueue end

local msgCounter = 0
local function newMsgID()
    msgCounter = msgCounter + 1
    return string.format("%x%x", math.floor(ns.now()) % 0x10000, msgCounter % 0x100)
end

local function sendRaw(text, chatType, target)
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return "no-api" end
    local r = ns.call(C_ChatInfo.SendAddonMessage, XG.PREFIX, text, chatType, target)
    if ns.Comm.noteSend then ns.Comm.noteSend(XG.PREFIX, r) end
    return r
end
local function sendOK(r) return r == nil or r == 0 or r == true end

local function channelReady()
    return mem.state == "ok" or mem.state == "check"
end

local function inInstance() return ns.call(IsInInstance) == true end

-- The next queued item that may go now, or nil.
local function nextItem(q, now)
    local best, bi
    for i, e in ipairs(q) do
        local okNow = true
        if ns.inCombat() and not e.combatOK then okNow = false end
        if e.cls == "recipe" and now - mem.lastRecipe < XG.RECIPE_GAP and not e.parts then okNow = false end
        if e.cls == "relay" and now - mem.lastRelay < XG.RELAY_GAP and not e.parts then okNow = false end
        if mem.state == "check" and not e.check then okNow = false end
        if okNow and (not best or e.prio < best.prio or (e.prio == best.prio and e.seq < best.seq)) then best, bi = e, i end
    end
    return best, bi
end

local function build(e)
    if e.parts then return true end
    local text = e.text
    if e.build then text = e.build() end
    if not text then return false end
    local parts = XG.cut(text, newMsgID())
    if not parts then XG.stats.drop["too-long"] = (XG.stats.drop["too-long"] or 0) + 1; return false end
    e.parts, e.at = parts, 1
    return true
end

local function afterResult(q, i, e, r, now)
    if sendOK(r) then
        XG.stats.parts = XG.stats.parts + 1
        e.at = e.at + 1
        if e.at > #e.parts then
            table.remove(q, i)
            XG.stats.sent = XG.stats.sent + 1
            if e.cls == "recipe" then mem.lastRecipe = now end
            if e.cls == "relay" then mem.lastRelay = now end
            if e.done then pcall(e.done) end
        end
        return
    end
    XG.stats.sendFail = XG.stats.sendFail + 1
    if r == 7 then
        mem.pauseUntil = now + XG.INVALID_CHANNEL_PAUSE
    elseif r == 3 or r == 8 or r == 11 then
        e.tries = e.tries + 1
        if e.tries > XG.RETRY_MAX then table.remove(q, i) end
    else
        table.remove(q, i)
    end
end

pump = function()
    if not XG.active() and not mem.stopping then return end
    local now = ns.now()
    -- The channel: one message a second.
    if (channelReady() or mem.stopping) and now >= mem.pauseUntil and #mem.queue > 0 and now - mem.lastSend >= XG.SEND_GAP then
        local e, i = nextItem(mem.queue, now)
        while e and not build(e) do
            table.remove(mem.queue, i)
            e, i = nextItem(mem.queue, now)
        end
        if e then
            local id = channelID(mem.channel or mem.stopName)
            if not id then
                if mem.stopping then mem.queue = {} else XG.lost() end
            else
                local r = sendRaw(e.parts[e.at], "CHANNEL", id)
                mem.lastSend = now
                afterResult(mem.queue, i, e, r, now)
            end
        end
    end
    -- Whispers: six a minute (the server's whisper budget is shared with the guild layer).
    if #mem.wqueue > 0 and not ns.inCombat() then
        local recent = {}
        for _, t in ipairs(mem.whispers) do if now - t < 60 then recent[#recent + 1] = t end end
        mem.whispers = recent
        if #recent < XG.WHISPER_PER_MIN then
            local e, i = nextItem(mem.wqueue, now)
            while e and not build(e) do
                table.remove(mem.wqueue, i)
                e, i = nextItem(mem.wqueue, now)
            end
            if e then
                local r = sendRaw(e.parts[e.at], "WHISPER", e.whisper)
                mem.whispers[#mem.whispers + 1] = now
                mem.whisperedAt[XG.keyOf(e.whisper)] = now
                XG.stats.whispers = XG.stats.whispers + 1
                afterResult(mem.wqueue, i, e, r, now)
            end
        end
    end
    if #mem.queue > 0 or #mem.wqueue > 0 then
        local wait = XG.SEND_GAP
        if now < mem.pauseUntil then wait = mem.pauseUntil - now end
        schedulePump(wait)
    end
end
XG.pump = function() mem.pumping = false; pump() end

-- One message (a kind that is not a snapshot). opts:
--   to = author key  ("@key" goes first; only that author handles it)
--   whisper = true   (to = the author's key; sent as an addon whisper)
--   prio = "data" | "camp" | "hello" | "recipe" | "relay"
--   dedupe = text    (a queued message with the same text is replaced)
-- Returns true or false, why.
function XG.send(kind, fields, opts)
    opts = opts or {}
    if not XG.active() then return false, "off" end
    local f = {}
    if opts.to then f[1] = "@" .. XG.esc(opts.to) end
    for _, v in ipairs(fields or {}) do f[#f + 1] = v end
    local text = XG.encode(kind, f)
    local prio = opts.prio or (XG.kinds[kind] and XG.kinds[kind].prio) or (RECIPE_KINDS[kind] and "recipe") or "data"
    local e = { text = text, prio = XG.PRIO[prio] or XG.PRIO.data, dedupe = opts.dedupe,
        cls = (prio == "recipe" or prio == "relay") and prio or nil, combatOK = opts.combatOK }
    if opts.whisper then
        local w = opts.to and whoOf(opts.to)
        local target = w and w.n or opts.target
        if not target then return false, "no-target" end
        e.whisper = target
    end
    return enqueue(e)
end

-- My snapshot of kind as text (items trimmed to the cap and the part limit).
local function snapshotText(kind, empty)
    local def = XG.kinds[kind]
    local items = {}
    if not empty and def and def.snapshot and (not def.gate or XG.get(def.gate)) then
        local okCall, list = pcall(def.snapshot)
        if okCall and type(list) == "table" then items = list end
    end
    local cap = (def and def.cap) or XG.CAPS[kind]
    local n = #items
    if cap and n > cap then n = cap end
    local ver = math.max(ns.Share.serverNow(), (mem.sentVer[kind] or 0) + 1)
    while true do
        local text = XG.encode(kind, { b36(ver), table.concat(items, "^", 1, n) })
        if XG.cut(text, "ffff") or n == 0 then
            return text, ver, n
        end
        n = n - 1
    end
end
XG.snapshotText = snapshotText

local function queueSnapshot(kind, opts)
    opts = opts or {}
    local def = XG.kinds[kind] or {}
    local prio = opts.empty and "withdraw" or (def.prio or "data")
    if opts.prio then prio = opts.prio end
    return enqueue({
        prio = XG.PRIO[prio] or XG.PRIO.data, dedupe = "snap:" .. kind,
        cls = (prio == "recipe") and "recipe" or nil,
        combatOK = opts.empty and prio == "withdraw" and kind == "F",
        build = function()
            if not opts.empty and def.noInstance and inInstance() then return nil end
            local text, ver, n = snapshotText(kind, opts.empty)
            -- Nothing to say and nothing to withdraw (never sent anything, or already empty).
            if n == 0 and mem.sentEmpty[kind] ~= false and not opts.empty then return nil end
            mem.sentVer[kind], mem.lastSent[kind] = ver, ns.now()
            mem.sentEmpty[kind] = (n == 0)
            return text
        end,
    })
end

-- My items of kind changed: a new snapshot within a second (coalesced).
function XG.changed(kind)
    if not XG.active() then return false end
    if mem.changeQueued[kind] then return true end
    mem.changeQueued[kind] = true
    local gen = mem.gen
    local def = XG.kinds[kind] or {}
    local wait = XG.CHANGE_DELAY
    if def.minGap and mem.lastSent[kind] then
        wait = math.max(wait, def.minGap - (ns.now() - mem.lastSent[kind]))
    end
    ns.after(wait, function()
        if gen ~= mem.gen then return end
        mem.changeQueued[kind] = nil
        queueSnapshot(kind)
    end)
    return true
end

local function versionsText()
    local t = {}
    for kind, v in pairs(mem.sentVer) do
        if mem.sentEmpty[kind] == false then t[#t + 1] = kind .. ":" .. b36(v) end
    end
    table.sort(t)
    return table.concat(t, ",")
end

local function helloText()
    local guild = ns.currentGuildName() or ""
    guild = cutChars(ns.cleanText(guild, 200), XG.GUILD_MAX_CHARS)
    local rs = ""
    local b = XG.kinds.B
    if b and b.hello and XG.get("recipes") then
        local okCall, s = pcall(b.hello)
        if okCall and type(s) == "string" then rs = s end
    end
    return XG.encode("H", { XG.PROTO, XG.esc(ns.VERSION), XG.esc(guild), versionsText(), rs })
end

function XG.sendHello(check)
    mem.lastHello = ns.now()
    return enqueue({ prio = XG.PRIO.hello, dedupe = "hello", check = check, build = helloText })
end

local function sendAllSnapshots(prio)
    for kind, def in pairs(XG.kinds) do
        if def.snapshot then queueSnapshot(kind, { prio = prio }) end
    end
end

---------------------------------------------------------------------------
-- Joining, switching, leaving (contract §2.2, GF-032-A §2j self check)
---------------------------------------------------------------------------

local tryJoin -- below

local function candidates()
    local out = {}
    for _, n in ipairs(XG.channelNames()) do
        if not badUntil(n) then out[#out + 1] = n end
    end
    return out
end

local function earliestRetry()
    local x = XG.store(false)
    local t
    for _, n in ipairs(XG.channelNames()) do
        local b = x and x.ch.bad and x.ch.bad[n:lower()]
        if b and b.untilAt and (not t or b.untilAt < t) then t = b.untilAt end
    end
    return t
end

local function later(delay, fn)
    local gen = mem.gen
    ns.after(delay, function() if gen == mem.gen and XG.active() then fn() end end)
end

-- Give up on the current name for secs and go to the next one.
function XG.switchFrom(name, secs, why)
    if name then
        XG.markBad(name, secs, why)
        leave(name)
        XG.stats.switches = XG.stats.switches + 1
    end
    mem.channel, mem.joining = nil, nil
    mem.gen = mem.gen + 1 -- the old name's timers stop here
    mem.pumping = false
    setState("waiting")
    later(1, tryJoin)
end

local function onJoined(name)
    if mem.joining ~= name then return end
    mem.joining, mem.channel = nil, name
    mem.joinedAt = ns.now()
    XG.stats.joins = XG.stats.joins + 1
    local main = XG.channelNames()[1]
    mem.spare = (name:lower() ~= main:lower())
    if mem.spare then
        local ch = chStore()
        ch.lastSpareAt = ns.now()
    end
    setState("check")
    -- The self check: our own H must come back (GF-032-A §2j).
    later(XG.CHECK_SEND, function() XG.sendHello(true) end)
    later(XG.CHECK_SEND + XG.CHECK_WAIT, function()
        if mem.state == "check" and mem.channel == name then XG.switchFrom(name, XG.SILENT_RETRY, "silent") end
    end)
end
XG.onJoined = onJoined

local function heardEcho()
    if mem.state ~= "check" then return end
    setState("ok", mem.spare and "spare" or nil)
    mem.lastHello = ns.now()
    -- Joined: ask the others to send theirs again, then everything of mine.
    enqueue({ prio = XG.PRIO.hello, text = XG.encode("Q", { b36(XG.random(1, 0xFFFFFF)) }) })
    sendAllSnapshots()
end

tryJoin = function()
    if not XG.active() then return end
    if mem.channel or mem.joining then return end
    local now = ns.now()
    local loginAt = mem.loginAt or now
    local readyAt = math.max(loginAt + XG.LOGIN_WAIT, (mem.uiAt or 0) + XG.UI_SETTLE)
    if now < readyAt or ns.inCombat() then
        setState("waiting")
        later(math.max(1, math.min(5, readyAt - now)), tryJoin)
        return
    end
    if channelCount() >= XG.maxChannels() then
        setState("full", "full")
        return -- CHANNEL_UI_UPDATE tries again
    end
    local list = candidates()
    if #list == 0 then
        setState("down", "down")
        local t = earliestRetry()
        later(math.max(5, math.min(XG.DOWN_RETRY, (t or now + XG.DOWN_RETRY) - now)), tryJoin)
        return
    end
    local name = list[1]
    if type(JoinTemporaryChannel) ~= "function" and type(JoinChannelByName) ~= "function" then
        setState("down", "no-api")
        return
    end
    if mem.joinName ~= name then mem.joinTries = 0 end
    mem.joinName, mem.joining, mem.joinTries = name, name, mem.joinTries + 1
    setState("joining")
    installFilters()
    local join = type(JoinTemporaryChannel) == "function" and JoinTemporaryChannel or JoinChannelByName
    pcall(join, name, XG.PASSWORD)
    -- The notice may not come: look for the channel itself.
    later(2, function()
        if mem.joining == name and channelID(name) then onJoined(name) end
    end)
    later(XG.JOIN_RETRY, function()
        if mem.joining ~= name then return end
        if mem.joinTries >= XG.JOIN_TRIES then
            mem.joinTries = 0
            XG.switchFrom(name, XG.SILENT_RETRY, "no-join")
        else
            mem.joining = nil
            tryJoin()
        end
    end)
end
XG.tryJoin = function() return tryJoin() end

-- The channel is gone (left by someone else, send said "no channel").
function XG.lost()
    if mem.channel then
        mem.channel = nil
        mem.gen = mem.gen + 1
        mem.pumping = false
        setState("waiting")
        later(5, tryJoin)
    end
end

-- On a spare channel: try the main one again every XG.MAIN_RETRY.
local function maybeBackToMain()
    if mem.state ~= "ok" or not mem.spare then return end
    local main = XG.channelNames()[1]
    if badUntil(main) then return end
    if ns.now() - (mem.joinedAt or 0) < XG.MAIN_RETRY then return end
    local old = mem.channel
    leave(old)
    mem.channel, mem.spare = nil, false
    mem.gen = mem.gen + 1
    mem.pumping = false
    setState("waiting")
    later(1, tryJoin)
end
XG.maybeBackToMain = maybeBackToMain

-- A notice about our channel (contract §2.2 points 3 to 6).
local function onNotice(event, ...)
    local kind = select(1, ...)
    local name = channelArg(...)
    if not name or type(kind) ~= "string" then return end
    local cur = mem.channel or mem.joining
    if not cur or name ~= cur:lower() then return end
    local u = kind:upper()
    if u == "YOU_JOINED" or u == "YOU_CHANGED" then
        onJoined(cur)
    elseif u:find("NOT_ALLOWED", 1, true) then
        local main = XG.channelNames()[1]
        XG.switchFrom(cur, (cur:lower() == main:lower()) and XG.FULL_MAIN or XG.FULL_SPARE, "full")
    elseif u == "WRONG_PASSWORD" or u == "BANNED" then
        XG.switchFrom(cur, XG.BAD_NAME, u:lower())
    elseif (u == "PLAYER_KICKED" or u == "PLAYER_BANNED") and event == "CHAT_MSG_CHANNEL_NOTICE_USER" then
        local who = select(2, ...)
        if who and XG.isMe(XG.keyOf(who)) then XG.switchFrom(cur, XG.BAD_NAME, "kicked") end
    elseif u == "INVALID_NAME" then
        leave(cur)
        mem.channel, mem.joining = nil, nil
        mem.gen = mem.gen + 1
        setState("disabled", "invalid")
    elseif u == "YOU_LEFT" and mem.channel and not mem.stopping then
        XG.lost()
    end
    -- WRONG_PASSWORD prompts, owner changes and the rest: nothing (contract §2.2 points 7 and 8).
end
XG.onNotice = onNotice

-- Someone types in our channel: a player's channel of the same name.
local function onChannelText(...)
    local name = channelArg(...)
    if not name or not mem.channel or name ~= mem.channel:lower() then return end
    local text = select(1, ...)
    if type(text) == "string" and text ~= "" then XG.switchFrom(mem.channel, XG.BAD_NAME, "taken") end
end
XG.onChannelText = onChannelText

-- Another addon's messages on our channel: more than 100 in 5 minutes = taken.
local function onForeignAddon(prefix, _, chatType, ...)
    if chatType ~= "CHANNEL" or prefix == XG.PREFIX or not mem.channel then return end
    local id = channelID(mem.channel)
    local mine = false
    for i = 2, 6 do
        local v = select(i, ...)
        if isOurName(v) and baseName(v) == mem.channel:lower() then mine = true end
        if id and ns.num(v) == id and i >= 4 then mine = true end
    end
    if not mine then return end
    local now = ns.now()
    local keep = {}
    for _, t in ipairs(mem.foreign) do if now - t < XG.FOREIGN_WINDOW then keep[#keep + 1] = t end end
    keep[#keep + 1] = now
    mem.foreign = keep
    if #keep > XG.FOREIGN_LIMIT then
        mem.foreign = {}
        XG.switchFrom(mem.channel, XG.BAD_NAME, "other-addon")
    end
end
XG.onForeignAddon = onForeignAddon

---------------------------------------------------------------------------
-- Guild check (contract §5.3): who a unit is, its real guild.
---------------------------------------------------------------------------

local function keyForUnit(unit)
    local okCall, name, realm = pcall(UnitName, unit)
    if not okCall or type(name) ~= "string" or name == "" or ns.isSecret(name) then return nil end
    local x = XG.store(false)
    if not x then return nil end
    local full = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
    local key = XG.keyOf(full)
    if x.who[key] then return key end
    -- A two-part name the unit API gives shorter ("名字" for 「名字 姓氏」): one match only.
    local n = keyName(name)
    local found
    for k in pairs(x.who) do
        local short = k:match("^([^-]+)") or k
        if short == n or short:sub(1, #n + 1) == n .. " " then
            if found then return nil end
            found = k
        end
    end
    return found
end
XG.keyForUnit = keyForUnit

function XG.checkUnit(unit)
    if type(UnitIsPlayer) == "function" then
        local okCall, isP = pcall(UnitIsPlayer, unit)
        if not okCall or isP ~= true then return false end
    end
    local key = keyForUnit(unit)
    if not key or XG.isMe(key) then return false end
    local g = ns.call(GetGuildInfo, unit)
    if type(g) ~= "string" or g == "" or ns.isSecret(g) then return false end -- unread: the old result stays
    local w = XG.store(false).who[key]
    w.chk = { g = ns.cleanText(g, 200), at = ns.now() }
    return true
end

local function checkGroup()
    local units = { "target", "mouseover" }
    local raid = ns.call(IsInRaid) == true
    local n = ns.num((ns.call(GetNumGroupMembers))) or 0
    for i = 1, math.min(n, 40) do units[#units + 1] = (raid and "raid" or "party") .. i end
    for _, u in ipairs(units) do pcall(XG.checkUnit, u) end
end
XG.checkGroup = checkGroup

---------------------------------------------------------------------------
-- Receiving (contract §2.4, §2.6, §4, §8)
---------------------------------------------------------------------------

local function rateClass(kind)
    if kind == "R" then return "relay" end
    if RECIPE_KINDS[kind] then return "recipe" end
    return "data"
end

-- false when the sender is over the limit for this kind.
local function rateOK(key, kind)
    local now = ns.now()
    local r = mem.rate[key]
    if not r then r = { kinds = {}, min = {} }; mem.rate[key] = r end
    local cls = rateClass(kind)
    if cls == "data" then
        local last = r.kinds[kind]
        if last and now - last < XG.KIND_GAP then return false end
    end
    local list = r.min[cls] or {}
    local keep = {}
    for _, t in ipairs(list) do if now - t < 60 then keep[#keep + 1] = t end end
    if #keep >= XG.PER_MIN[cls] then r.min[cls] = keep; return false end
    keep[#keep + 1] = now
    r.min[cls] = keep
    r.kinds[kind] = now
    return true
end

local function touchWho(key, sender)
    local x = XG.store(true)
    local w = x.who[key]
    if not w then w = {}; x.who[key] = w end
    w.at, w.n = ns.now(), ns.cleanText(sender, 120)
    return w
end

local function storeFor(def)
    local x = XG.store(true)
    local name = def.store or "got"
    if type(x[name]) ~= "table" then x[name] = {} end
    return x[name]
end

local function itemCount()
    local x = XG.store(false)
    local n = 0
    if not x then return 0 end
    for _, byAuthor in pairs(x.got) do
        for _, e in pairs(byAuthor) do
            for _ in pairs(e.items or {}) do n = n + 1 end
        end
    end
    return n
end
XG.itemCount = itemCount

-- Keep at most XG.GOT_MAX items in got: the oldest authors' copies go.
local function capGot()
    local x = XG.store(false)
    if not x then return end
    while itemCount() > XG.GOT_MAX do
        local oldK, oldA, oldAt
        for kind, byAuthor in pairs(x.got) do
            for a, e in pairs(byAuthor) do
                if not oldAt or (e.at or 0) < oldAt then oldK, oldA, oldAt = kind, a, e.at or 0 end
            end
        end
        if not oldK then break end
        x.got[oldK][oldA] = nil
    end
end

-- Items of a snapshot payload, cut to the cap, parsed by the kind.
local function parseItems(def, kind, payload, msg, keepMax)
    local items = {}
    local list = split(payload or "", "^")
    local cap = def.cap or XG.CAPS[kind]
    local now = ns.now()
    for i, s in ipairs(list) do
        if cap and i > cap then break end
        local okCall, id, rec, keep = pcall(def.parse, s, msg)
        if okCall and id ~= nil then
            keep = ns.num(keep) or (now + (def.keep or XG.GOT_KEEP))
            keep = math.min(keep, keepMax)
            if keep > now then items[tostring(id)] = { r = rec, k = keep } end
        elseif okCall then
            drop("item")
        else
            drop("parse-error")
        end
    end
    return items
end

local function onSnapshot(kind, def, msg)
    if msg.class == "g" and not def.keepSameGuild then return drop("same-guild") end
    local ver = unb36(msg.fields[1] or "")
    if not ver then return drop("malformed") end
    if ver > ns.Share.serverNow() + XG.FUTURE then return drop("future") end
    local store = storeFor(def)
    store[kind] = store[kind] or {}
    local old = store[kind][msg.author]
    if old and (old.v or 0) >= ver then return drop("old") end
    msg.version = ver
    local now = ns.now()
    local items = parseItems(def, kind, msg.fields[2] or "", msg, now + (def.keep or XG.GOT_KEEP))
    local any = next(items) ~= nil
    -- A withdrawal (or nothing usable) still moves the version forward.
    store[kind][msg.author] = { v = ver, at = now, items = items,
        raw = (def.relay and any) and (msg.fields[2] or "") or nil }
    -- The author's own copy replaces every relay of it (contract §8).
    local x = XG.store(true)
    if x.rl[kind] then x.rl[kind][msg.author] = nil end
    if (def.store or "got") == "got" then capGot()
    elseif def.maxAuthors then
        local n, oldA, oldAt = 0, nil, nil
        for a, e in pairs(store[kind]) do
            n = n + 1
            if not oldAt or (e.at or 0) < oldAt then oldA, oldAt = a, e.at or 0 end
        end
        if n > def.maxAuthors and oldA then store[kind][oldA] = nil end
    end
    if def.onData then pcall(def.onData, msg.author, msg) end
    emit("data", kind, msg.author)
    return true, "ok"
end

local function onRelay(msg)
    if not XG.get("relay") then return drop("relay-off") end
    local author = keyName(XG.unesc(msg.fields[1] or ""))
    local kind = msg.fields[2] or ""
    local ver = unb36(msg.fields[3] or "")
    local def = XG.kinds[kind]
    if author == "" or not ver then return drop("malformed") end
    if not (def and def.relay and def.parse) then return drop("relay-kind") end
    if author == msg.author then return drop("relay-self") end
    if XG.isMe(author) then return drop("relay-mine") end
    if XG.isBlack(msg.author) or XG.isBlack(author) then return drop("black") end
    if XG.sameGuild(author) then return drop("same-guild") end
    if ver > ns.Share.serverNow() + XG.FUTURE then return drop("future") end
    local store = storeFor(def)
    if store[kind] and store[kind][author] then return drop("direct-wins") end
    local x = XG.store(true)
    x.rl[kind] = x.rl[kind] or {}
    local old = x.rl[kind][author]
    if old and (old.v or 0) >= ver then return drop("old") end
    -- One relayer: at most XG.RELAY_MAX_AUTHORS authors at a time.
    if not (old and old.by == msg.author) then
        local n = 0
        for _, byA in pairs(x.rl) do for _, e in pairs(byA) do if e.by == msg.author then n = n + 1 end end end
        if n >= XG.RELAY_MAX_AUTHORS then return drop("relay-many") end
    end
    mem.relayHeard[kind .. "|" .. author] = ns.now()
    local now = ns.now()
    local rmsg = { kind = kind, author = author, relayed = true, by = msg.author, version = ver,
        fields = { msg.fields[3], msg.fields[4] }, sender = msg.sender, class = XG.identity(author).class }
    local items = parseItems(def, kind, msg.fields[4] or "", rmsg, now + math.min(XG.RELAY_KEEP, def.keep or XG.RELAY_KEEP))
    if next(items) == nil then return drop("relay-empty") end
    x.rl[kind][author] = { v = ver, at = now, by = msg.author, items = items }
    if def.onData then pcall(def.onData, author, rmsg) end
    emit("data", kind, author)
    return true, "ok"
end

local function onHello(msg, w)
    local f = msg.fields
    w.h = ns.now()
    w.av = ns.cleanText(XG.unesc(f[2] or ""), 32)
    local g = cutChars(ns.cleanText(XG.unesc(f[3] or ""), 200), XG.GUILD_MAX_CHARS)
    w.g = g ~= "" and g or nil
    w.vs = ns.cleanText(f[4] or "", 120)
    w.rs = ns.cleanText(f[5] or "", 200)
    emit("hello", msg.author)
    return true, "ok"
end

local function busy()
    local x = XG.store(false)
    if not x then return false end
    local n, now = 0, ns.now()
    for _, w in pairs(x.who) do if now - (w.at or 0) < 1800 then n = n + 1 end end
    return n > XG.Q_BUSY_AT
end

local function onQuery()
    local now = ns.now()
    local gap = busy() and XG.Q_GAP_BUSY or XG.Q_GAP
    if mem.qAnswerQueued or now - mem.lastQAnswer < gap then return drop("q-wait") end
    mem.qAnswerQueued = true
    mem.lastQAnswer = now
    later(XG.random(XG.Q_DELAY_MIN, XG.Q_DELAY_MAX), function()
        mem.qAnswerQueued = false
        XG.sendHello()
        sendAllSnapshots("hello")
    end)
    return true, "ok"
end

function XG.bucketOf(key)
    return (tonumber(ns.Share.hash(str(key)), 36) or 0) % XG.U_BUCKETS
end

local function onBucket(msg)
    local k = tonumber(msg.fields[1] or "")
    if not k or k < 0 or k >= XG.U_BUCKETS then return drop("malformed") end
    mem.uHeard[k] = ns.now()
    local me = XG.myKey()
    local b = XG.kinds.B
    if me and XG.bucketOf(me) == k and b and b.snapshot and XG.get("recipes") then
        later(XG.random(XG.U_DELAY_MIN, XG.U_DELAY_MAX), function() queueSnapshot("B", { prio = "recipe" }) end)
    end
    return true, "ok"
end

-- Ask the crafters of bucket k (0 to 15) for their recipe bitmaps (contract §7.4).
function XG.requestBucket(k)
    if not (XG.active() and mem.state == "ok") then return false, "off" end
    k = tonumber(k)
    if not k or k < 0 or k >= XG.U_BUCKETS then return false, "bad" end
    local now = ns.now()
    if now - mem.lastU < XG.U_EVERY then return false, "wait" end
    if mem.uHeard[k] and now - mem.uHeard[k] < XG.U_QUIET then return false, "recent" end
    mem.lastU, mem.uHeard[k] = now, now
    return enqueue({ prio = XG.PRIO.recipe, cls = "recipe", text = XG.encode("U", { tostring(k) }) })
end

-- Reassemble parts; returns the whole text, or nil (still waiting / bad).
local function assemble(key, text)
    local id, part, total, chunk = text:match("^X%d+~P~([^~]+)~(%d+)~(%d+)~(.*)$")
    if not id then return nil, "malformed" end
    part, total = tonumber(part), tonumber(total)
    if total < 1 or total > XG.MAX_PARTS or part < 1 or part > total then return nil, "malformed" end
    local now = ns.now()
    for k, p in pairs(mem.partials) do if now - p.at > XG.PART_TIMEOUT then mem.partials[k] = nil end end
    local pk = key .. "~" .. id
    local p = mem.partials[pk] or { parts = {}, total = total, at = now }
    mem.partials[pk] = p
    if p.total ~= total then mem.partials[pk] = nil; return nil, "malformed" end
    p.parts[part] = chunk
    for i = 1, total do if not p.parts[i] then return nil, "partial" end end
    mem.partials[pk] = nil
    return XG.HEAD .. "~" .. table.concat(p.parts, "", 1, total)
end

-- Handle one GFTKX message. Returns "self", "xg" (counted) or nil.
function XG.onMessage(prefix, text, chatType, sender)
    if prefix ~= XG.PREFIX then return nil end
    if not XG.active() then drop("off"); return "xg" end
    XG.stats.rx = XG.stats.rx + 1
    if chatType ~= "CHANNEL" and chatType ~= "WHISPER" then drop("channel"); return "xg" end
    text = str(text)
    local key = XG.keyOf(sender)
    if ns.Comm.isSelf(sender) then
        if chatType == "CHANNEL" then
            mem.myKey = key
            heardEcho()
        end
        return "self"
    end
    local head = text:match("^(X%d+)~")
    if not head then drop("malformed"); return "xg" end
    if head ~= XG.HEAD then drop("version"); return "xg" end
    if text:match("^X%d+~P~") then
        local whole, why = assemble(key, text)
        if not whole then if why ~= "partial" then drop(why) end; return "xg" end
        text = whole
    end
    -- The same message twice within 5 seconds: once.
    local now = ns.now()
    local dk = key .. "\1" .. text
    for k, t in pairs(mem.recent) do if now - t > XG.DUP_WINDOW then mem.recent[k] = nil end end
    if mem.recent[dk] then drop("dup"); return "xg" end
    mem.recent[dk] = now
    local parts = split(text, "~")
    local kind = parts[2]
    if not kind or kind == "" then drop("malformed"); return "xg" end
    if not rateOK(key, kind) then drop("rate"); return "xg" end
    local fields = {}
    for i = 3, #parts do fields[#fields + 1] = parts[i] end
    local to
    if fields[1] and fields[1]:sub(1, 1) == "@" then
        to = XG.unesc(fields[1]:sub(2))
        table.remove(fields, 1)
        local me = XG.myKey()
        if not (me and (to == me or XG.isMe(to))) then drop("not-me"); return "xg" end
    end
    local w = touchWho(key, sender)
    local msg = { kind = kind, fields = fields, author = key, sender = sender, via = chatType, to = to,
        short = ns.shortName(sender), class = XG.identity(key).class, at = now }
    local okRun, stored, why
    if kind == "H" then okRun, stored, why = pcall(onHello, msg, w)
    elseif kind == "Q" then okRun, stored, why = pcall(onQuery, msg)
    elseif kind == "U" then okRun, stored, why = pcall(onBucket, msg)
    elseif kind == "R" then okRun, stored, why = pcall(onRelay, msg)
    else
        local def = XG.kinds[kind]
        if not def then drop("unknown-kind"); emit("seen", key); return "xg" end
        if chatType == "WHISPER" and not def.whisper then drop("channel"); return "xg" end
        if def.parse then okRun, stored, why = pcall(onSnapshot, kind, def, msg)
        elseif def.onMessage then
            okRun, stored, why = pcall(def.onMessage, msg)
        else
            drop("unknown-kind")
        end
    end
    if okRun == false then drop("error") end
    if stored then XG.stats.ok = XG.stats.ok + 1 end
    emit("seen", key)
    return "xg"
end

---------------------------------------------------------------------------
-- Reading what came in (for the feature lines and their pages)
---------------------------------------------------------------------------

-- Every outside item of kind: the authors' own first, then relays of the
-- others. opts.filter = true: only what passes the filter (contract §1).
-- Each: { kind, author, short, id, rec, keepUntil, at, version, relayed,
--         by, byShort, label, color, ident }
function XG.items(kind, opts)
    opts = opts or {}
    local out = {}
    local def = XG.kinds[kind] or {}
    local x = XG.store(false)
    if not x then return out end
    local now = ns.now()
    local direct = (x[def.store or "got"] or {})[kind] or {}
    local function add(author, e, relayedBy)
        if opts.filter and not XG.passes(author, relayedBy) then return end
        local label, color, ident = XG.label(author, relayedBy)
        for id, it in pairs(e.items or {}) do
            if (it.k or 0) > now then
                out[#out + 1] = { kind = kind, author = author, short = XG.short(author), id = id, rec = it.r,
                    keepUntil = it.k, at = e.at, version = e.v, relayed = relayedBy ~= nil, by = relayedBy,
                    byShort = relayedBy and XG.short(relayedBy) or nil, label = label, color = color, ident = ident }
            end
        end
    end
    for author, e in pairs(direct) do add(author, e) end
    if XG.get("relay") then
        for author, e in pairs((x.rl or {})[kind] or {}) do
            if not direct[author] then add(author, e, e.by) end
        end
    end
    table.sort(out, function(a, b)
        if a.relayed ~= b.relayed then return not a.relayed end
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return tostring(a.author) .. a.id < tostring(b.author) .. b.id
    end)
    return out
end

-- My own items without a guild (contract §10.4 own): one table per kind.
function XG.own(kind)
    local x = XG.store(true)
    x.own[kind] = x.own[kind] or {}
    return x.own[kind]
end

---------------------------------------------------------------------------
-- Relaying (contract §8): data I got straight from authors who are not
-- online, at most 20 authors, once in a heartbeat, never what someone else
-- relayed in the last 15 minutes.
---------------------------------------------------------------------------

function XG.relayRound()
    if not (XG.active() and mem.state == "ok" and XG.get("relay")) then return 0 end
    local x = XG.store(false)
    if not x then return 0 end
    local now = ns.now()
    local cands = {}
    for kind, def in pairs(XG.kinds) do
        if def.relay then
            for author, e in pairs(((x[def.store or "got"] or {})[kind]) or {}) do
                local heard = mem.relayHeard[kind .. "|" .. author]
                if e.raw and e.raw ~= "" and not XG.online(author) and not XG.isBlack(author)
                    and not (heard and now - heard < XG.HEARTBEAT) and now - (e.at or 0) < XG.RELAY_KEEP then
                    cands[#cands + 1] = { kind = kind, author = author, e = e }
                end
            end
        end
    end
    table.sort(cands, function(a, b) return (a.e.at or 0) > (b.e.at or 0) end)
    local authors, n = {}, 0
    for _, c in ipairs(cands) do
        if not authors[c.author] then
            local count = 0
            for _ in pairs(authors) do count = count + 1 end
            if count >= XG.RELAY_MAX_AUTHORS then break end
            authors[c.author] = true
        end
        local text = XG.encode("R", { XG.esc(c.author), c.kind, b36(c.e.v), c.e.raw })
        enqueue({ prio = XG.PRIO.relay, cls = "relay", text = text, dedupe = "R:" .. c.kind .. "|" .. c.author })
        n = n + 1
    end
    mem.lastRelayRound = now
    return n
end

---------------------------------------------------------------------------
-- Every minute (contract §10.4): heartbeats, relays, keeping limits.
---------------------------------------------------------------------------

local function pruneEntries(t, keep, now, field)
    for k, e in pairs(t or {}) do
        if type(e) ~= "table" or now - (e[field or "at"] or 0) > keep then t[k] = nil end
    end
end

function XG.prune()
    local x = XG.store(false)
    if not x then return end
    local now = ns.now()
    -- Items past their own end; an author with none left goes.
    for _, name in ipairs({ "got", "rl" }) do
        for kind, byAuthor in pairs(x[name]) do
            for a, e in pairs(byAuthor) do
                local any = false
                for id, it in pairs(e.items or {}) do
                    if (it.k or 0) <= now then e.items[id] = nil else any = true end
                end
                local def = XG.kinds[kind]
                local tooOld = name == "rl" and now - (e.at or 0) > XG.RELAY_KEEP
                -- An empty direct copy is kept while it is the newest word (a withdrawal), up to GOT_KEEP.
                if tooOld or (not any and (name == "rl" or now - (e.at or 0) > ((def and def.keep) or XG.GOT_KEEP))) then
                    byAuthor[a] = nil
                end
            end
            if next(byAuthor) == nil then x[name][kind] = nil end
        end
    end
    capGot()
    -- rc: 14 days, at most 1,000 authors (contract §7.5).
    for kind, byAuthor in pairs(x.rc) do
        if type(byAuthor) == "table" then
            pruneEntries(byAuthor, 14 * 86400, now)
            local list = {}
            for a, e in pairs(byAuthor) do list[#list + 1] = { a = a, at = e.seenAt or e.at or 0 } end
            if #list > 1000 then
                table.sort(list, function(p, q) return p.at < q.at end)
                for i = 1, #list - 1000 do byAuthor[list[i].a] = nil end
            end
            if next(byAuthor) == nil then x.rc[kind] = nil end
        end
    end
    pruneEntries(x.seen, XG.SEEN_KEEP, now)
    pruneEntries(x.pend, XG.PEND_KEEP, now)
    -- who: 7 days unheard; at most 500 (the least recently heard go).
    pruneEntries(x.who, XG.WHO_KEEP, now)
    local list = {}
    for k, w in pairs(x.who) do list[#list + 1] = { k = k, at = w.at or 0 } end
    if #list > XG.WHO_MAX then
        table.sort(list, function(a, b) return a.at < b.at end)
        for i = 1, #list - XG.WHO_MAX do x.who[list[i].k] = nil end
    end
    -- Channel names refused earlier: forgotten once their time is over.
    for n, b in pairs(x.ch.bad or {}) do
        if type(b) ~= "table" or (b.untilAt or 0) <= now then x.ch.bad[n] = nil end
    end
end

function XG.maintain()
    if not XG.active() then return end
    pcall(XG.prune)
    if mem.state ~= "ok" then return end
    local now = ns.now()
    if now - mem.lastHello >= XG.HELLO_EVERY then XG.sendHello() end
    for kind, def in pairs(XG.kinds) do
        if def.snapshot then
            local every = def.interval or XG.HEARTBEAT
            if every > 0 and now - (mem.lastSent[kind] or 0) >= every then queueSnapshot(kind) end
        end
    end
    if now - mem.lastRelayRound >= XG.HEARTBEAT then XG.relayRound() end
    maybeBackToMain()
end

---------------------------------------------------------------------------
-- Switch, start, stop
---------------------------------------------------------------------------

local function minuteLoop(gen)
    ns.after(XG.MAINTAIN_EVERY, function()
        if gen ~= mem.loopGen or not XG.active() then return end
        pcall(XG.maintain)
        minuteLoop(gen)
    end)
end

function XG.start()
    if not XG.isOn() or mem.state == "disabled" then return false end
    if mem.started then return true end
    mem.started = true
    if ns.Comm.registerPrefix then ns.Comm.registerPrefix(XG.PREFIX) end
    registerEvents(true)
    installFilters()
    mem.loopGen = (mem.loopGen or 0) + 1
    minuteLoop(mem.loopGen)
    setState("waiting")
    later(1, tryJoin)
    return true
end

-- Switched off (contract §2.2 point 10, §11): withdraw everything, leave
-- after 5 seconds, drop what came from outside.
function XG.stop()
    local wasActive = mem.started
    mem.started = false
    local name = mem.channel or mem.joining
    if wasActive and mem.state == "ok" then
        mem.stopping, mem.stopName = true, name
        mem.queue = {}
        for kind, def in pairs(XG.kinds) do
            if def.snapshot and mem.sentEmpty[kind] == false then queueSnapshot(kind, { empty = true }) end
        end
        schedulePump(0)
    end
    local gen = mem.gen
    ns.after(XG.LEAVE_DELAY, function()
        if mem.started then return end
        leave(name)
        if gen == mem.gen then mem.gen = mem.gen + 1 end
        mem.stopping, mem.stopName = false, nil
        mem.queue, mem.wqueue = {}, {}
        mem.pumping = false
    end)
    mem.channel, mem.joining = nil, nil
    registerEvents(false)
    local x = XG.store(false)
    if x then x.got, x.rl = {}, {} end
    mem.sentEmpty, mem.sentVer, mem.lastSent = {}, {}, {}
    setState("off")
end

function XG.setOn(on)
    on = on and true or false
    if on == XG.isOn() then
        if on then XG.start() end
        return true
    end
    local x = XG.store(true)
    x.cfg.on = on
    if on then XG.start() else XG.stop() end
    emit("cfg", "on")
    return true
end

-- Init (ADDON_LOADED / PLAYER_LOGIN).
function XG.onLoad()
    if XG.isOn() then registerEvents(true) end
end
function XG.onLogin()
    mem.loginAt = ns.now()
    if XG.isOn() then XG.start() end
end

-- Tests: forget the session (as a /reload would).
function XG.resetSession()
    mem.gen = mem.gen + 1
    mem.loopGen = (mem.loopGen or 0) + 1
    local listeners = mem.listeners
    resetMem()
    mem.listeners = listeners
    registerEvents(false)
    XG.resetStats()
end
function XG.mem() return mem end

frame:SetScript("OnEvent", function(_, event, ...)
    if not ns.db or not XG.active() then return end
    if event == "CHANNEL_UI_UPDATE" then
        mem.uiAt = ns.now()
        if mem.state == "full" or mem.state == "waiting" then later(XG.UI_SETTLE, tryJoin) end
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" or event == "CHAT_MSG_CHANNEL_NOTICE_USER" then
        onNotice(event, ...)
    elseif event == "CHAT_MSG_CHANNEL" then
        onChannelText(...)
    elseif event == "CHAT_MSG_ADDON" then
        onForeignAddon(...)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        pcall(XG.checkUnit, "mouseover")
    elseif event == "PLAYER_TARGET_CHANGED" then
        pcall(XG.checkUnit, "target")
    elseif event == "GROUP_ROSTER_UPDATE" then
        ns.coalesce("xg-group", 2, function() pcall(checkGroup) end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if mem.state == "waiting" then later(1, tryJoin) end
        schedulePump(1)
    end
end)

---------------------------------------------------------------------------
-- Status and 同步與診斷
---------------------------------------------------------------------------

XG.HINTS = {
    off = "跨公會已關閉",
    waiting = "等遊戲頻道都加入後再連線",
    joining = "正在連線跨公會頻道",
    check = "正在確認跨公會頻道",
    ok = "跨公會已連線",
    spare = "目前在備用頻道，看到的人可能不完整",
    full = "你的聊天頻道已滿，離開一個頻道後會自動連線",
    down = "跨公會暫時不通，稍後自動重試",
    ["no-api"] = "這個遊戲版本不能加入頻道，跨公會無法使用",
    invalid = "伺服器不接受跨公會頻道名稱，這次登入先停用",
}
-- { state, channel, spare, hint = text, onceFull = true the first time "full" is asked this login }
function XG.status()
    local s = { state = mem.state, channel = mem.channel, spare = mem.spare and mem.state == "ok" }
    local key = mem.hint or mem.state
    if mem.state == "ok" and mem.spare then key = "spare" end
    s.hint = XG.HINTS[key] or XG.HINTS[mem.state] or ""
    if mem.state == "full" and not mem.fullNoticed then
        mem.fullNoticed = true
        s.onceFull = true
    end
    return s
end

local DROP_NAMES = { rate = "太頻繁", dup = "重複", old = "舊版次", ["same-guild"] = "同公會",
    ["not-me"] = "不是給我", black = "黑名單", version = "版本不同" }
function XG.diagText()
    if not XG.isOn() then return "跨公會：關閉" end
    local s = XG.stats
    local drops, dn = {}, 0
    for k, v in pairs(s.drop) do
        dn = dn + v
        if DROP_NAMES[k] then drops[#drops + 1] = DROP_NAMES[k] .. " " .. v end
    end
    table.sort(drops)
    return string.format("跨公會：%s｜頻道 %s｜送出 %d 則（%d 段，密語 %d）｜收到 %d、收下 %d、丟棄 %d%s｜換頻道 %d 次",
        XG.status().hint, mem.channel or "無", s.sent, s.parts, s.whispers, s.rx, s.ok, dn,
        #drops > 0 and ("（" .. table.concat(drops, "、") .. "）") or "", s.switches)
end
