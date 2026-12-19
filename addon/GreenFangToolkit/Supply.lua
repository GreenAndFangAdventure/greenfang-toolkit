-- Supply (GF-009-03/04/06, v2.0 §7, 附錄 A §4～§9): the automatic collection
-- snapshot of this character, the COLLECTION record group on GFTKS, and the
-- one query the 綠皮調貨所 page reads (automatic snapshots + manual listings,
-- SupplyListings.lua).
--
-- COLLECTION on GFTKS (Share.lua record layer): group "C<num>" per collection
-- rule, one whole snapshot per author: "<rulesVersion>/<missing>/<surplus>",
-- each list "<itemID>.<qty>" in base 36, "," separated, positive numbers
-- only. A newer snapshot replaces the whole old one (items not listed are 0);
-- an empty snapshot ("1//") clears what others hold. The record's t is the
-- author's server time when they scanned; relays never change it (Share.lua),
-- so freshness always counts from the author. Same-second versions: the
-- author's own record time only moves forward (Share.ownRecord), so the newer
-- version always has the larger t; no extra sequence number is needed.
-- Nothing here goes to GF Sync or the site (group registered as local).
--
-- Work: in combat only a dirty flag; out of combat one full scan 3 seconds
-- after the last bag / quest event (at most 10 seconds after the first). A
-- snapshot goes out only when its value changed (Share.ownRecord sends it
-- after Share.CHANGE_DELAY, which also merges quick changes); an unchanged
-- one only moves its time forward now and then.

local _, ns = ...
local str = ns.str

local Supply = {}
ns.Supply = Supply
local Rules = ns.SupplyRules

Supply.SCHEMA = 1
Supply.DEBOUNCE = 3
Supply.MAX_WAIT = 10
Supply.LOGIN_JITTER = { 5, 30 }      -- seconds after the share login (附錄 A §5)
Supply.CONFIRM_EVERY = 30 * 60      -- an unchanged snapshot: move its time at most this often
Supply.RESEND_EVERY = 6 * 3600      -- ... and send it again this often (the others' copy stays fresh)
Supply.SURPLUS_TTL = 12 * 3600       -- 附錄 A §6.3
Supply.MISSING_TTL = 72 * 3600
Supply.RECENT = 3600                -- 近期 (else 稍早, until the TTL)
Supply.MAX_QTY = 200                -- per item in a snapshot
Supply.MAX_VALUE = 600              -- bytes of one snapshot value
Supply.MAX_FOREIGN_ITEMS = 64       -- items in a snapshot of a rules version we do not know
Supply.BAGS = 4                     -- bag 0 (backpack) .. 4
-- GF-009-15: where the automatic collection counts from. 行囊 (bags 0-4) and
-- 材料袋 are read at every scan; 銀行 and 信箱 only while they are open, kept
-- per character in the saved variables (supply.seen) and used from there.
-- Missing counts every source. The surplus shared with the guild is each
-- player's own setting (owner 2026-11-27): supply.shareAll nil / true =
-- every source (the default), false = only what is on the character
-- (行囊 + 材料袋). Where things are is never sent.
Supply.SOURCES = { "bags", "reagent", "bank", "mail" }
Supply.SOURCE_TEXT = { bags = "行囊", reagent = "材料袋", bank = "銀行", mail = "信箱（未收）" }
Supply.SHARE_ALL = { bags = true, reagent = true, bank = true, mail = true }
Supply.SHARE_ON_HAND = { bags = true, reagent = true }
Supply.NOT_SEEN = "還沒看過"
Supply.MAIL_SLOTS = 16              -- attachments of one mail (ATTACHMENTS_MAX_RECEIVE)
Supply.MAIL_MAX = 100               -- mails read at most (the client loads 50)

Supply.rand = function(a, b) return a + math.random() * (b - a) end -- tests replace it

local stats = { scans = 0, dirty = 0, combatSkips = 0, published = 0, confirmed = 0, resent = 0,
    rejected = 0, unsupported = 0, errors = {} }
Supply.stats = stats

local function note(err)
    local list = stats.errors
    for _, e in ipairs(list) do if e == err then return end end
    list[#list + 1] = err
    while #list > 5 do table.remove(list, 1) end
end
Supply.note = note

---------------------------------------------------------------------------
-- Saved state: GreenFangToolkitDB.supply (附錄 A §8). A schema we do not
-- know clears this table only.
---------------------------------------------------------------------------

function Supply.db()
    local db = ns.db
    if not db then return nil end
    if type(db.supply) ~= "table" or db.supply.v ~= Supply.SCHEMA then db.supply = { v = Supply.SCHEMA } end
    local s = db.supply
    if type(s.listings) ~= "table" then s.listings = {} end
    if type(s.sentAt) ~= "table" then s.sentAt = {} end
    if type(s.seen) ~= "table" then s.seen = {} end -- GF-009-15
    return s
end

-- Automatic collection on? Default: on when an enabled rule exists (GF-009-R,
-- owner 2026-12-05: 「預設開，可隨時關」); a player who turned it off stays
-- off. An experimental rule needs the player's own 試用 (s.auto == true).
function Supply.autoOn()
    local s = Supply.db()
    if s and s.auto ~= nil then return s.auto == true end
    return #Rules.active(false) > 0
end
function Supply.manualOn()
    local s = Supply.db()
    return not (s and s.manual == false)
end
-- GF-009-15: the shared surplus counts every source unless the player chose 只算身上.
function Supply.shareAllOn()
    local s = Supply.db()
    return not (s and s.shareAll == false)
end
function Supply.shareSources() return Supply.shareAllOn() and Supply.SHARE_ALL or Supply.SHARE_ON_HAND end
function Supply.activeRules()
    if not Supply.autoOn() then return {} end
    local s = Supply.db()
    return Rules.active(s and s.auto == true)
end
-- GF-FIX-I (owner 2026-12-07): 收集組 is a filter of 調貨看板, not tied to the
-- player's own 自動集料 switch — the guild's enabled rules whether it is on or
-- off. An experimental rule only after the player's own 試用 (s.auto == true).
function Supply.boardRules()
    local s = Supply.db()
    return Rules.active(s and s.auto == true)
end
function Supply.isActive(rule)
    for _, r in ipairs(Supply.activeRules()) do if r == rule then return true end end
    return false
end

---------------------------------------------------------------------------
-- Reading the game (capability detection; 附錄 A §4.1)
---------------------------------------------------------------------------

-- fn(...) -> ok, value (ok false when the call raised an error)
local function try(fn, ...)
    if type(fn) ~= "function" then return false end
    local okCall, v = pcall(fn, ...)
    if not okCall then return false end
    if ns.isSecret and ns.isSecret(v) then return false end
    return true, v
end

-- A function questID -> "done" / "active" / "idle" / nil (unknown), or nil
-- when this client lacks the quest functions.
function Supply.questReader()
    local Q = type(C_QuestLog) == "table" and C_QuestLog or nil
    if not Q then return nil end
    local flagged = Q.IsQuestFlaggedCompleted
    local onQuest = Q.IsOnQuest
    local logIndex = Q.GetLogIndexForQuestID
    if type(flagged) ~= "function" or (type(onQuest) ~= "function" and type(logIndex) ~= "function") then return nil end
    return function(questID)
        if type(questID) ~= "number" then return nil end
        local okDone, done = try(flagged, questID)
        if not okDone or type(done) ~= "boolean" then return nil end
        if done then return "done" end
        if type(onQuest) == "function" then
            local okOn, on = try(onQuest, questID)
            if okOn and type(on) == "boolean" then return on and "active" or "idle" end
            return nil
        end
        local okIdx, idx = try(logIndex, questID)
        if not okIdx then return nil end
        if idx == nil then return "idle" end
        if type(idx) ~= "number" then return nil end
        return idx > 0 and "active" or "idle"
    end
end

-- Counts of the wanted ItemIDs in this character's bags (never the bank):
-- { [itemID] = { count = n, eligible = n } }; eligible leaves out bound or
-- locked items and items whose state is unknown. nil when the bags cannot
-- be read.
-- GF-009-15: the same read for any list of containers; also returns the
-- number of slots seen (0 for a bank that is not open).
-- GF-012-B: wanted = true reads every item (the custodian's 公產 scope only;
-- BankStock passes nothing else); free counts what is not bound
-- (isBound == false), locked or not: a stack being moved is still there.
function Supply.readContainers(wanted, bags)
    local C = type(C_Container) == "table" and C_Container or nil
    if not C or type(C.GetContainerNumSlots) ~= "function" or type(C.GetContainerItemInfo) ~= "function" then
        return nil, "no-bag-api"
    end
    local out, slots = {}, 0
    for _, bag in ipairs(bags) do
        local okN, n = try(C.GetContainerNumSlots, bag)
        if not okN then return nil, "bag-error" end
        n = tonumber(n) or 0
        slots = slots + math.max(0, n)
        for slot = 1, n do
            local okI, info = try(C.GetContainerItemInfo, bag, slot)
            if not okI then return nil, "bag-error" end
            local id = type(info) == "table" and tonumber(info.itemID) or nil
            if id and (wanted == true or wanted[id]) then
                local c = out[id] or { count = 0, eligible = 0, free = 0 }
                local k = tonumber(info.stackCount) or 1
                c.count = c.count + k
                if info.isBound == false and not info.isLocked then c.eligible = c.eligible + k end
                if info.isBound == false then c.free = c.free + k end
                out[id] = c
            end
        end
    end
    return out, slots
end

local BAG_LIST = {}
for bag = 0, Supply.BAGS do BAG_LIST[#BAG_LIST + 1] = bag end
function Supply.readBags(wanted)
    local out, why = Supply.readContainers(wanted, BAG_LIST)
    if not out then return nil, why end
    return out
end

-- GF-009-15: the reagent bag's index, only when the client names one
-- (Enum.BagIndex.ReagentBag; also used by the bag picker, SupplyListings).
function Supply.reagentBag()
    local B = type(Enum) == "table" and type(Enum.BagIndex) == "table" and Enum.BagIndex or nil
    local i = B and tonumber(B.ReagentBag) or nil
    if i and i > Supply.BAGS then return i end
    return nil
end

-- GF-009-15: this character's bank containers, only the ones the client
-- names in Enum.BagIndex (Bank, Reagentbank, BankBag_N, CharacterBankTab_N).
-- The account bank (AccountBankTab_N) is not this character's: left out,
-- as in Bank.lua. No names = no bank (never a guessed number).
function Supply.bankBags()
    local B = type(Enum) == "table" and type(Enum.BagIndex) == "table" and Enum.BagIndex or nil
    if not B then return {} end
    local list = {}
    for k, v in pairs(B) do
        if type(k) == "string" and type(v) == "number" and (k == "Bank" or k == "Reagentbank"
            or k:match("^BankBag_%d+$") or k:match("^CharacterBankTab_%d+$")) then
            list[#list + 1] = v
        end
    end
    table.sort(list)
    return list
end

-- The ItemIDs the automatic collection looks for now (active rules only).
function Supply.wanted()
    local wanted = {}
    for _, rule in ipairs(Supply.activeRules()) do
        for id in pairs(rule.items) do wanted[id] = true end
        -- GF-009-Q: a chapter's done item is read (never shared).
        for id in pairs(rule.watch or {}) do wanted[id] = true end
    end
    return wanted
end

-- GF-009-15: the attachments still in the mailbox (not taken yet):
-- { [itemID] = { count, eligible } } or nil when the mailbox cannot be read.
-- Attachments count as tradeable (eligible = count): a guess, not checked.
local function itemIDOfLink(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end
function Supply.readMail(wanted)
    if type(GetInboxNumItems) ~= "function" or type(GetInboxItem) ~= "function" then return nil, "no-mail-api" end
    local okN, n = try(GetInboxNumItems)
    if not okN or type(n) ~= "number" then return nil, "mail-error" end
    local header = type(GetInboxHeaderInfo) == "function" and GetInboxHeaderInfo or nil
    local out = {}
    -- Headers first: once a header shows the attachment count, mails without one are skipped.
    local has, sawField = {}, false
    for i = 1, math.min(n, Supply.MAIL_MAX) do
        if header then
            local okH, _, _, _, _, _, _, _, hasItem = pcall(header, i)
            if okH and hasItem ~= nil then sawField = true end
            has[i] = okH and hasItem or nil
        end
    end
    for i = 1, math.min(n, Supply.MAIL_MAX) do
        local h = has[i]
        if not (sawField and (h == nil or h == false or h == 0)) then
            for j = 1, Supply.MAIL_SLOTS do
                local okI, _, itemID, _, count = pcall(GetInboxItem, i, j)
                if not okI then return nil, "mail-error" end
                local id = tonumber(itemID)
                if not id and type(GetInboxItemLink) == "function" then
                    local okL, link = pcall(GetInboxItemLink, i, j)
                    id = okL and itemIDOfLink(link) or nil
                end
                if id and wanted[id] then
                    local k = tonumber(count) or 1
                    local c = out[id] or { count = 0, eligible = 0 }
                    c.count, c.eligible = c.count + k, c.eligible + k
                    out[id] = c
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- GF-009-15: 銀行 / 信箱 as last seen (per character, saved): supply.seen[key]
-- = { bank = { t, n = { [itemID] = count }, e = { [itemID] = eligible } },
-- mail = { ... } }. Only whitelist items and the read time are kept.
---------------------------------------------------------------------------

function Supply.charKey()
    local g = ns.selfGUID and ns.call(ns.selfGUID)
    if type(g) == "string" and g ~= "" then return g end
    return nil
end
function Supply.seenOf(kind)
    local s, key = Supply.db(), Supply.charKey()
    local me = s and key and s.seen[key]
    local e = type(me) == "table" and me[kind] or nil
    if type(e) ~= "table" or type(e.t) ~= "number" or type(e.n) ~= "table" then return nil end
    return e
end
-- The last seen counts as { [itemID] = { count, eligible } }, and the time.
function Supply.seenCounts(kind)
    local e = Supply.seenOf(kind)
    if not e then return nil end
    local out = {}
    for id, n in pairs(e.n) do
        if type(id) == "number" and type(n) == "number" and n > 0 then
            out[id] = { count = n, eligible = math.min(n, tonumber(e.e and e.e[id]) or 0) }
        end
    end
    return out, e.t
end
Supply.seenVersion = 0
-- Keep what was read; true when the counts changed (the time always moves).
function Supply.storeSeen(kind, counts)
    local s, key = Supply.db(), Supply.charKey()
    if not s or not key then return false end
    if type(s.seen[key]) ~= "table" then s.seen[key] = {} end
    local n, e = {}, {}
    for id, c in pairs(counts) do
        if c.count > 0 then n[id] = c.count end
        if c.eligible > 0 then e[id] = c.eligible end
    end
    local old = s.seen[key][kind]
    local same = type(old) == "table" and type(old.n) == "table" and type(old.e) == "table"
    if same then
        for id, v in pairs(n) do if old.n[id] ~= v then same = false end end
        for id in pairs(old.n) do if n[id] == nil then same = false end end
        for id, v in pairs(e) do if old.e[id] ~= v then same = false end end
        for id in pairs(old.e) do if e[id] == nil then same = false end end
    end
    s.seen[key][kind] = { t = ns.Share.serverNow(), n = n, e = e }
    if not same then Supply.seenVersion = Supply.seenVersion + 1 end
    return not same
end

-- Read the open bank / mailbox now (out of combat, collection on). A read
-- that sees nothing of the bank (0 slots) keeps the old copy.
Supply.open = { bank = false, mail = false }
Supply.sourceReads = { bank = 0, mail = 0 } -- tests and 同步與診斷
function Supply.readSource(kind)
    if not Supply.open[kind] or ns.inCombat() or not Supply.autoOn() then return "skip" end
    local wanted = Supply.wanted()
    if not next(wanted) then return "skip" end
    local counts, why
    if kind == "bank" then
        local bags = Supply.bankBags()
        if #bags == 0 then return "no-bank-index" end
        local second
        counts, second = Supply.readContainers(wanted, bags)
        if not counts then why = second elseif (second or 0) == 0 then return "bank-empty" end
    else
        counts, why = Supply.readMail(wanted)
    end
    if not counts then note((kind == "bank" and "銀行" or "信箱") .. "讀不到（" .. tostring(why) .. "）"); return "error" end
    Supply.sourceReads[kind] = Supply.sourceReads[kind] + 1
    if Supply.storeSeen(kind, counts) then Supply.markDirty() end
    return "ok"
end
-- Several events in one frame: one read on the next frame (never later).
local readPending = {}
function Supply.readSoon(kind)
    if readPending[kind] or not Supply.open[kind] then return end
    readPending[kind] = true
    ns.after(0, function() readPending[kind] = nil; Supply.readSource(kind); Supply.tell(kind) end)
end

-- GF-012-B: the same events tell other readers (BankStock) on the same next
-- frame: "bank" (the bank is open and changed), "bags" (BAG_UPDATE_DELAYED),
-- "combat" (combat ended), "start" (after the share login). No new event.
Supply.watchers = {}
function Supply.watch(fn) Supply.watchers[#Supply.watchers + 1] = fn end
function Supply.tell(kind)
    for _, fn in ipairs(Supply.watchers) do pcall(fn, kind) end
end
local bagsPending = false
function Supply.bagsSoon()
    if bagsPending then return end
    bagsPending = true
    ns.after(0, function() bagsPending = false; Supply.tell("bags") end)
end

-- GF-009-15: a short text of every count by source (the page redraws when it changes).
function Supply.whereSig(sources)
    local parts = {}
    for _, key in ipairs(Supply.SOURCES) do
        local ids = {}
        for id, c in pairs(sources[key] or {}) do ids[#ids + 1] = id .. "=" .. c.count .. "/" .. c.eligible end
        table.sort(ids)
        parts[#parts + 1] = key .. (sources[key] and ":" or "-") .. table.concat(ids, ",")
    end
    return table.concat(parts, ";")
end

-- Totals over the given sources (a set of keys), wanted items only.
function Supply.total(sources, wanted, which)
    local out = {}
    for _, key in ipairs(Supply.SOURCES) do
        local m = (not which or which[key]) and sources[key] or nil
        for id, c in pairs(m or {}) do
            if wanted[id] then
                local t = out[id] or { count = 0, eligible = 0 }
                t.count, t.eligible = t.count + (c.count or 0), t.eligible + (c.eligible or 0)
                out[id] = t
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- The calculation (pure; 附錄 A §3.2, §4.2, §4.3)
---------------------------------------------------------------------------

-- rule, questState(questID) -> "done"/"active"/"idle"/nil, bags as above.
-- Returns { missing = { [itemID] = n }, surplus = { [itemID] = n },
-- unknown = { [itemID] = true } }. A chapter whose state is unknown adds
-- nothing (no guessed need, no guessed surplus).
-- GF-009-15: bags = every source (what is missing); share = the
-- Supply.shareSources() totals (what may be extra); without share, bags.
-- GF-009-Q: a chapter whose doneItemID is held (any source in bags) is done,
-- whatever its quest says; each item needs its own it.need.
function Supply.compute(rule, questState, bags, share)
    share = share or bags
    local snap = { missing = {}, surplus = {}, unknown = {} }
    local parentDone = rule.parentQuestID and questState(rule.parentQuestID) == "done"
    for _, ch in ipairs(rule.chapters) do
        local st = parentDone and "done" or questState(ch.questID)
        local held = ch.doneItemID and bags[ch.doneItemID]
        if held and (held.count or 0) > 0 then st = "done" end
        for _, it in ipairs(ch.items) do
            local id = it.itemID
            if st == nil then
                snap.unknown[id] = true
            else
                local need, reserve = 0, 0
                if st == "active" then need, reserve = it.need, it.need
                elseif st == "idle" then reserve = rule.reserveWhenIdle or 1 end
                local b = bags[id] or { count = 0, eligible = 0 }
                local missing = math.max(0, need - (b.count or 0))
                if missing > 0 then snap.missing[id] = math.min(missing, Supply.MAX_QTY) end
                if rule.candidateTradeable then
                    local sb = share[id] or { count = 0, eligible = 0 }
                    local extra = math.max(0, (sb.eligible or 0) - reserve)
                    if extra > 0 then snap.surplus[id] = math.min(extra, Supply.MAX_QTY) end
                end
            end
        end
    end
    return snap
end

---------------------------------------------------------------------------
-- Wire value of a COLLECTION snapshot
---------------------------------------------------------------------------

local b36, unb36 = ns.Share.b36, ns.Share.unb36

local function encodeList(map)
    local ids = {}
    for id, q in pairs(map or {}) do if q > 0 then ids[#ids + 1] = id end end
    table.sort(ids)
    local out = {}
    for _, id in ipairs(ids) do out[#out + 1] = b36(id) .. "." .. b36(math.floor(map[id])) end
    return table.concat(out, ",")
end

function Supply.encode(rule, snap)
    return tostring(rule.rulesVersion) .. "/" .. encodeList(snap and snap.missing) .. "/" .. encodeList(snap and snap.surplus)
end
function Supply.emptyValue(rule) return tostring(rule.rulesVersion) .. "//" end

local function decodeList(s, limit)
    local map, n = {}, 0
    if s == "" then return map, 0 end
    for item in (s .. ","):gmatch("([^,]*),") do
        local id, q = item:match("^([0-9a-z]+)%.([0-9a-z]+)$")
        id, q = id and unb36(id), q and unb36(q)
        if not id or not q or id <= 0 or q <= 0 or q > Supply.MAX_QTY or map[id] then return nil end
        map[id] = q
        n = n + 1
        if n > limit then return nil end
    end
    return map, n
end

-- Value -> { num, rulesVersion, missing, surplus, empty } or nil (rejected).
-- A rules version newer than ours is kept (it replaces the author's old
-- snapshot) but marked unsupported: never matched with our item rules.
function Supply.decode(g, v)
    local num = Rules.numOfGroup(g)
    local rule = num and Rules.byNum(num)
    if not rule or type(v) ~= "string" or #v > Supply.MAX_VALUE then stats.rejected = stats.rejected + 1; return nil end
    local rv, m, s = v:match("^(%d+)/([^/]*)/([^/]*)$")
    rv = tonumber(rv)
    if not rv or rv < 1 then stats.rejected = stats.rejected + 1; return nil end
    if rv ~= rule.rulesVersion then
        local mm = decodeList(m, Supply.MAX_FOREIGN_ITEMS)
        local ss = mm and decodeList(s, Supply.MAX_FOREIGN_ITEMS)
        if not ss then stats.rejected = stats.rejected + 1; return nil end
        stats.unsupported = stats.unsupported + 1
        return { num = num, rulesVersion = rv, unsupported = true, missing = {}, surplus = {}, empty = true }
    end
    local limit = #rule.order
    local missing = decodeList(m, limit)
    local surplus = missing and decodeList(s, limit)
    if not surplus then stats.rejected = stats.rejected + 1; return nil end
    for id in pairs(missing) do
        if not rule.items[id] or surplus[id] then stats.rejected = stats.rejected + 1; return nil end
    end
    for id in pairs(surplus) do
        if not rule.items[id] then stats.rejected = stats.rejected + 1; return nil end
    end
    return { num = num, rulesVersion = rv, missing = missing, surplus = surplus,
        empty = next(missing) == nil and next(surplus) == nil }
end

ns.Share.registerGroup({
    name = "COLLECTION",
    ["local"] = true,
    match = function(g)
        local n = Rules.numOfGroup(g)
        return n ~= nil and Rules.byNum(n) ~= nil
    end,
    encode = function(g, d)
        local rule = Rules.byNum(Rules.numOfGroup(g) or -1)
        return rule and Supply.encode(rule, d) or nil
    end,
    decode = Supply.decode,
})

---------------------------------------------------------------------------
-- This character's snapshot: scan and publish
---------------------------------------------------------------------------

local last = { scanAt = nil, questOK = nil, bagOK = nil, missing = 0, surplus = 0, snaps = {} }
Supply.last = last

-- Store (and later send) our snapshot of rule when it changed; when it did
-- not, only move its time now and then. Returns what happened.
local function publish(rule, value)
    local Share = ns.Share
    local a = Share.selfAuthor()
    if not a or not Share.store() then return "no-store" end
    local g = Rules.groupOf(rule)
    local rec = Share.get(a, g)
    local now = Share.serverNow()
    if rec and rec.v == value then
        if now - rec.t < Supply.CONFIRM_EVERY then return "same" end
        Share.ownRecord(g, value)
        stats.confirmed = stats.confirmed + 1
        local sent = Supply.db().sentAt
        if now - (sent[a .. "|" .. g] or 0) >= Supply.RESEND_EVERY then
            sent[a .. "|" .. g] = now
            if Share.sendRecord(a, g, true) then stats.resent = stats.resent + 1 end
        end
        return "confirm"
    end
    -- Nothing published yet and nothing to say: no record at all.
    if not rec and value == Supply.emptyValue(rule) then return "none" end
    local r = Share.ownRecord(g, value)
    if r == "stored" then
        stats.published = stats.published + 1
        Supply.db().sentAt[a .. "|" .. g] = now
    end
    return r
end
Supply.publish = publish

-- One full scan (out of combat). Rules that are not active publish an empty
-- snapshot once, so the others drop what they held.
function Supply.scanNow()
    if ns.inCombat() then stats.combatSkips = stats.combatSkips + 1; return "combat" end
    Supply.dirty = false
    stats.scans = stats.scans + 1
    -- GF-FIX-F (review 低-22): the page hears about a scan only when it
    -- changed something it shows (a snapshot stored, the counts, a read
    -- that failed or came back, the first scan).
    local before = table.concat({ tostring(last.scanAt ~= nil), tostring(last.questOK), tostring(last.bagOK),
        tostring(last.missing), tostring(last.surplus), tostring(last.whereSig) }, "|")
    local stored = false
    last.scanAt = ns.Share.serverNow()
    local active = Supply.activeRules()
    local activeSet = {}
    for _, r in ipairs(active) do activeSet[r] = true end
    -- Inactive rules: clear an old snapshot.
    for _, rule in ipairs(Rules.list) do
        if rule.usable and not activeSet[rule] then
            local a = ns.Share.selfAuthor()
            local rec = a and ns.Share.get(a, Rules.groupOf(rule))
            if rec and rec.v ~= Supply.emptyValue(rule) and publish(rule, Supply.emptyValue(rule)) == "stored" then stored = true end
            last.snaps[rule.collectionID] = nil
        end
    end
    if #active == 0 then last.missing, last.surplus = 0, 0; return "off" end
    local questState = Supply.questReader()
    last.questOK = questState ~= nil
    if not questState then note("任務資料讀不到：自動集料暫停"); return "no-quest-api" end
    local wanted = Supply.wanted()
    local bags, why = Supply.readBags(wanted)
    last.bagOK = bags ~= nil
    if not bags then note("背包讀不到：自動集料暫停（" .. tostring(why) .. "）"); return why end
    -- GF-009-15: 材料袋 now (when the client has one; a failed read = not read),
    -- 銀行 / 信箱 as last seen.
    local sources = { bags = bags }
    local reagent = Supply.reagentBag()
    if reagent then sources.reagent = Supply.readContainers(wanted, { reagent }) end
    sources.bank = Supply.seenCounts("bank")
    sources.mail = Supply.seenCounts("mail")
    last.sources = sources
    last.whereSig = Supply.whereSig(sources)
    local have = Supply.total(sources, wanted)
    local share = Supply.total(sources, wanted, Supply.shareSources())
    local missing, surplus = 0, 0
    for _, rule in ipairs(active) do
        local snap = Supply.compute(rule, questState, have, share)
        last.snaps[rule.collectionID] = snap
        for _ in pairs(snap.missing) do missing = missing + 1 end
        for _ in pairs(snap.surplus) do surplus = surplus + 1 end
        if next(snap.unknown) then note("有任務狀態不明的章節：那些物品不列入供需") end
        if publish(rule, Supply.encode(rule, snap)) == "stored" then stored = true end
    end
    last.missing, last.surplus = missing, surplus
    local after = table.concat({ "true", tostring(last.questOK), tostring(last.bagOK),
        tostring(last.missing), tostring(last.surplus), tostring(last.whereSig) }, "|")
    if (stored or after ~= before) and Supply.onChanged then Supply.onChanged() end
    return "ok"
end

-- Bag / quest events: only a flag in combat; out of combat a scan after
-- Supply.DEBOUNCE quiet seconds (at most Supply.MAX_WAIT after the first).
local timerOn, firstAt, lastAt = false, nil, nil
local function fire()
    timerOn = false
    if ns.inCombat() then stats.combatSkips = stats.combatSkips + 1; return end
    local now = ns.now()
    if lastAt and now - lastAt < Supply.DEBOUNCE and firstAt and now - firstAt < Supply.MAX_WAIT then
        timerOn = true
        ns.after(Supply.DEBOUNCE - (now - lastAt), fire)
        return
    end
    firstAt, lastAt = nil, nil
    Supply.scanNow()
end

function Supply.markDirty()
    Supply.dirty = true
    stats.dirty = stats.dirty + 1
    if not Supply.started or ns.inCombat() then return end
    local now = ns.now()
    lastAt = now
    if timerOn then return end
    firstAt = now
    timerOn = true
    ns.after(Supply.DEBOUNCE, fire)
end

function Supply.start()
    if Supply.started then return end
    Supply.started = true
    Supply.dirty = true
    Supply.tell("start") -- GF-012-B
    ns.after(Supply.rand(Supply.LOGIN_JITTER[1], Supply.LOGIN_JITTER[2]), function()
        if Supply.dirty then Supply.markDirty() end
    end)
end

-- Switches (the page and the diagnostics); turning one off publishes an
-- empty snapshot / listing record, so the others clear what they hold.
function Supply.setAuto(on)
    local s = Supply.db()
    if not s then return end
    s.auto = on and true or false
    if Supply.started then Supply.scanNow() end
    if Supply.onChanged then Supply.onChanged() end
end
-- GF-009-15: 分享的餘料 全部 / 只算身上; a new scan at once (sent only when the snapshot changed).
function Supply.setShareAll(on)
    local s = Supply.db()
    if not s then return end
    s.shareAll = on and true or false
    if Supply.started and Supply.autoOn() then Supply.scanNow() end
    if Supply.onChanged then Supply.onChanged() end
end
function Supply.setManual(on)
    local s = Supply.db()
    if not s then return end
    s.manual = on and true or false
    if ns.SupplyListings then ns.SupplyListings.publish() end
    if Supply.onChanged then Supply.onChanged() end
end

local events = CreateFrame("Frame")
-- GF-FIX-F (review 中-16): the item data events (GET_ITEM_INFO_RECEIVED,
-- ITEM_DATA_LOAD_RESULT) are no longer ours: Widgets.lua passes on only the
-- answers to the toolkit's own requests (W.onItemAnswer, below).
Supply.EVENTS = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED",
    "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_REGEN_ENABLED" }
for _, e in ipairs(Supply.EVENTS) do pcall(events.RegisterEvent, events, e) end
-- GF-009-15: the bank and the mailbox, read only while open. Each event is
-- registered under pcall; one the client does not know is listed in
-- Supply.missingEvents and that source stays 還沒看過.
-- GF-012-B (owner's 同步與診斷: 不支援的事件 PLAYERREAGENTBANKSLOTS_CHANGED):
-- Forever has no reagent bank (Enum.BagIndex has no Reagentbank), so that
-- event is no longer asked for; the others are as before.
Supply.SOURCE_EVENTS = { "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
    "BANK_TABS_CHANGED", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }
Supply.missingEvents = {}
for _, e in ipairs(Supply.SOURCE_EVENTS) do
    if not pcall(events.RegisterEvent, events, e) then Supply.missingEvents[#Supply.missingEvents + 1] = e end
end
local BANK_CHANGE = { PLAYERBANKSLOTS_CHANGED = true, BANK_TABS_CHANGED = true }
function Supply.onSourceEvent(event)
    if event == "BANKFRAME_OPENED" then Supply.open.bank = true; Supply.readSoon("bank")
    elseif event == "BANKFRAME_CLOSED" then Supply.open.bank = false
    elseif BANK_CHANGE[event] then Supply.readSoon("bank")
    elseif event == "MAIL_SHOW" then Supply.open.mail = true; Supply.readSoon("mail")
    elseif event == "MAIL_INBOX_UPDATE" then Supply.readSoon("mail")
    elseif event == "MAIL_CLOSED" then Supply.open.mail = false
    else return false end
    return true
end
events:SetScript("OnEvent", function(_, event, a, b)
    if Supply.onSourceEvent(event) then return end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        -- After the share login (Init.lua) so the guild and roster are known.
        if not Supply.started then
            ns.after(ns.Share.LOGIN_DELAY, function() Supply.start() end)
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Next frame: Init.lua clears the toolkit's combat flag after us.
        ns.after(0, function()
            if Supply.dirty then Supply.markDirty() end
            if ns.SupplyListings then ns.SupplyListings.afterCombat() end
            Supply.tell("combat") -- GF-012-B
        end)
    else
        -- GF-FIX-F (中-18): the finder's bag list is read again after a change.
        if event == "BAG_UPDATE_DELAYED" then
            Supply.bagVersion = Supply.bagVersion + 1
            Supply.readSoon("bank") -- GF-009-15: the bank's own bags (only while it is open)
            Supply.bagsSoon() -- GF-012-B
        end
        Supply.markDirty()
    end
end)
Supply.bagVersion = 0

-- GF-009-13: (itemID, success): success = false is "no such item". Only the
-- answers to our own requests come here, at once (GF-FIX-F, 中-16).
ns.Widgets.onItemAnswer(function(itemID, success)
    if ns.SupplyListings and ns.SupplyListings.itemAnswer then ns.SupplyListings.itemAnswer(itemID, success) end
    if Supply.onItemInfo then Supply.onItemInfo(itemID, success) end
end)

---------------------------------------------------------------------------
-- GF-009-15: where my items are (my own page only; never sent)
---------------------------------------------------------------------------

-- 「11-27 14:05」 for a last-seen time.
function Supply.seenTime(t)
    if not (date and t) then return "" end
    local okD, r = pcall(date, "%m-%d %H:%M", t)
    return okD and type(r) == "string" and r or ""
end

-- { { key, text, n, t, seen } } in Supply.SOURCES order. 材料袋 only when
-- the client has one; 銀行 / 信箱 always (seen = false: 還沒看過).
function Supply.locations(itemID)
    local out = {}
    local src = last.sources or {}
    for _, key in ipairs(Supply.SOURCES) do
        if key == "bank" or key == "mail" then
            local counts, t = Supply.seenCounts(key)
            local c = counts and counts[itemID]
            out[#out + 1] = { key = key, text = Supply.SOURCE_TEXT[key], n = c and c.count or 0, t = t, seen = counts ~= nil }
        elseif key == "bags" or src[key] then
            local c = src[key] and src[key][itemID]
            out[#out + 1] = { key = key, text = Supply.SOURCE_TEXT[key], n = c and c.count or 0, seen = src[key] ~= nil }
        end
    end
    return out
end
-- Tooltip lines: 「行囊：2」「銀行：1（上次看到 11-27 14:05）」「信箱（未收）：還沒看過」.
function Supply.whereLines(itemID)
    local lines = {}
    for _, l in ipairs(Supply.locations(itemID)) do
        local v
        if not l.seen then v = Supply.NOT_SEEN
        else
            v = tostring(l.n)
            if l.t then v = v .. "（上次看到 " .. Supply.seenTime(l.t) .. "）" end
        end
        lines[#lines + 1] = l.text .. "：" .. v
    end
    return lines
end
-- One short line (owner: 「行囊 3｜材料袋 2｜銀行 5｜信箱（未收）1」): only the
-- places that have some, 銀行 / 信箱 with the last seen time; "" when none.
function Supply.whereShort(itemID)
    local have = {}
    for _, l in ipairs(Supply.locations(itemID)) do
        if l.seen and l.n > 0 then
            have[#have + 1] = l.text .. " " .. l.n .. (l.t and ("（" .. Supply.seenTime(l.t) .. "）") or "")
        end
    end
    return table.concat(have, "｜")
end
-- 「行囊和材料袋」 / 「行囊、材料袋、銀行和信箱（未收）」 from the setting.
function Supply.shareSourcesText()
    local names = {}
    local which = Supply.shareSources()
    for _, key in ipairs(Supply.SOURCES) do if which[key] then names[#names + 1] = Supply.SOURCE_TEXT[key] end end
    if #names <= 1 then return names[1] or "" end
    return table.concat(names, "、", 1, #names - 1) .. "和" .. names[#names]
end

---------------------------------------------------------------------------
-- Everybody's snapshots (read side; 附錄 A §6.3, §7.4)
---------------------------------------------------------------------------

function Supply.freshness(t, ttl)
    local age = ns.Share.serverNow() - (t or 0)
    if age < -ns.Share.FUTURE or age >= ttl then return "expired" end
    if age < Supply.RECENT then return "recent" end
    return "earlier"
end
Supply.FRESH_TEXT = { recent = "近期", earlier = "稍早", expired = "過期", unknown = "未知" }

-- Snapshots of active rules from guild members (and ourselves). Each:
-- { a, member, own, rule, t, missing, surplus, missingFresh, surplusFresh }.
-- Members not on the current roster, unsupported rules versions and expired
-- halves are left out.
local snapCache = {}
function Supply.snapshots()
    local Share = ns.Share
    local key = tostring(Share.version) .. "|" .. tostring(Supply.autoOn()) .. "|" .. math.floor(Share.serverNow() / 60)
    if snapCache.key == key then return snapCache.list end
    local list, counts = {}, { valid = 0, expired = 0, unsupported = 0 }
    local s = Share.store()
    local selfA = Share.selfAuthor()
    local active = Supply.activeRules()
    for a, groups in pairs(s and s.rec or {}) do
        local m = Share.memberFor(a)
        for _, rule in ipairs(active) do
            local rec = groups[Rules.groupOf(rule)]
            if rec and (m or a == selfA) then
                local d = Share.decoded(a, Rules.groupOf(rule))
                if d and d.unsupported then
                    counts.unsupported = counts.unsupported + 1
                elseif d and not d.empty then
                    local mf = Supply.freshness(rec.t, Supply.MISSING_TTL)
                    local sf = Supply.freshness(rec.t, Supply.SURPLUS_TTL)
                    if mf == "expired" and sf == "expired" then
                        counts.expired = counts.expired + 1
                    else
                        counts.valid = counts.valid + 1
                        list[#list + 1] = { a = a, member = m, own = a == selfA, rule = rule, t = rec.t,
                            missing = mf ~= "expired" and d.missing or {}, surplus = sf ~= "expired" and d.surplus or {},
                            missingFresh = mf, surplusFresh = sf }
                    end
                end
            end
        end
    end
    snapCache = { key = key, list = list, counts = counts }
    return list, counts
end
function Supply.snapshotCounts()
    Supply.snapshots()
    return snapCache.counts or { valid = 0, expired = 0, unsupported = 0 }
end
function Supply.invalidate() snapCache = {} end

---------------------------------------------------------------------------
-- The one query (v2.0 §7.2): automatic and manual entries of the same
-- person, item and direction are one entry with both sources, never added
-- up. direction: "need" (缺件／徵求) or "offer" (可能有多／供應).
---------------------------------------------------------------------------

-- Returns a list of entries { key, a, member, own, itemID, direction, qty,
-- auto = n or nil, manual = listing or nil, manuals = { listings } or nil,
-- t, fresh, rule }. One entry per person, item and direction: a provider is
-- counted once and qty is the largest single source (an automatic bag
-- candidate and a manual promise of the same things are not two supplies).
-- GF-016: every manual listing is kept in manuals (an old client may send
-- two of the same item and direction); manual is the largest of them.
function Supply.entries()
    local byKey, list = {}, {}
    local function add(a, member, own, itemID, direction, qty, t, fresh, src, payload, rule)
        local key = a .. "|" .. itemID .. "|" .. direction
        local e = byKey[key]
        if not e then
            e = { key = key, a = a, member = member, own = own, itemID = itemID, direction = direction, qty = 0, t = 0 }
            byKey[key] = e
            list[#list + 1] = e
        end
        if src == "auto" then
            e.auto = math.max(e.auto or 0, qty); e.rule = e.rule or rule
        else
            e.manuals = e.manuals or {}
            e.manuals[#e.manuals + 1] = payload
            if not e.manual or (payload.quantity or 0) > (e.manual.quantity or 0) then e.manual = payload end
        end
        e.qty = math.max(e.qty, qty) -- one gap / one supply, never two
        if t > e.t then e.t, e.fresh = t, fresh end
    end
    for _, sn in ipairs(Supply.snapshots()) do
        for id, q in pairs(sn.missing) do add(sn.a, sn.member, sn.own, id, "need", q, sn.t, sn.missingFresh, "auto", nil, sn.rule) end
        for id, q in pairs(sn.surplus) do add(sn.a, sn.member, sn.own, id, "offer", q, sn.t, sn.surplusFresh, "auto", nil, sn.rule) end
    end
    if ns.SupplyListings and Supply.manualOn() then
        for _, l in ipairs(ns.SupplyListings.activeAll()) do
            add(l.a, l.member, l.own, l.itemID, l.direction, l.quantity, l.seenT or l.createdAt, l.fresh, "manual", l)
        end
    end
    return list
end

local function online(e) return e.member and e.member.online == true end
local function better(x, y)
    local ox, oy = online(x), online(y)
    if ox ~= oy then return ox end
    if x.t ~= y.t then return x.t > y.t end
    if x.qty ~= y.qty then return x.qty > y.qty end
    return x.a < y.a
end
Supply.better = better

-- The page's three lists. Each item: { itemID, qty (mine) or nil, mine =
-- entry or nil, others = { entries }, rule, label }.
--   mine "need":  what I lack, others = who may have it
--   mine "offer": what I may have extra, others = who needs it
--   guild:        everybody else's needs and offers, by item
-- GF-FIX-F: entries = a Supply.entries() list read once by the caller (the radar).
function Supply.view(kind, entries)
    local all = {}
    -- GF-UI-H: others' manual listings of untradeable items are left out here.
    local Lst = ns.SupplyListings
    for _, e in ipairs(entries or Supply.entries()) do
        if not (Lst and Lst.shownOnPage) or Lst.shownOnPage(e) then all[#all + 1] = e end
    end
    local items, order = {}, {}
    local function itemFor(id)
        local it = items[id]
        if not it then it = { itemID = id, others = {}, needs = {}, offers = {} }; items[id] = it; order[#order + 1] = it end
        return it
    end
    if kind == "need" or kind == "offer" then
        local other = kind == "need" and "offer" or "need"
        for _, e in ipairs(all) do
            if e.own and e.direction == kind then
                local it = itemFor(e.itemID)
                it.mine, it.qty, it.rule = e, e.qty, e.rule
            end
        end
        for _, e in ipairs(all) do
            if not e.own and e.direction == other and items[e.itemID] then
                local list = items[e.itemID].others
                list[#list + 1] = e
            end
        end
    elseif kind == "board" then
        -- GF-009-16: 調貨看板 shows everything: the others' needs / offers /
        -- 臨時黑箱 (others, by needs / offers / stock) and my own (mineNeed,
        -- mineOffer, stockOwn; never in others, never counted as online).
        for _, e in ipairs(all) do
            local it = itemFor(e.itemID)
            if e.own then
                if e.direction == "stock" then it.stockOwn = e
                elseif e.direction == "need" then it.mineNeed = e
                else it.mineOffer = e end
            else
                if e.direction == "stock" then
                    if e.vault then it.vault = e else it.stock = e end -- GF-045-A: 公會倉庫 on its own line
                else
                    local list = e.direction == "need" and it.needs or it.offers
                    list[#list + 1] = e
                end
                it.others[#it.others + 1] = e
            end
            it.rule = it.rule or e.rule
        end
        for _, it in ipairs(order) do it.mine = it.mineNeed or it.mineOffer end
    else
        for _, e in ipairs(all) do
            if not e.own then
                local it = itemFor(e.itemID)
                if e.direction == "stock" and e.vault then it.vault = e -- GF-045-A
                elseif e.direction == "stock" then
                    it.stock = e -- GF-012-C: 臨時黑箱 (one entry per item, SupplyUI.stockEntries)
                else
                    local list = e.direction == "need" and it.needs or it.offers
                    list[#list + 1] = e
                end
                it.others[#it.others + 1] = e
                it.rule = it.rule or e.rule
            end
        end
    end
    for _, it in ipairs(order) do
        table.sort(it.others, better)
        table.sort(it.needs, better)
        table.sort(it.offers, better)
        local onlineN = 0
        for _, e in ipairs(it.others) do if online(e) then onlineN = onlineN + 1 end end
        it.onlineCount = onlineN
    end
    -- Items with an online match first, then any match, then the newest.
    table.sort(order, function(x, y)
        if (x.onlineCount > 0) ~= (y.onlineCount > 0) then return x.onlineCount > 0 end
        if (#x.others > 0) ~= (#y.others > 0) then return #x.others > 0 end
        local tx = x.others[1] and x.others[1].t or (x.mine and x.mine.t or 0)
        local ty = y.others[1] and y.others[1].t or (y.mine and y.mine.t or 0)
        if tx ~= ty then return tx > ty end
        return x.itemID < y.itemID
    end)
    return order
end

---------------------------------------------------------------------------
-- Items (names, icons, links) and contact
---------------------------------------------------------------------------

-- GF-009-13 fix: C_Item.GetItemInfo first (Forever answers it; the global
-- GetItemInfo gave nothing in the owner's probe).
function Supply.getItemInfo(itemID) return ns.itemInfo(itemID) end

function Supply.itemName(itemID)
    if ns.Widgets.itemFailed(itemID) then return nil end -- GF-FIX-F: never read or asked again
    local name
    if type(C_Item) == "table" and type(C_Item.GetItemNameByID) == "function" then name = ns.call(C_Item.GetItemNameByID, itemID) end
    if type(name) ~= "string" or name == "" then name = Supply.getItemInfo(itemID) end
    if type(name) == "string" and name ~= "" then return name end
    -- GF-FIX-F (中-17): one request per item until it is answered; none for a missing one.
    ns.Widgets.requestItem(itemID)
    return nil
end
-- What a row shows: the client's name, else the rule's label, else 載入中.
function Supply.itemLabel(itemID)
    local name = Supply.itemName(itemID)
    if name then return name, true end
    if ns.Widgets.itemFailed(itemID) then return ns.Widgets.TEXT.itemMissing, false end -- GF-FIX-F
    for _, r in ipairs(Rules.list) do
        local it = r.items and r.items[itemID]
        if it and it.label then return r.title .. " " .. it.label, false end
    end
    return "物品資料載入中", false
end
function Supply.itemIcon(itemID)
    local icon
    if type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then icon = ns.call(C_Item.GetItemIconByID, itemID) end
    if not icon and type(GetItemIcon) == "function" then icon = ns.call(GetItemIcon, itemID) end
    return icon
end
function Supply.itemLink(itemID)
    local _, link = Supply.getItemInfo(itemID)
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
    return nil
end

-- The neutral text a contact button puts into the whisper box (附錄 A §7.5).
function Supply.contactText(e)
    local what = Supply.itemLink(e.itemID) or Supply.itemName(e.itemID) or "這個物品"
    -- GF-012-B: 臨時黑箱's 聯絡 (the same whisper box, the same rules).
    if e.direction == "stock" then
        return ns.Themes.tr("你好，我在臨時黑箱看到你保管的") .. what .. "，方便談談嗎？"
    end
    if e.direction == "offer" then
        return "你好，我在" .. ns.Themes.supplyName() .. "看到你可能有多的" .. what .. "，請問方便談談交換方式嗎？"
    end
    return "你好，我在" .. ns.Themes.supplyName() .. "看到你在找" .. what .. "，我可能有，方便談談交換方式嗎？"
end

-- Whisper target: the roster's full name (Name-Realm), never cut by hand.
function Supply.contactName(e)
    local m = e and e.member
    local name = m and str(m.name) or ""
    if name == "" then return nil end
    return name
end

local function chatUtil(modern, legacy)
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil[modern]) == "function" then return ChatFrameUtil[modern] end
    if type(_G[legacy]) == "function" then return _G[legacy] end
    return nil
end
function Supply.canContact(e)
    if not Supply.contactName(e) or e.own then return false end
    return chatUtil("SendTellWithMessage", "ChatFrame_SendTellWithMessage") ~= nil
        or chatUtil("OpenChat", "ChatFrame_OpenChat") ~= nil
end
-- Opens the whisper box with the text in it; the player presses Enter.
function Supply.contact(e)
    local name = Supply.contactName(e)
    if not name or e.own then return false end
    local text = Supply.contactText(e)
    local withText = chatUtil("SendTellWithMessage", "ChatFrame_SendTellWithMessage")
    if withText and pcall(withText, name, text) then return true end
    local open = chatUtil("OpenChat", "ChatFrame_OpenChat")
    if open and pcall(open, "/w " .. name .. " " .. text) then return true end
    note("無法開啟密語框")
    return false
end

---------------------------------------------------------------------------
-- Diagnostics (the 同步與診斷 window only; 附錄 A §9)
---------------------------------------------------------------------------

function Supply.diagText()
    local parts = {}
    local exp, enabled = {}, {}
    for _, r in ipairs(Rules.list) do
        if r.usable then
            local list = r.state == "enabled" and enabled or exp
            list[#list + 1] = r.title .. " v" .. r.rulesVersion
        end
    end
    parts[#parts + 1] = string.format("規則庫 v%d｜正式：%s｜實驗：%s", Rules.LIBRARY_VERSION,
        #enabled > 0 and table.concat(enabled, "、") or "無", #exp > 0 and table.concat(exp, "、") or "無")
    parts[#parts + 1] = "自動集料：" .. (Supply.autoOn() and "開" or "關") .. "｜分享的餘料：" .. (Supply.shareAllOn() and "全部" or "只算身上")
        .. "｜手動刊登：" .. (Supply.manualOn() and "開" or "關")
    local function yn(v) if v == nil then return "未讀" end return v and "成功" or "失敗" end
    parts[#parts + 1] = string.format("任務讀取 %s｜背包讀取 %s｜最後掃描 %s｜缺口 %d 種、可能多 %d 種",
        yn(last.questOK), yn(last.bagOK), last.scanAt and ns.localTime(last.scanAt) or "尚未", last.missing or 0, last.surplus or 0)
    -- GF-009-15: the bank and the mailbox as last seen.
    local function seenText(kind)
        local e = Supply.seenOf(kind)
        return e and ("上次看到 " .. Supply.seenTime(e.t)) or Supply.NOT_SEEN
    end
    parts[#parts + 1] = string.format("銀行 %s｜信箱（未收） %s｜這次登入讀銀行 %d、信箱 %d 次%s", seenText("bank"), seenText("mail"),
        Supply.sourceReads.bank, Supply.sourceReads.mail,
        #Supply.missingEvents > 0 and ("｜不支援的事件：" .. table.concat(Supply.missingEvents, "、")) or "")
    local c = Supply.snapshotCounts()
    parts[#parts + 1] = string.format("收到的快照：有效 %d、過期 %d、規則版本不同 %d｜拒收的資料 %d 則",
        c.valid, c.expired, c.unsupported, stats.rejected)
    parts[#parts + 1] = string.format("這次登入：掃描 %d、標記待掃 %d、戰鬥中略過 %d、更新快照 %d、確認 %d、重送 %d",
        stats.scans, stats.dirty, stats.combatSkips, stats.published, stats.confirmed, stats.resent)
    if ns.SupplyListings then parts[#parts + 1] = ns.SupplyListings.diagText() end
    for _, p in ipairs(Rules.problems or {}) do parts[#parts + 1] = p end
    if #stats.errors > 0 then parts[#parts + 1] = "最近的狀況：" .. table.concat(stats.errors, "；") end
    return table.concat(parts, "｜")
end

function Supply.resetSession()
    for k in pairs(stats) do if type(stats[k]) == "number" then stats[k] = 0 end end
    stats.errors = {}
    last.scanAt, last.questOK, last.bagOK, last.missing, last.surplus, last.snaps = nil, nil, nil, 0, 0, {}
    timerOn, firstAt, lastAt = false, nil, nil
    Supply.started, Supply.dirty = false, false
    snapCache = {}
    Supply.open.bank, Supply.open.mail = false, false
    Supply.sourceReads.bank, Supply.sourceReads.mail = 0, 0
    last.sources, last.whereSig = nil, nil
    for k in pairs(readPending) do readPending[k] = nil end
    bagsPending = false -- GF-012-B
end
