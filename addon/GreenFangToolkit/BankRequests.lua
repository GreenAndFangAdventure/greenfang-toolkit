-- BankRequests (GF-012-D, spec v2.0 §8.2 MVP, owner 2026-11-28): 臨時黑箱
-- phase 3: 申領 → 核准／拒絕 → 已交付 → 已收到. Hand-over is always by hand
-- (the custodian trades or mails it); nothing here mails, trades or pays.
-- No quotas, no automatic approval, no item classes, nothing uploaded
-- (every group is local = true: GF Sync leaves it out).
--
-- Who writes what (one Share record group per role, each author only their own):
--   KR  the requester: their own requests (申領), 取消, 已收到
--   KD  an approver (會長, the custodian asked, a 審核幹部 of Bank.officers):
--       核准 / 拒絕 (with a short reason)
--   KA  the custodian: the reservation (預留, the only real 核准 of the
--       stock), 數量不足 (the stock was not enough when it got there), 已交付
-- A record from anybody else is stored and relayed by Share (it must be), but
-- never used: a decision counts only from someone who may decide now (the
-- current guild master by the roster, the custodian asked, an enabled
-- reviewer), not older than their list entry (revoked and appointed again:
-- the old decisions stay gone), and not older than the request. An
-- allocation counts only from the custodian the request names, not older
-- than that custodian's list entry. A request to a custodian who is no
-- longer enabled (or was appointed again after it) is void.
--
-- How a request's state is worked out (the same on every computer):
--   1. the custodian's KA entry wins: r = 已核准 (reserved), s = 數量不足,
--      d = 已交付 (完成 once the requester pressed 已收到);
--   2. else 取消 by the requester;
--   3. else the earliest valid decision (ties: the smaller author id):
--      reject = 已拒絕, approve = 已核准 (not reserved yet: counted until the
--      custodian's computer turns it into r or s);
--   4. else 等待核准. 7 days without a decision (Req.EXPIRE), or 7 days
--      approved without 已交付: 已過期 (its reservation goes).
-- The custodian's computer (Req.settle) takes valid approvals in order
-- (decision time, then key) and reserves while 可申領 is enough, else writes
-- 數量不足: two approvals of 8 for a stock of 10 reserve only one.
-- 可申領 = max(0, shared − reserved), reserved = reservations and approvals
-- not delivered and not expired; a delivered one still counts until the
-- viewer holds the custodian's stock snapshot taken at 已交付 (snapT), so the
-- hand-over and the next scan are never both taken off.
--
-- GF-012-E (owner 2026-12-02): two ways back after 核准, written only with the
-- states and fields 0.16.36 already reads (its decoders refuse a whole value
-- for one unknown letter or field), so an older computer never drops anyone's
-- records:
--   退回 (撤回核准, before 已交付): whoever may decide writes a KD entry
--       "r" whose id field has a leading 0 ("01" for 1; unb36 reads it as 1):
--       W, the withdrawal, with the reason. It overwrites my own 核准 of that
--       request. W counts from someone who may decide (not the requester),
--       not older than the request, and only after the last disputed
--       delivery (below): the earliest such W wins (ties: smaller author).
--       The custodian's computer then writes KA "s" with snapT = its time
--       (a plain 數量不足 has snapT 0): 已退回 for good, and 數量不足 to 0.16.36.
--   沒收到 (the requester, after 已交付, not after 已收到): my KR entry stays
--       "o", its id field gets a leading 0 (the request had a 沒收到) and st
--       = the time (> the delivery's t). While st > KA d's t: back to 已核准
--       (reserved, 7 days from st). The custodian's computer then rewrites
--       KA d → "r" with rt = st and snapT = the old delivery's t (a plain
--       reservation has snapT 0), so 0.16.36 sees 已核准 too. Pressing 已交付
--       again writes d with t ≥ st: a new delivery (new snapT). A W older
--       than the disputed delivery does not come back.
--   Order: 已收到; 已交付 (not disputed: a delivery beats a W); KA s marked
--   = 已退回; 數量不足; the rest as before; then a W that came before the
--   state closed (or while open) = 已退回. 已退回 reserves nothing.
-- Kept: a closed request (完成／拒絕／取消／過期／數量不足／已退回／失效) for
-- Req.KEEP (60 days) after it closed, then its author drops it.
-- Nothing runs on a timer: states are worked out when read; the custodian's
-- settle and the notices run after a record changes, at login and when the
-- page opens; never in combat (after combat instead).

local _, ns = ...
local str = ns.str

local Req = {}
ns.BankRequests = Req

Req.REQ_GROUP, Req.DEC_GROUP, Req.ALLOC_GROUP = "KR", "KD", "KA"
Req.GROUPS = { "KR", "KD", "KA" }
Req.FORMAT = "1"
Req.EXPIRE = 7 * 86400
Req.KEEP = 60 * 86400
Req.MAX_QTY = 9999
Req.NOTE_MAX = 45          -- bytes (about 15 Chinese characters)
Req.MAX_OPEN = 10          -- my requests waiting or approved at once
Req.MAX_ENTRIES = { KR = 30, KD = 60, KA = 60 }
Req.MAX_VALUE = { KR = 3200, KD = 4800, KA = 4400 }
Req.PURPOSES = { { key = "p", text = "練專業" }, { key = "d", text = "打副本" }, { key = "q", text = "解任務" },
    { key = "o", text = "其他" } }
Req.PURPOSE_NAME = {}
for _, p in ipairs(Req.PURPOSES) do Req.PURPOSE_NAME[p.key] = p.text end
Req.STATE_NAME = {
    pending = "等待核准", approved = "已核准，等保管人交付", delivered = "已交付，等申請人確認",
    done = "完成", rejected = "已拒絕", cancelled = "已取消", expired = "已過期",
    short = "數量不足，請重新申領", void = "保管人已撤銷，申領失效", withdrawn = "已退回",
}
Req.NOT_RECEIVED_TEXT = "沒收到，等保管人再交付"
Req.OPEN = { pending = true, approved = true }
Req.CLOSED = { done = true, rejected = true, cancelled = true, expired = true, short = true, void = true,
    withdrawn = true }
Req.RESULT = {
    ok = "已送出", combat = "戰鬥中，結束後再按", ["no-guild"] = "不在公會或名冊還沒載入",
    keeper = "請選一位保管人", self = "不能向自己申領", qty = "數量不對", more = "超過可申領的數量",
    purpose = "請選一個用途", full = "等待中的申領太多了，請先處理舊的", ["not-found"] = "找不到這筆申領",
    state = "這筆申領現在不能這樣做", ["no-right"] = "你不能處理這筆申領", short = "可申領的數量不夠，不能核准",
    approved = "已核准", rejected = "已拒絕", delivered = "已標記為已交付", received = "完成",
    cancelled = "已取消", withdrawn = "已退回", notreceived = "已告訴保管人沒收到",
    -- GF-030-C (R13-2, R13-20): every entry still matters (60 at most go out).
    records = "處理中的紀錄已滿，請等舊的申領結束（或對方按已收到）再試",
}

local stats = { builds = 0, settled = 0, reserved = 0, short = 0, ignored = 0, rejected = 0, healed = 0,
    pruned = 0, pushed = 0, waited = 0, withdrawn = 0, reverted = 0, adopted = 0, full = 0, failed = 0,
    relayed = 0, resent = 0 } -- GF-031-B (R13-11): approvals waiting to come straight from their author; mine sent again
Req.stats = stats
local resentAt = {} -- GF-031-B (R13-11): [custodian] = when my KD last went to them (ns.now)

local function S() return ns.Share end
local function B() return ns.Bank end
local function K() return ns.BankStock end
local function b36(n) return ns.Share.b36(n) end
local function unb36(s) return ns.Share.unb36(s) end
local function now() return math.floor(S().serverNow()) end

local function validA(a) return type(a) == "string" and a ~= "" and a:find("^[%w%-]+$") ~= nil end

-- A note or reason: the player's own words, cleaned (no |-codes, no control
-- characters, at most Req.NOTE_MAX bytes), with the wire's separators escaped.
function Req.clean(s) return ns.cleanText(str(s), Req.NOTE_MAX) end
local function esc(s)
    return (str(s):gsub("[%%;,/~]", function(c) return string.format("%%%02X", c:byte()) end))
end
local function unesc(s) return (s:gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end)) end
Req.esc, Req.unesc = esc, unesc

local function timeOk(t) return t and t >= S().EPOCH and t <= S().serverNow() + S().FUTURE end

---------------------------------------------------------------------------
-- Wire values (format 1): "1;" .. entries joined by "/", fields by ",".
--   KR  <id>,<keeperA>,<itemID>,<qty>,<purpose>,<created>,<state>,<stateT>,<note>
--       state o = 申領中, c = 取消, g = 已收到; purpose p / d / q / o
--   KD  <requesterA>,<id>,<a|r>,<t>,<reason>          (a = 核准, r = 拒絕)
--   KA  <requesterA>,<id>,<r|s|d>,<itemID>,<qty>,<t>,<reservedT>,<byA>,<snapT>
--       r = 預留, s = 數量不足, d = 已交付; byA = whose approval; snapT = my
--       stock snapshot's time at 已交付 (0 otherwise)
-- GF-012-E (same fields, same letters; 0.16.36 reads them all):
--   KR  <id> with a leading "0" = this request had a 沒收到 (st = its time)
--   KD  "r" with a leading "0" on <id> = 退回 (W), <reason> its reason
--   KA  s with snapT ≠ 0 = 已退回 (snapT = its time); r with snapT ≠ 0 =
--       open again after a 沒收到 (snapT = the disputed delivery's t)
-- Numbers base 36. A value longer than Req.MAX_VALUE, more entries than
-- Req.MAX_ENTRIES, a repeated key or any bad field: refused (never stored).
---------------------------------------------------------------------------

local function entriesOf(v, g)
    if type(v) ~= "string" or #v > Req.MAX_VALUE[g] then return nil end
    local body = v:match("^1;(.*)$")
    if not body then return nil end
    local out = {}
    if body == "" then return out end
    for item in (body .. "/"):gmatch("([^/]*)/") do
        if #out >= Req.MAX_ENTRIES[g] then return nil end
        local f = {}
        for x in (item .. ","):gmatch("([^,]*),") do f[#f + 1] = x end
        out[#out + 1] = f
    end
    return out
end

local function bad() stats.rejected = stats.rejected + 1; return nil end
-- GF-012-E: an id field with a leading 0 ("01") marks 沒收到 (KR) / 退回 (KD).
local function zeroMarked(s) return #s > 1 and s:sub(1, 1) == "0" end

function Req.decodeKR(v)
    local list = entriesOf(v, "KR")
    if not list then return bad() end
    local out, seen = {}, {}
    for _, f in ipairs(list) do
        if #f ~= 9 then return bad() end
        local e = { id = unb36(f[1]), keeper = f[2], itemID = unb36(f[3]), qty = unb36(f[4]), purpose = f[5],
            created = unb36(f[6]), state = f[7], st = unb36(f[8]) }
        if not e.id or seen[e.id] or not validA(e.keeper) or not e.itemID or e.itemID <= 0 or not e.qty
            or e.qty < 1 or e.qty > Req.MAX_QTY or not Req.PURPOSE_NAME[e.purpose] or not timeOk(e.created)
            or not (e.state == "o" or e.state == "c" or e.state == "g") or not timeOk(e.st) or e.st < e.created then
            return bad()
        end
        e.note = Req.clean(unesc(f[9]))
        if zeroMarked(f[1]) then e.nr = true end
        seen[e.id] = true
        out[#out + 1] = e
    end
    return out
end

function Req.decodeKD(v)
    local list = entriesOf(v, "KD")
    if not list then return bad() end
    local out, seen = {}, {}
    for _, f in ipairs(list) do
        if #f ~= 5 then return bad() end
        local e = { req = f[1], id = unb36(f[2]), d = f[3], t = unb36(f[4]) }
        local key = e.id and (e.req .. ":" .. f[2])
        if not validA(e.req) or not e.id or seen[key] or not (e.d == "a" or e.d == "r") or not timeOk(e.t) then return bad() end
        e.reason = Req.clean(unesc(f[5]))
        if e.d == "r" and zeroMarked(f[2]) then e.w = true end
        e.key = e.req .. ":" .. b36(e.id)
        seen[key] = true
        out[#out + 1] = e
    end
    return out
end

function Req.decodeKA(v)
    local list = entriesOf(v, "KA")
    if not list then return bad() end
    local out, seen = {}, {}
    for _, f in ipairs(list) do
        if #f ~= 9 then return bad() end
        local e = { req = f[1], id = unb36(f[2]), state = f[3], itemID = unb36(f[4]), qty = unb36(f[5]),
            t = unb36(f[6]), rt = unb36(f[7]), by = f[8], snapT = unb36(f[9]) }
        if not validA(e.req) or not e.id or not (e.state == "r" or e.state == "s" or e.state == "d")
            or not e.itemID or e.itemID <= 0 or not e.qty or e.qty < 1 or e.qty > Req.MAX_QTY
            or not timeOk(e.t) or not timeOk(e.rt) or e.rt > e.t or not validA(e.by) or not e.snapT
            or (e.snapT ~= 0 and not timeOk(e.snapT)) then
            return bad()
        end
        e.key = e.req .. ":" .. b36(e.id)
        if seen[e.key] then return bad() end
        seen[e.key] = true
        out[#out + 1] = e
    end
    return out
end

function Req.decode(g, v)
    if g == "KR" then return Req.decodeKR(v) end
    if g == "KD" then return Req.decodeKD(v) end
    if g == "KA" then return Req.decodeKA(v) end
    return nil
end

local function sortedKeys(t, less)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out, less)
    return out
end

function Req.encode(g, entries)
    local parts = {}
    if g == "KR" then
        for _, id in ipairs(sortedKeys(entries)) do
            local e = entries[id]
            parts[#parts + 1] = table.concat({ (e.nr and "0" or "") .. b36(id), e.keeper, b36(e.itemID), b36(e.qty),
                e.purpose, b36(e.created),
                e.state, b36(e.st), esc(Req.clean(e.note)) }, ",")
        end
    elseif g == "KD" then
        for _, key in ipairs(sortedKeys(entries)) do
            local e = entries[key]
            local w = e.w and e.d == "r"
            parts[#parts + 1] = table.concat({ e.req, (w and "0" or "") .. b36(e.id), e.d, b36(e.t),
                esc(Req.clean(e.reason)) }, ",")
        end
    elseif g == "KA" then
        for _, key in ipairs(sortedKeys(entries)) do
            local e = entries[key]
            parts[#parts + 1] = table.concat({ e.req, b36(e.id), e.state, b36(e.itemID), b36(e.qty), b36(e.t),
                b36(e.rt), e.by, b36(e.snapT or 0) }, ",")
        end
    else
        return nil
    end
    return Req.FORMAT .. ";" .. table.concat(parts, "/")
end

---------------------------------------------------------------------------
-- My own entries (the original on this computer, per character):
-- GreenFangToolkitDB.bank.guilds[<guild>].req[<my author id>] =
--   { seq = n, KR = { [id] = entry }, KD = { [key] = entry }, KA = { [key] = entry } }
---------------------------------------------------------------------------

-- peek: do not create anything (Share asks every character for its values).
function Req.mine(peek)
    local g = B().guildData()
    local a = S().selfAuthor()
    if not g or not a then return nil end
    if peek and (type(g.req) ~= "table" or type(g.req[a]) ~= "table") then return nil end
    if type(g.req) ~= "table" then g.req = {} end
    local m = g.req[a]
    if type(m) ~= "table" then m = {}; g.req[a] = m end
    if type(m.seq) ~= "number" then m.seq = 0 end
    if type(m.pubT) ~= "table" then m.pubT = {} end -- GF-030-C: the t of my last record per group
    for _, gr in ipairs(Req.GROUPS) do
        if type(m[gr]) ~= "table" then m[gr] = {} end
        for k, e in pairs(m[gr]) do if type(e) ~= "table" then m[gr][k] = nil end end
    end
    return m
end

-- My value of a group now, or nil when I have nothing and never sent it.
function Req.ownValue(g)
    local m = Req.mine(true)
    if not m then return nil end
    local a = S().selfAuthor()
    if not next(m[g]) and not S().get(a, g) then return nil end
    return Req.encode(g, m[g])
end

-- GF-030-C (R13-2): a value that did not go out (refused by my own
-- decoder, the clock) is counted and shown in 同步與診斷.
Req.lastFailed = nil
local function publish(g)
    local v = Req.ownValue(g)
    if not v then return "none" end
    local r = S().ownRecord(g, v)
    local m = Req.mine(true)
    local rec = S().get(S().selfAuthor(), g)
    if r == "stored" or r == "same" then
        if m and rec then m.pubT = m.pubT or {}; m.pubT[g] = rec.t end
    else
        stats.failed = stats.failed + 1
        Req.lastFailed = g .. " " .. tostring(r)
    end
    return r
end
Req.publish = publish

---------------------------------------------------------------------------
-- Everybody's requests (worked out from the records; kept until a record,
-- the lists, the roster or the stock changes, or the minute turns)
---------------------------------------------------------------------------

Req.version = 0
local view = {}
function Req.invalidate() view = {} end

local function keyOf(a, id) return a .. ":" .. b36(id) end
Req.keyOf = keyOf

local function viewKey()
    local cur, oc = B().current(), B().officers()
    return table.concat({ Req.version, K().dataVersion, cur.state, cur.list and cur.list.epoch or 0, tostring(cur.leader),
        oc.state, oc.list and oc.list.epoch or 0, tostring(ns.Roster.version), math.floor(now() / 60) }, "|")
end

-- The custodian holder (BankStock.holders) of author a, or nil.
local function holderOf(a)
    for _, h in ipairs((K().holders())) do if h.a == a then return h end end
    return nil
end
-- The newest time in a custodian's snapshot as I hold it (bags part, tabs).
-- GF-030-C (R13-32): with itemID, the time of the place a hand-over of it
-- shows in: the bags part when it lists the item (a trade or a letter takes
-- it from the bags), else the oldest tab that lists it; nowhere listed: no
-- time can count it twice (math.huge).
function Req.snapOf(h, itemID)
    if not h then return 0 end
    if itemID then
        if h.bags and h.bags[itemID] then return h.bagsT or 0 end
        local t
        for _, tab in pairs(h.tabs or {}) do
            if tab.n and tab.n[itemID] and tab.t and (not t or tab.t < t) then t = tab.t end
        end
        return t or math.huge
    end
    local t = h.bagsT or 0
    for _, tab in pairs(h.tabs or {}) do if tab.t and tab.t > t then t = tab.t end end
    return t
end
-- How many of an item a custodian shares now.
function Req.shared(a, itemID)
    local h = holderOf(a)
    if not h then return 0 end
    return (h.bags[itemID] or 0) + (h.bank[itemID] or 0)
end

-- Who may decide request v now (author d, at time t): the current guild
-- master by the roster, the custodian asked (enabled, not older than the
-- entry), an enabled reviewer (not older than the entry).
local function mayDecide(d, v, t, leaderA)
    if not validA(d) then return false end
    if d == leaderA then return true end
    if d == v.keeper then
        local on, e = B().isCustodian(d)
        return on == true and t >= e.epoch
    end
    local on, e = B().isOfficer(d)
    return on == true and t >= e.epoch
end
Req.mayDecide = mayDecide

-- GF-012-E: the earliest withdrawal (W) not older than thr.
local function pickW(v, thr)
    local best
    for _, w in ipairs(v.ws or {}) do
        if w.t >= thr and (not best or w.t < best.t or (w.t == best.t and w.a < best.a)) then best = w end
    end
    return best
end

-- 沒收到 against the custodian's delivery A (KA d): the requester's st after it.
local function disputedBy(e, A)
    return e.nr == true and A ~= nil and A.state == "d" and e.state ~= "g" and e.st > A.t
end
Req.disputedBy = disputedBy

-- GF-030-C (R13-4): a KA entry is this request's only when it is not older
-- than the request (rt >= created: a number used again does not take over an
-- old one) and has its item and quantity.
local function allocFits(e, v)
    return e ~= nil and e.itemID == v.itemID and e.qty == v.qty and (e.rt or 0) >= v.created
end
Req.allocFits = allocFits

-- GF-030-C (R13-31): is a still in the guild (roster not read yet: yes).
local function inGuild(a)
    if not (ns.Roster and ns.Roster.current()) then return true end
    return S().memberFor(a) ~= nil or a == S().selfAuthor()
end

local function derive(v, t)
    local A = v.alloc
    local E = Req.EXPIRE
    local disputed = disputedBy(v.e, A)
    -- A W counts only after the last delivery that the requester disputed.
    local thr = 0
    if disputed then thr = A.t + 1
    elseif A and A.state == "r" and A.snapT > 0 then thr = A.snapT + 1 end
    local W = pickW(v, thr)
    if v.e.state == "g" then
        v.state, v.closedAt = "done", v.e.st
    elseif A and A.state == "d" and not disputed then
        v.state, v.at = "delivered", A.t
        v.closedAt = A.t
    elseif A and A.state == "s" and A.snapT > 0 then
        v.state, v.closedAt = "withdrawn", A.t
        W = W or pickW(v, 0)
    elseif A and A.state == "s" then
        v.state, v.closedAt = "short", A.t
    elseif disputed and v.e.state == "c" then
        v.state, v.closedAt = "cancelled", v.e.st
    elseif disputed then
        if t - v.e.st >= E then v.state, v.closedAt = "expired", v.e.st + E
        else v.state, v.reserved, v.notReceived = "approved", true, true end
    elseif A and A.state == "r" and v.e.state == "c" then
        v.state, v.closedAt = "cancelled", v.e.st
    elseif A and A.state == "r" then
        if t - A.rt >= E then v.state, v.closedAt = "expired", A.rt + E
        else
            v.state, v.reserved = "approved", true
            if A.snapT > 0 and v.e.nr then v.notReceived = true end
        end
    elseif v.e.state == "c" then
        v.state, v.closedAt = "cancelled", v.e.st
    elseif v.decision and v.decision.d == "r" then
        v.state, v.closedAt = "rejected", v.decision.t
    elseif v.decision then
        if t - v.decision.t >= E then v.state, v.closedAt = "expired", v.decision.t + E
        else v.state, v.provisional = "approved", true end
    elseif t - v.e.created >= E then
        v.state, v.closedAt = "expired", v.e.created + E
    else
        v.state = "pending"
    end
    -- 退回 while it was open, or before it closed some other way (never over
    -- 完成 or 已交付).
    if W and v.state ~= "withdrawn" and v.state ~= "done" and v.state ~= "delivered"
        and (Req.OPEN[v.state] or (v.closedAt and v.closedAt > W.t)) then
        v.state, v.closedAt, v.reserved, v.provisional, v.notReceived = "withdrawn", W.t, nil, nil, nil
    end
    if v.state == "withdrawn" then v.withdraw = W end
    if not v.keeperOk and (v.state == "pending" or v.state == "approved") then
        -- GF-030-C (R13-2): one fixed time (the last thing that happened), so
        -- a void request is cleaned up like the others.
        local at = math.max(v.created, v.e.st or 0, v.decision and v.decision.t or 0, A and A.t or 0)
        if v.keeperEpoch and v.keeperEpoch > at then at = v.keeperEpoch end
        v.state, v.reserved, v.provisional, v.closedAt, v.notReceived = "void", nil, nil, math.min(at, t), nil
    end
end

-- { list = { request views }, byKey, reserve = { [keeper] = { [itemID] = qty } },
--   firm (reservations only, no approvals still waiting for the custodian) }.
-- A request view: { key, req, id, e (its KR entry), keeper, itemID, qty,
-- purpose, note, created, alloc, decision, state, reserved, provisional,
-- at (newest event), closedAt }.
function Req.view()
    local key = viewKey()
    if view.key == key then return view end
    stats.builds = stats.builds + 1
    local t = now()
    local s = S().store()
    local out = { key = key, list = {}, byKey = {}, reserve = {}, firm = {}, orphans = {} }
    view = out
    if not s or B().current().state ~= "ok" then return out end
    local leaderA = B().rosterLeader()
    local allocs, decs = {}, {}
    for a, groups in pairs(s.rec) do
        if groups.KR then
            for _, e in ipairs(S().decoded(a, "KR") or {}) do
                local v = { key = keyOf(a, e.id), req = a, id = e.id, e = e, keeper = e.keeper, itemID = e.itemID,
                    qty = e.qty, purpose = e.purpose, note = e.note, created = e.created, at = e.st }
                local on, ke = B().isCustodian(e.keeper)
                v.keeperOk = on == true and e.created >= ke.epoch and inGuild(e.keeper)
                v.keeperEpoch = ke and ke.epoch
                out.list[#out.list + 1] = v
                out.byKey[v.key] = v
            end
        end
        if groups.KA then
            for _, e in ipairs(S().decoded(a, "KA") or {}) do allocs[#allocs + 1] = { a = a, e = e } end
        end
        if groups.KD then
            -- GF-031-B (R13-11): did this KD come straight from its author (or is it mine)?
            local direct = groups.KD.fromAuthor == true or a == S().selfAuthor()
            for _, e in ipairs(S().decoded(a, "KD") or {}) do decs[#decs + 1] = { a = a, e = e, direct = direct } end
        end
    end
    -- Allocations: only from the custodian the request names, for this
    -- request (GF-030-C R13-4: not older than it, same item and quantity).
    -- GF-030-C (R13-14): no longer compared with the custodian's list entry:
    -- a request older than the entry is 失效 anyway while open, and a
    -- delivery stays a delivery after the custodian is revoked.
    -- Without the request (not here yet): counted while it holds stock, if
    -- its author is an enabled custodian.
    for _, x in ipairs(allocs) do
        local v = out.byKey[x.e.key]
        if v then
            if x.a == v.keeper and allocFits(x.e, v) then v.alloc = x.e
            else stats.ignored = stats.ignored + 1 end
        else
            local on, ke = B().isCustodian(x.a)
            if on and x.e.t >= ke.epoch then out.orphans[#out.orphans + 1] = { keeper = x.a, e = x.e } end
        end
    end
    -- Decisions: only from someone who may decide; the earliest wins.
    for _, x in ipairs(decs) do
        local v = out.byKey[x.e.key]
        if v and x.e.w then
            -- GF-012-E: a withdrawal, never a decision; not the requester's own.
            if x.a ~= v.req and x.e.t >= v.created and mayDecide(x.a, v, x.e.t, leaderA) then
                v.ws = v.ws or {}
                v.ws[#v.ws + 1] = { a = x.a, t = x.e.t, reason = x.e.reason }
            else
                stats.ignored = stats.ignored + 1
            end
        elseif v and x.a ~= v.req and x.e.t >= v.created and mayDecide(x.a, v, x.e.t, leaderA) then
            -- GF-031-B (R13-11): never the requester's own (only the buttons kept it out).
            local d = v.decision
            if not d or x.e.t < d.t or (x.e.t == d.t and x.a < d.a) then
                v.decision = { a = x.a, d = x.e.d, t = x.e.t, reason = x.e.reason, direct = x.direct }
            end
        elseif v then
            stats.ignored = stats.ignored + 1
        end
    end
    local snaps = {}
    local function snapFor(a, itemID)
        local k = a .. ":" .. tostring(itemID)
        if snaps[k] == nil then snaps[k] = Req.snapOf(holderOf(a), itemID) end
        return snaps[k]
    end
    local function add(tbl, a, id, q)
        tbl[a] = tbl[a] or {}
        tbl[a][id] = (tbl[a][id] or 0) + q
    end
    for _, v in ipairs(out.list) do
        derive(v, t)
        if v.decision and v.decision.t > (v.at or 0) then v.at = v.decision.t end
        if v.alloc and v.alloc.t > (v.at or 0) then v.at = v.alloc.t end
        if v.state == "approved" then
            add(out.reserve, v.keeper, v.itemID, v.qty)
            if v.reserved then add(out.firm, v.keeper, v.itemID, v.qty) end
        elseif (v.state == "delivered" or v.state == "done") and v.alloc and v.alloc.state == "d"
            and v.alloc.snapT > snapFor(v.keeper, v.itemID) then
            v.pendingSnap = true
            add(out.reserve, v.keeper, v.itemID, v.qty)
            add(out.firm, v.keeper, v.itemID, v.qty)
        end
    end
    for _, o in ipairs(out.orphans) do
        local e = o.e
        -- (a request no longer here: its r (also one opened again after 沒收到,
        -- 7 days from rt) or its delivery until the snapshot; s never)
        if (e.state == "r" and t - e.rt < Req.EXPIRE) or (e.state == "d" and e.snapT > snapFor(o.keeper, e.itemID)) then
            add(out.reserve, o.keeper, e.itemID, e.qty)
            add(out.firm, o.keeper, e.itemID, e.qty)
        end
    end
    table.sort(out.list, function(x, y)
        if (x.at or 0) ~= (y.at or 0) then return (x.at or 0) > (y.at or 0) end
        return x.key < y.key
    end)
    return out
end

function Req.get(key) return Req.view().byKey[key] end

-- 可申領 of one custodian: max(0, shared − reserved).
function Req.available(keeper, itemID)
    local r = Req.view().reserve[keeper]
    return math.max(0, Req.shared(keeper, itemID) - (r and r[itemID] or 0))
end
-- 可申領 of an item over every custodian (a stock row; places = its places).
function Req.itemAvailable(item)
    local n = 0
    for _, p in ipairs(item.places or {}) do n = n + Req.available(p.h.a, item.itemID) end
    return n
end

---------------------------------------------------------------------------
-- What I may do with a request now
---------------------------------------------------------------------------

local function me() return S().selfAuthor() end

-- May I decide (核准／拒絕) requests to this custodian? (the guild master by
-- both the game and the roster, the custodian asked, an enabled reviewer)
function Req.canDecide(v)
    local a = me()
    if not a or not v then return false end
    if B().authority() == "leader" then return true end
    if a == v.keeper then return (B().isCustodian(a)) == true end
    return (B().isOfficer(a)) == true
end

-- The buttons of a request for me now, in order: approve / reject /
-- withdraw / deliver / received / notreceived / cancel (two at most).
function Req.actions(v)
    local out = {}
    local a = me()
    if not v or not a then return out end
    if v.state == "pending" and v.req ~= a and Req.canDecide(v) then
        out[#out + 1] = "approve"; out[#out + 1] = "reject"
    end
    if v.state == "approved" and v.req ~= a and Req.canDecide(v) then out[#out + 1] = "withdraw" end
    if v.state == "approved" and v.keeper == a and (B().isCustodian(a)) then out[#out + 1] = "deliver" end
    if v.state == "delivered" and v.req == a then out[#out + 1] = "received"; out[#out + 1] = "notreceived" end
    if (v.state == "pending" or v.state == "approved") and v.req == a then out[#out + 1] = "cancel" end
    return out
end
Req.ACTION_TEXT = { approve = "核准", reject = "拒絕", deliver = "已交付", received = "已收到", cancel = "取消",
    withdraw = "退回", notreceived = "沒收到" }

-- The words of a request's state on the page.
function Req.stateText(v)
    if not v then return "" end
    if v.state == "approved" and v.notReceived then return Req.NOT_RECEIVED_TEXT end
    return Req.STATE_NAME[v.state] or v.state
end

-- Does this request wait for me? (my decision, or mine to hand over)
local function waitsForMe(v, a)
    return v.req ~= a and ((v.state == "pending" and Req.canDecide(v)) or (v.state == "approved" and v.keeper == a))
end
Req.waitsForMe = function(v) return waitsForMe(v, me()) end

-- 要我處理的: requests waiting for my decision (not my own), approved ones I
-- hand over, then (GF-012-E) approved ones I may still 退回. 我的申領: mine,
-- newest first.
function Req.todo()
    local out, later, a = {}, {}, me()
    for _, v in ipairs(Req.view().list) do
        if waitsForMe(v, a) then out[#out + 1] = v
        elseif v.req ~= a and v.state == "approved" and Req.canDecide(v) then later[#later + 1] = v end
    end
    for _, v in ipairs(later) do out[#out + 1] = v end
    return out
end
function Req.minelist()
    local out, a = {}, me()
    for _, v in ipairs(Req.view().list) do if v.req == a then out[#out + 1] = v end end
    return out
end
-- The badge counts only what waits for me (not the ones I may only 退回).
function Req.todoCount()
    local n, a = 0, me()
    for _, v in ipairs(Req.view().list) do if waitsForMe(v, a) then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Writing (each only into my own record)
---------------------------------------------------------------------------

local function changed()
    Req.version = Req.version + 1
    if Req.onChanged then Req.onChanged() end
end

local function openCount(m)
    local n = 0
    for _, v in ipairs(Req.minelist()) do if Req.OPEN[v.state] then n = n + 1 end end
    return n
end
-- GF-009-17: my requests waiting or approved now (what create's "full" counts).
function Req.openCount() return openCount() end

-- Keep a group within its entry limit (GF-030-C, R13-2 / R13-20): room for
-- `extra` more entries by dropping the oldest entries that no longer matter
-- (dropAt(key) = when it may go, nil = keep it). false (nothing dropped)
-- when there is not enough of them: the caller refuses the change, so the
-- value never grows past what everyone (my own decoder too) accepts.
local function fit(m, g, dropAt, extra)
    local keys = {}
    for k in pairs(m[g]) do keys[#keys + 1] = k end
    local over = #keys + (extra or 0) - Req.MAX_ENTRIES[g]
    if over <= 0 then return true end
    local can = {}
    for _, k in ipairs(keys) do
        local at = dropAt(k, m[g][k])
        if at then can[#can + 1] = { k = k, at = at } end
    end
    if #can < over then stats.full = stats.full + 1; return false end
    table.sort(can, function(x, y)
        if x.at ~= y.at then return x.at < y.at end
        return tostring(x.k) < tostring(y.k)
    end)
    for i = 1, over do m[g][can[i].k] = nil; stats.pruned = stats.pruned + 1 end
    return true
end
Req.fit = fit

-- What may go to make room (the time it may go after, or nil = keep):
--   KR  my request once it is closed (or gone from the view);
--   KD / KA  the request closed at least Req.EXPIRE ago and asked at least
--       Req.EXPIRE ago (without the entry it can only work out as closed),
--       never 已交付 still waiting for 已收到; an entry whose request is gone
--       (KD) or that is not this request's (KA: R13-4) at once; a KA whose
--       request is not here, after Req.EXPIRE.
local DROP = {}
DROP.KR = function(id, e)
    local v = Req.get(keyOf(me(), id))
    if not v then return e.st or 0 end
    return v.closedAt
end
local function settledLongAgo(v, t)
    return v.closedAt and not Req.OPEN[v.state] and v.state ~= "delivered"
        and t - v.closedAt >= Req.EXPIRE and t - v.created >= Req.EXPIRE
end
DROP.KD = function(key, e)
    local v = Req.get(key)
    if not v then return e.t end
    if e.d == "a" and not e.w and v.alloc then return e.t end -- the custodian took it over (Req.prune drops it too)
    if settledLongAgo(v, now()) then return v.closedAt end
    return nil
end
DROP.KA = function(key, e)
    local v = Req.get(key)
    local t = now()
    if not v then return (t - (e.t or 0) >= Req.EXPIRE) and e.t or nil end
    if not allocFits(e, v) then return e.t end
    if settledLongAgo(v, t) then return v.closedAt end
    return nil
end
Req.DROP = DROP
-- Room for one more entry under key in group g (none needed when key is there).
local function room(m, g, key)
    if m[g][key] ~= nil then return true end
    return fit(m, g, DROP[g], 1)
end

-- GF-030-C (R13-4): my next request number: after my saved number, my own
-- entries and every number the guild still holds for me (my KR record, KD
-- and KA entries naming me), so a number is never used twice.
local function nextSeq(m, a)
    local n = m.seq
    for id in pairs(m.KR) do if type(id) == "number" and id > n then n = id end end
    local s = S().store()
    for author, groups in pairs(s and s.rec or {}) do
        if author == a and groups.KR then
            for _, e in ipairs(S().decoded(a, "KR") or {}) do if e.id > n then n = e.id end end
        end
        for _, g in ipairs({ "KD", "KA" }) do
            if groups[g] then
                for _, e in ipairs(S().decoded(author, g) or {}) do if e.req == a and e.id > n then n = e.id end end
            end
        end
    end
    return n + 1
end
Req.nextSeq = nextSeq

-- opts = { keeper = a, itemID, qty, purpose = "p" | "d" | "q" | "o", note }.
function Req.create(opts)
    if ns.inCombat() then return "combat" end
    opts = opts or {}
    local m = Req.mine()
    local a = me()
    if not m or not a or B().current().state ~= "ok" then return "no-guild" end
    local keeper = opts.keeper
    if not validA(keeper) or not (B().isCustodian(keeper)) or not S().memberFor(keeper) then return "keeper" end
    if keeper == a then return "self" end
    local qty = tonumber(opts.qty)
    local itemID = tonumber(opts.itemID)
    if not itemID or itemID <= 0 or not qty or qty ~= math.floor(qty) or qty < 1 or qty > Req.MAX_QTY then return "qty" end
    if qty > Req.available(keeper, itemID) then return "more" end
    if not Req.PURPOSE_NAME[opts.purpose] then return "purpose" end
    if openCount(m) >= Req.MAX_OPEN then return "full" end
    if not fit(m, "KR", DROP.KR, 1) then return "records" end
    m.seq = nextSeq(m, a)
    local t = now()
    m.KR[m.seq] = { keeper = keeper, itemID = itemID, qty = qty, purpose = opts.purpose, created = t, state = "o", st = t,
        note = Req.clean(opts.note) }
    publish("KR")
    changed()
    return "ok", keyOf(a, m.seq)
end

local function myEntry(key)
    local m = Req.mine()
    local a, id = key:match("^(.+):([0-9a-z]+)$")
    id = id and unb36(id)
    if not m or a ~= me() or not id then return nil end
    return m.KR[id], m
end

function Req.cancel(key)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    local e = myEntry(key)
    if not v or not e then return "not-found" end
    if not (v.state == "pending" or v.state == "approved") then return "state" end
    -- (st never goes back: after 沒收到 the cancel stays later than the delivery)
    e.state, e.st = "c", math.max(now(), e.created, e.st or 0)
    publish("KR")
    changed()
    return "cancelled"
end

function Req.received(key)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    local e = myEntry(key)
    if not v or not e then return "not-found" end
    if v.state ~= "delivered" then return "state" end
    e.state, e.st = "g", math.max(now(), e.created)
    publish("KR")
    changed()
    return "received"
end

-- GF-012-E 沒收到 (the requester, after 已交付, never after 已收到): back to
-- 已核准, reserved again; the custodian's computer opens its KA again.
function Req.notReceived(key)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    local e = myEntry(key)
    if not v or not e then return "not-found" end
    if v.state ~= "delivered" or not v.alloc then return "state" end
    e.nr = true
    e.state, e.st = "o", math.max(now(), e.created, v.alloc.t + 1)
    publish("KR")
    changed()
    return "notreceived"
end

-- My KA entry for request v when it is this request's (GF-030-C R13-4: an
-- entry left from an old request with the same number is not).
local function liveKA(m, v) local A = m.KA[v.key]; return allocFits(A, v) and A or nil end
Req.liveKA = liveKA

-- Write my allocation for request v (the custodian's computer only). false
-- when there is no room (GF-030-C R13-2: nothing written).
local function allocate(m, v, state, by)
    if not room(m, "KA", v.key) then return false end
    local t = now()
    local old = liveKA(m, v)
    m.KA[v.key] = { req = v.req, id = v.id, state = state, itemID = v.itemID, qty = v.qty, t = t,
        rt = old and old.rt or t, by = by, snapT = 0 }
    if state == "r" then stats.reserved = stats.reserved + 1 elseif state == "s" then stats.short = stats.short + 1 end
    return true
end

-- The custodian's computer: valid approvals of requests to me become a
-- reservation (r) while 可申領 is enough, else 數量不足 (s). In order of the
-- decision time, then key. Returns how many were written.
local pendingSettle = false
function Req.settle()
    if ns.inCombat() then pendingSettle = true; stats.waited = stats.waited + 1; return 0 end
    pendingSettle = false
    local a = me()
    if not a or not (B().isCustodian(a)) then return 0 end
    local m = Req.mine()
    if not m then return 0 end
    local v0 = Req.view()
    -- GF-012-E first: what 0.16.36 must see too. A W → KA s marked (已退回);
    -- a 沒收到 → my KA d back to r (open again; rt = st, snapT = that delivery).
    local fixed = 0
    for _, v in ipairs(v0.list) do
        local A = liveKA(m, v)
        if v.keeper == a and v.state == "withdrawn" and v.withdraw and not (A and A.state == "s" and (A.snapT or 0) > 0)
            and room(m, "KA", v.key) then
            local t = math.max(now(), v.withdraw.t)
            m.KA[v.key] = { req = v.req, id = v.id, state = "s", itemID = v.itemID, qty = v.qty, t = t,
                rt = math.max(v.created, math.min(A and A.rt or t, t)), by = v.withdraw.a, snapT = t }
            fixed = fixed + 1; stats.withdrawn = stats.withdrawn + 1
        elseif v.keeper == a and A and A.state == "d" and disputedBy(v.e, A) then
            local t = math.max(now(), v.e.st)
            m.KA[v.key] = { req = v.req, id = v.id, state = "r", itemID = A.itemID, qty = A.qty, t = t, rt = v.e.st,
                by = A.by, snapT = A.t }
            fixed = fixed + 1; stats.reverted = stats.reverted + 1
        end
    end
    if fixed > 0 then
        publish("KA")
        Req.version = Req.version + 1
        v0 = Req.view()
    end
    -- GF-031-B (GF-REVIEW-13 R13-11, D-029): an approval is reserved here only
    -- when its record came straight from the one who approved (a copy only
    -- relayed may be a forgery under the guild master's name). It stays
    -- 已核准 to everyone meanwhile; the approver's toolkit sends it to me
    -- again when I am online (Req.resendMine).
    local wait, relayed = {}, 0
    for _, v in ipairs(v0.list) do
        if v.keeper == a and v.provisional and not liveKA(m, v) then
            if v.decision.direct then wait[#wait + 1] = v else relayed = relayed + 1 end
        end
    end
    stats.relayed = relayed
    if #wait == 0 then
        if fixed > 0 then changed() end
        return fixed
    end
    table.sort(wait, function(x, y)
        if x.decision.t ~= y.decision.t then return x.decision.t < y.decision.t end
        return x.key < y.key
    end)
    local used, wrote = {}, 0
    for _, v in ipairs(wait) do
        local firm = v0.firm[a] and v0.firm[a][v.itemID] or 0
        local left = Req.shared(a, v.itemID) - firm - (used[v.itemID] or 0)
        local st = left >= v.qty and "r" or "s"
        -- GF-030-C (R13-2): no room: it waits (still 已核准 to everyone).
        if not allocate(m, v, st, v.decision.a) then break end
        if st == "r" then used[v.itemID] = (used[v.itemID] or 0) + v.qty end
        wrote = wrote + 1
    end
    stats.settled = stats.settled + wrote
    if wrote > 0 or fixed > 0 then publish("KA") end
    changed()
    return wrote + fixed
end

-- 核准: the custodian reserves at once (if 可申領 is enough); the guild master
-- or a reviewer writes the decision (only when 可申領 is enough now, the
-- custodian's computer checks again).
function Req.approve(key)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    if not v then return "not-found" end
    if v.state ~= "pending" then return "state" end
    if v.req == me() or not Req.canDecide(v) then return "no-right" end
    local m = Req.mine()
    if not m then return "no-guild" end
    if v.keeper == me() then
        Req.settle()
        v = Req.get(key)
        if not v or v.state ~= "pending" then return "state" end
        if Req.available(v.keeper, v.itemID) < v.qty then return "short" end
        if not allocate(m, v, "r", me()) then return "records" end
        publish("KA")
    else
        if Req.available(v.keeper, v.itemID) < v.qty then return "short" end
        if not room(m, "KD", key) then return "records" end
        m.KD[key] = { req = v.req, id = v.id, d = "a", t = math.max(now(), v.created), reason = "" }
        publish("KD")
        resentAt[v.keeper] = ns.now() -- GF-031-B: it just went out from me
    end
    changed()
    return "approved"
end

function Req.reject(key, reason)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    if not v then return "not-found" end
    if v.state ~= "pending" then return "state" end
    if v.req == me() or not Req.canDecide(v) then return "no-right" end
    local m = Req.mine()
    if not m then return "no-guild" end
    if not room(m, "KD", key) then return "records" end
    m.KD[key] = { req = v.req, id = v.id, d = "r", t = math.max(now(), v.created), reason = Req.clean(reason) }
    publish("KD")
    changed()
    return "rejected"
end

-- GF-012-E 退回 (撤回核准): whoever may decide, while 已核准 (never after
-- 已交付 unless the requester said 沒收到). My W replaces my own 核准 of it;
-- the custodian also writes KA s marked at once (on another's computer the
-- custodian's settle does it). The reservation goes at once.
function Req.withdraw(key, reason)
    if ns.inCombat() then return "combat" end
    local v = Req.get(key)
    if not v then return "not-found" end
    if v.state ~= "approved" then return "state" end
    if v.req == me() or not Req.canDecide(v) then return "no-right" end
    local m = Req.mine()
    if not m then return "no-guild" end
    local t = math.max(now(), v.created)
    if v.notReceived and v.e.st then t = math.max(t, v.e.st) end
    if not room(m, "KD", key) then return "records" end
    local keeper = v.keeper == me()
    if keeper and not room(m, "KA", key) then return "records" end
    m.KD[key] = { req = v.req, id = v.id, d = "r", w = true, t = t, reason = Req.clean(reason) }
    publish("KD")
    if keeper then
        local A = liveKA(m, v)
        m.KA[key] = { req = v.req, id = v.id, state = "s", itemID = v.itemID, qty = v.qty, t = t,
            rt = math.max(v.created, math.min(A and A.rt or t, t)), by = me(), snapT = t }
        stats.withdrawn = stats.withdrawn + 1
        publish("KA")
    end
    changed()
    return "withdrawn"
end

-- 已交付 (the custodian, after trading or mailing it): my stock is read
-- again first, so snapT is the snapshot that no longer has it.
function Req.deliver(key)
    if ns.inCombat() then return "combat" end
    local a = me()
    local v = Req.get(key)
    if not v then return "not-found" end
    if v.keeper ~= a or not (B().isCustodian(a)) then return "no-right" end
    if v.state ~= "approved" then return "state" end
    local m = Req.mine()
    if not m then return "no-guild" end
    if not liveKA(m, v) then
        Req.settle()
        v = Req.get(key)
        if not v then return "state" end
        local A = liveKA(m, v)
        if v.state ~= "approved" or not A or A.state ~= "r" then return "state" end
    end
    if K().myState() == "on" then K().scan("bags") end
    local A = m.KA[key]
    -- (after 沒收到: not older than the requester's st, so a new delivery)
    A.state, A.t = "d", math.max(now(), A.rt, v.e.st or 0)
    A.snapT = math.max(0, math.floor(Req.snapOf(holderOf(a))))
    publish("KA")
    changed()
    return "delivered"
end

---------------------------------------------------------------------------
-- Clean-up of my own entries (at login and when the page opens): closed for
-- Req.KEEP. A decision whose request the custodian took over (an allocation
-- exists) has done its work: the allocation names who approved it.
---------------------------------------------------------------------------

function Req.prune()
    local m = Req.mine(true)
    if not m then return 0 end
    local t = now()
    local a = me()
    local n = 0
    local dirty = {}
    for id, e in pairs(m.KR) do
        local v = Req.get(keyOf(a, id))
        if v and v.closedAt and t - v.closedAt >= Req.KEEP then m.KR[id] = nil; dirty.KR = true; n = n + 1 end
        if not v and t - (e.st or 0) >= Req.KEEP then m.KR[id] = nil; dirty.KR = true; n = n + 1 end
    end
    for key, e in pairs(m.KD) do
        local v = Req.get(key)
        if (v and v.alloc and e.d == "a") or (v and v.closedAt and t - v.closedAt >= Req.KEEP)
            or (not v and t - e.t >= Req.KEEP + Req.EXPIRE) then
            m.KD[key] = nil; dirty.KD = true; n = n + 1
        end
    end
    for key, e in pairs(m.KA) do
        local v = Req.get(key)
        if (v and v.closedAt and t - v.closedAt >= Req.KEEP) or (not v and t - e.t >= Req.KEEP + Req.EXPIRE) then
            m.KA[key] = nil; dirty.KA = true; n = n + 1
        end
    end
    -- GF-030-C (R13-2): a group already past its limit (saved by 0.16.50 or
    -- older, refused by everyone) is brought back within it.
    for _, g in ipairs(Req.GROUPS) do
        local c = 0
        for _ in pairs(m[g]) do c = c + 1 end
        if c > Req.MAX_ENTRIES[g] and fit(m, g, DROP[g], 0) then dirty[g] = true; n = n + 1 end
    end
    for g in pairs(dirty) do publish(g) end
    if n > 0 then stats.pruned = stats.pruned + n; changed() end
    return n
end

-- GF-030-C (R13-3): a record of mine newer than my saved one (another
-- computer, a crash before saving) becomes my original: entry by entry the
-- later one (KR by its state time, KD / KA by their time); an entry only on
-- this computer stays when it is newer than that record. My numbers go on
-- after every one in it. When the result differs, it goes out (later t).
local function entryT(g, e) if g == "KR" then return e.st or 0 end return e.t or 0 end
local function fromWire(g, e)
    if g == "KR" then
        return e.id, { keeper = e.keeper, itemID = e.itemID, qty = e.qty, purpose = e.purpose, created = e.created,
            state = e.state, st = e.st, note = e.note, nr = e.nr }
    elseif g == "KD" then
        return e.key, { req = e.req, id = e.id, d = e.d, t = e.t, reason = e.reason, w = e.w }
    end
    return e.key, { req = e.req, id = e.id, state = e.state, itemID = e.itemID, qty = e.qty, t = e.t, rt = e.rt,
        by = e.by, snapT = e.snapT }
end
local function adopt(m, g, rec)
    local a = me()
    local net = {}
    for _, e in ipairs(S().decoded(a, g) or {}) do
        local k, x = fromWire(g, e)
        net[k] = x
    end
    local out = {}
    for k, x in pairs(net) do
        local l = m[g][k]
        out[k] = (l and entryT(g, l) > entryT(g, x)) and l or x
    end
    for k, l in pairs(m[g]) do
        if net[k] == nil and entryT(g, l) > rec.t then out[k] = l end
    end
    m[g] = out
    if g == "KR" then for id in pairs(out) do if id > m.seq then m.seq = id end end end
    m.pubT[g] = rec.t
    stats.adopted = stats.adopted + 1
    Req.version = Req.version + 1
    fit(m, g, DROP[g], 0)
    local mine = Req.ownValue(g)
    if mine and S().hash(mine) ~= rec.h then publish(g) end
end
Req.adopt = adopt

-- Somebody sent a record under my name that is not my original: mine again.
-- GF-030-C (R13-3): during the login window a record of mine newer than the
-- last one this computer sent, written before this session began
-- (Bank.mayAdopt), is taken instead; so is one when this computer holds
-- nothing of that group.
function Req.heal()
    local a = me()
    if not a then return false end
    local done = false
    for _, g in ipairs(Req.GROUPS) do
        local rec = S().get(a, g)
        local m = Req.mine(true)
        local mine = Req.ownValue(g)
        if rec and (not mine or rec.h ~= S().hash(mine)) then
            local empty = not m or (not next(m[g]) and not (m.pubT and m.pubT[g]))
            if (B().mayAdopt(rec.t) and rec.t > ((m and m.pubT and m.pubT[g]) or 0)) or empty then
                local mm = Req.mine()
                if mm and S().decoded(a, g) then adopt(mm, g, rec); done = true; changed() end
            elseif mine then
                publish(g); stats.healed = stats.healed + 1; done = true
            end
        elseif rec and m and mine then
            m.pubT[g] = math.max(m.pubT[g] or 0, rec.t)
        end
    end
    return done
end

---------------------------------------------------------------------------
-- 業務通知 bank_request (one switch): a new request for me to decide, one
-- for me to hand over, my request approved / rejected / 數量不足 / 已交付.
-- Each once per character (Notify.once), only for events after this module
-- first watched (Notify.fresh). In combat: after combat.
---------------------------------------------------------------------------

Req.NOTIFY = "bank_request"
Req.NOTIFY_TEXT = { new = "有新的臨時黑箱申領等你核准：%s（%s）", give = "有臨時黑箱申領等你交付：%s 給 %s", mine = "你的臨時黑箱申領%s：%s",
    back = "%s 說沒收到臨時黑箱申領的 %s，請再交付或退回" }
ns.Themes.register(Req.NOTIFY_TEXT) -- GF-026-A3: the theme's 黑箱 name
Req.NOTIFY_SAID = { approved = "已核准", rejected = "被拒絕", short = "數量不足，請重新申領", delivered = "保管人已交付，收到後請按已收到",
    withdrawn = "被退回" }
local notifyPending = false

local function itemText(v)
    local name = ns.Supply and ns.Supply.itemName and ns.Supply.itemName(v.itemID) or nil
    return (name or ("物品 " .. v.itemID)) .. " " .. v.qty .. " 個"
end
local function nameOf(a)
    local m = S().memberFor(a)
    return m and ns.shortName(m.name) or "已不在公會"
end
Req.nameOf = nameOf
Req.itemText = itemText

function Req.notifyScan()
    local N = ns.Notify
    if not N then return 0 end
    if ns.inCombat() then notifyPending = true; return 0 end
    notifyPending = false
    local a = me()
    if not a or B().current().state ~= "ok" then return 0 end
    local n = 0
    local function push(key, at, text)
        if not N.once(Req.NOTIFY, key, at) then return end
        if not N.fresh(Req.NOTIFY, at) then return end
        local r = N.push({ module = Req.NOTIFY, key = key, text = text, target = { page = "bank", tab = "requests", id = key },
            overflow = true })
        if r == "stored" or r == "merged" or r == "quiet" then n = n + 1; stats.pushed = stats.pushed + 1 end
    end
    for _, v in ipairs(Req.view().list) do
        if waitsForMe(v, a) then
            if v.state == "pending" then
                push("new|" .. v.key, v.created, string.format(Req.NOTIFY_TEXT.new, itemText(v), nameOf(v.req)))
            elseif v.state == "approved" then
                push("give|" .. v.key, v.at or v.created, string.format(Req.NOTIFY_TEXT.give, itemText(v), nameOf(v.req)))
                -- GF-012-E: each 沒收到 once (its own time).
                if v.notReceived then
                    push("back|" .. v.key .. "|" .. b36(v.e.st), v.e.st, string.format(Req.NOTIFY_TEXT.back, nameOf(v.req), itemText(v)))
                end
            end
        end
    end
    local said = Req.NOTIFY_SAID
    for _, v in ipairs(Req.minelist()) do
        local s = said[v.state]
        if s then
            local k = "mine|" .. v.key .. "|" .. v.state
            -- GF-012-E: a delivery again after 沒收到 is a new one (its time).
            if v.state == "delivered" and v.e.nr and v.alloc then k = k .. "|" .. b36(v.alloc.t) end
            local text = string.format(Req.NOTIFY_TEXT.mine, s, itemText(v))
            if v.state == "withdrawn" and v.withdraw and v.withdraw.reason ~= "" then text = text .. "（" .. v.withdraw.reason .. "）" end
            push(k, v.at or v.created, text)
        end
    end
    return n
end

---------------------------------------------------------------------------
-- Changes: someone's KR / KD / KA changed → work it out again (next frame,
-- merged), settle (custodian), notices, the page.
---------------------------------------------------------------------------

-- GF-031-B (R13-11): my approvals the custodian has not reserved yet go to
-- the custodian again (straight from me) while the custodian is online:
-- by whisper when we can, else on GUILD; each custodian at most once every
-- RESEND_GAP. Looked at again a while later while any is left.
Req.RESEND_GAP, Req.RESEND_CHECK = 300, 120
local resendTimer = false
function Req.resendMine()
    local a = me()
    if not a then return 0 end
    local keepers, left = {}, false
    for _, v in ipairs(Req.view().list) do
        if v.provisional and v.decision and v.decision.a == a and v.keeper ~= a and not v.alloc then
            keepers[v.keeper] = true
            left = true
        end
    end
    local n, t = 0, ns.now()
    for k in pairs(keepers) do
        local m = S().memberFor(k)
        if m and m.online and t - (resentAt[k] or -math.huge) >= Req.RESEND_GAP then
            if S().sendRecord(a, Req.DEC_GROUP, true, S().targetFor(k)) then
                resentAt[k] = t
                n = n + 1; stats.resent = stats.resent + 1
            end
        end
    end
    if left and not resendTimer then
        resendTimer = true
        ns.after(Req.RESEND_CHECK, function() resendTimer = false; Req.resendMine() end)
    end
    return n
end

function Req.run()
    Req.settle()
    Req.resendMine()
    Req.notifyScan()
    if Req.onChanged then Req.onChanged() end
end
function Req.soon() ns.coalesce("bank-requests", 0, Req.run) end

local sig = {}
ns.Share.onUpdate(function(a)
    if a == nil then Req.version = Req.version + 1; Req.soon(); return end
    local parts = {}
    for _, g in ipairs(Req.GROUPS) do
        local rec = S().get(a, g)
        -- GF-031-B (R13-11): also whether it came straight from its author.
        if rec then parts[#parts + 1] = g .. ":" .. tostring(rec.h) .. (rec.fromAuthor and "!" or "") end
    end
    local s = table.concat(parts, "|")
    if (sig[a] or "") == s then return end
    sig[a] = s
    Req.version = Req.version + 1
    if a == me() then Req.heal() end
    Req.soon()
end)

-- The stock changed (a snapshot came after 已交付, a custodian shares more).
local oldStockChanged = K().onChanged
K().onChanged = function()
    if oldStockChanged then oldStockChanged() end
    Req.soon()
end

-- At login (Supply's start, no event of its own) and after combat.
ns.Supply.watch(function(kind)
    if kind == "start" then Req.prune(); Req.soon()
    elseif kind == "combat" and (pendingSettle or notifyPending) then Req.run() end
end)
if ns.Notify and ns.Notify.onAfterCombat then
    ns.Notify.onAfterCombat(function() if pendingSettle or notifyPending then Req.run() end end)
end

ns.Share.registerGroup({
    name = "CUSTODY_REQUEST",
    quick = true, -- GF-001-D25: changed by hand; goes out within about a second
    ["local"] = true,
    match = function(g) return g == "KR" or g == "KD" or g == "KA" end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = Req.decode,
    ownGroups = Req.GROUPS,
    -- GF-030-C (R13-3): not stamped again during the login window.
    own = function(g) if B().adopting() then return nil end return Req.ownValue(g) end,
})

---------------------------------------------------------------------------
-- Diagnostics
---------------------------------------------------------------------------

function Req.diagText()
    local v = Req.view()
    local open, mine, back, nr = 0, 0, 0, 0
    for _, x in ipairs(v.list) do
        if Req.OPEN[x.state] then open = open + 1 end
        if x.req == me() then mine = mine + 1 end
        if x.state == "withdrawn" then back = back + 1 end
        if x.notReceived then nr = nr + 1 end
    end
    -- GF-030-C: my records taken from the guild, refused for room, not sent.
    local extra = ""
    if stats.adopted > 0 then extra = extra .. string.format("、採用網路上較新的自己紀錄 %d", stats.adopted) end
    if stats.full > 0 then extra = extra .. string.format("、紀錄已滿 %d", stats.full) end
    if stats.relayed > 0 then extra = extra .. string.format("、等核准者直接送來 %d", stats.relayed) end -- GF-031-B
    if stats.resent > 0 then extra = extra .. string.format("、核准重送給保管人 %d", stats.resent) end
    if stats.failed > 0 then extra = extra .. string.format("、送不出去 %d（%s）", stats.failed, tostring(Req.lastFailed)) end
    return string.format("申領：%d 筆（進行中 %d、我的 %d、要我處理 %d、已退回 %d、沒收到 %d）｜這次登入：預留 %d、數量不足 %d、退回 %d、重開 %d、不採用的決定 %d、拒收 %d、清除 %d、通知 %d%s",
        #v.list, open, mine, Req.todoCount(), back, nr, stats.reserved, stats.short, stats.withdrawn, stats.reverted,
        stats.ignored, stats.rejected, stats.pruned, stats.pushed, extra)
end

function Req.resetSession()
    for k, x in pairs(stats) do if type(x) == "number" then stats[k] = 0 end end
    Req.lastFailed = nil
    view, sig = {}, {}
    pendingSettle, notifyPending = false, false
    resentAt = {} -- GF-031-B
end

-- The page and 調貨看板 (可申領) are drawn again after a change.
Req.onChanged = function()
    if ns.BankUI and ns.BankUI.requestsChanged then ns.BankUI.requestsChanged() end
    if ns.SupplyUI and ns.SupplyUI.refreshSoon then ns.SupplyUI.refreshSoon() end
end
