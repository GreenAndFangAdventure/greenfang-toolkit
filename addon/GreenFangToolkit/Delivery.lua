-- Delivery (GF-006-B, spec §7): did the crafter really hand over the goods?
--
-- R-7.1: only with TWO pieces of evidence does an order close by itself —
-- the game says the trade completed (or the mail item was taken), AND the
-- bags really changed by that amount. One piece only: back to 待驗收 with a
-- reminder for the customer. No evidence: nothing happens. Better one more
-- click by the customer than a wrong 成交.
--
-- Every judgement is logged (last 20, R-7.6) with a reason code, shown only
-- in 同步與診斷. Functions not verified on 16001 have a fallback (R-7.5): the
-- part that cannot work turns manual, the rest keeps working.

local _, ns = ...
local str = ns.str

local Delivery = {}
ns.Delivery = Delivery

Delivery.TRADE_SLOTS = 6          -- slot 7 ("will not be traded", enchanting) never counts (R-7.2)
Delivery.SEND_SLOTS = 12
Delivery.RECEIVE_SLOTS = 16
Delivery.SNAPSHOT_KEEP = 600      -- R-7.2: a snapshot after both accepted, kept 10 minutes
Delivery.CLOSE_WAIT = 2           -- seconds to wait for "trade complete" after TRADE_CLOSED
Delivery.BAG_WAIT = 3             -- seconds to wait for the bags after "complete"
Delivery.LOG_MAX = 20
Delivery.MONEY_WAIT = 3           -- GF-006-I: seconds to wait for the money after taking it from a mail
Delivery.COMBAT_RETRY = 5         -- GF-006-I: in combat, look again this many seconds later
Delivery.SENT_KEEP = 30 * 86400   -- GF-019-C: 已寄款 lasts as long as a mail (30 days), then 未付款 again

local function O() return ns.Orders end
local function S() return ns.Share end

---------------------------------------------------------------------------
-- Pure core (offline tests)
---------------------------------------------------------------------------

function Delivery.itemIDOf(link)
    if type(link) == "number" then return link end
    local id = str(link):match("item:(%d+)")
    return id and tonumber(id) or nil
end

-- Sum of item counts in a slot list { { id, n } } -> { [id] = n }.
function Delivery.sum(slots)
    local out = {}
    for _, s in ipairs(slots or {}) do
        if s.id and (s.n or 0) > 0 then out[s.id] = (out[s.id] or 0) + s.n end
    end
    return out
end

-- Give `count` of one item to the open orders for it (oldest first, R-7.2):
-- fill one before the next. orders = views (oldest first), done(v) = how
-- many already arrived. Returns { { view, n } }, leftover.
function Delivery.allocate(orders, itemID, count, done)
    local out = {}
    for _, v in ipairs(orders) do
        if count <= 0 then break end
        if v.item == itemID and v.skill ~= O().ENCHANTING then
            local room = v.qty - (done(v) or 0)
            if room > 0 then
                local n = math.min(room, count)
                out[#out + 1] = { view = v, n = n }
                count = count - n
            end
        end
    end
    return out, count
end

-- Judge one finished trade. t = { complete = bool, given = { [id] = n } (my
-- side), received = { [id] = n } (their side), before = { [id] = count },
-- after = { [id] = count } }. Returns a code:
--   "cancelled"  no "trade complete" (cancelled, too far, combat, ...)
--   "ok"         complete and every involved bag count changed by exactly that much
--   "bag-delta"  complete, but some count does not match (bags full, loot, mail at the same time)
--   "no-bags"    complete, but the bag counts could not be read
function Delivery.judgeTrade(t)
    if not t.complete then return "cancelled" end
    if not (t.before and t.after) then return "no-bags" end
    for id, n in pairs(t.received or {}) do
        if t.before[id] == nil or t.after[id] == nil then return "no-bags" end
        if t.after[id] - t.before[id] ~= n then return "bag-delta" end
    end
    for id, n in pairs(t.given or {}) do
        if t.before[id] == nil or t.after[id] == nil then return "no-bags" end
        if t.before[id] - t.after[id] ~= n then return "bag-delta" end
    end
    return "ok"
end

-- Judge taking a mail attachment. m = { sender (author or nil), returned,
-- id, n (count in the attachment), before, after }. "ok", "bag-delta",
-- "not-loaded" (sender or item unknown yet: wait, never guess), "returned".
function Delivery.judgeMail(m)
    if not m.sender or not m.id or not m.n then return "not-loaded" end
    if m.returned then return "returned" end
    if m.before == nil or m.after == nil then return "no-bags" end
    if m.after - m.before ~= m.n then return "bag-delta" end
    return "ok"
end

---------------------------------------------------------------------------
-- Log
---------------------------------------------------------------------------

function Delivery.log(kind, code, detail)
    local o = O().local_()
    table.insert(o.trades, 1, { at = ns.now(), kind = kind, code = code, detail = detail })
    while #o.trades > Delivery.LOG_MAX do table.remove(o.trades) end
end

---------------------------------------------------------------------------
-- Features (R-7.5): what works on this client
---------------------------------------------------------------------------

local function fn(x) return type(x) == "function" end
local function countOf(id)
    local C = C_Item
    if C and fn(C.GetItemCount) then return ns.num((ns.call(C.GetItemCount, id))) end
    if fn(GetItemCount) then return ns.num((ns.call(GetItemCount, id))) end
    return nil
end
Delivery.countOf = countOf

-- Review 2-2 / R-7.5: "可用" only after this client really produced the
-- evidence once (a trade-complete message matched, a mail sent with items, a
-- take judged by the bags). Until then: "未確認"; missing functions: "改成手動".
function Delivery.verified() local o = O().local_(); if type(o.verified) ~= "table" then o.verified = {} end; return o.verified end
function Delivery.markVerified(kind) Delivery.verified()[kind] = ns.now() end
function Delivery.status(kind)
    if not Delivery.features()[kind] then return "manual" end
    return Delivery.verified()[kind] and "ok" or "unconfirmed"
end

function Delivery.features()
    local f = {}
    f.trade = fn(GetTradePlayerItemLink) and fn(GetTradeTargetItemLink) and fn(GetTradePlayerItemInfo)
        and fn(GetTradeTargetItemInfo) and type(ERR_TRADE_COMPLETE) == "string"
        and (fn(UnitName)) and countOf(0) ~= nil
    f.mailSend = fn(hooksecurefunc) and fn(SendMail) and fn(GetSendMailItem)
    f.mailTake = fn(hooksecurefunc) and fn(GetInboxHeaderInfo) and fn(GetInboxItem)
        and (fn(TakeInboxItem) or fn(AutoLootMailItem)) and countOf(0) ~= nil
    return f
end

---------------------------------------------------------------------------
-- Applying a result to my half
---------------------------------------------------------------------------

local function me() return S().selfAuthor() end

-- Items moved between me and author other: received from them, given to them.
-- how = "trade" or "mail". sure = both pieces of evidence (R-7.1).
function Delivery.apply(other, received, given, how, sure)
    local my = me()
    local orders = O().between(my, other)
    if #orders == 0 then return 0 end
    local touched = 0
    -- I am the customer: what I received.
    local mine = {}
    for _, v in ipairs(orders) do if v.customer == my then mine[#mine + 1] = v end end
    for id, n in pairs(received or {}) do
        local allocs = Delivery.allocate(mine, id, n, function(v) return v.got end)
        for _, a in ipairs(allocs) do
            touched = touched + 1
            if sure then
                O().customer(a.view.id, "got", a.n)
                if a.view.got + a.n >= a.view.qty then O().customer(a.view.id, "deal", how) end
            else
                O().customer(a.view.id, "unsure")
            end
        end
    end
    -- I am the crafter: what I gave. GF-030-B: which orders (R13-15, R13-16).
    local gaveTo = {}
    local jobs = {}
    for _, v in ipairs(orders) do if v.crafter == my then jobs[#jobs + 1] = v end end
    for id, n in pairs(given or {}) do
        local allocs = Delivery.allocate(jobs, id, n, function(v) return v.gave end)
        for _, a in ipairs(allocs) do
            touched = touched + 1
            gaveTo[#gaveTo + 1] = a.view
            if sure then
                O().crafter(a.view, "gave", a.n)
                if a.view.gave + a.n >= a.view.qty then
                    O().crafter(a.view, how == "mail" and "mailed" or "delivered", how)
                end
            else
                O().part().unsure[a.view.id] = ns.now()
            end
        end
    end
    -- Materials from the customer, money (display only).
    return touched, gaveTo
end

---------------------------------------------------------------------------
-- GF-006-I: money from the customer (a trade, or gold taken from a mail).
---------------------------------------------------------------------------

-- Orders customer `who` owes me (I am the crafter): taken (製作中), handed
-- over (待交付) or 成交 (待付款), a price > 0, not paid; oldest first.
function Delivery.owedBy(who)
    local my, out = me(), {}
    if not (my and who) then return out end
    for _, v in pairs(O().all()) do
        if v.customer == who and v.crafter == my and not v.test and O().payState(v) == "unpaid"
            and (v.state == "making" or v.state == "checking" or v.state == "deal") then
            out[#out + 1] = v
        end
    end
    table.sort(out, function(x, y)
        if x.created ~= y.created then return x.created < y.created end
        return x.id < y.id
    end)
    return out
end

-- GF-030-B (R13-15): which of the owed orders `money` pays (pure). One
-- order: when the money covers its price. Several: all of them when the money
-- covers their sum; else the only one of exactly that price. Nothing else is
-- a guess. prefer = orders this payment came with (the trade's items): tried
-- first, and money left over then goes to the rest by the same rule.
local function pickFrom(list, money)
    if #list == 0 or money <= 0 then return {} end
    local sum = 0
    for _, v in ipairs(list) do sum = sum + O().priceOf(v) end
    if money >= sum then return list end
    if #list == 1 then return {} end
    local exact = {}
    for _, v in ipairs(list) do if O().priceOf(v) == money then exact[#exact + 1] = v end end
    if #exact == 1 then return exact end
    return {}
end
function Delivery.pickPay(owed, money, prefer)
    money = ns.num(money) or 0
    local want = {}
    for _, v in ipairs(prefer or {}) do want[v.id] = true end
    local first, rest = {}, {}
    for _, v in ipairs(owed or {}) do
        if want[v.id] then first[#first + 1] = v else rest[#rest + 1] = v end
    end
    if #first > 0 then
        local pick = pickFrom(first, money)
        if #pick > 0 then
            local left = money
            for _, v in ipairs(pick) do left = left - O().priceOf(v) end
            if left > 0 and #pick == #first then
                for _, v in ipairs(pickFrom(rest, left)) do pick[#pick + 1] = v end
            end
            return pick
        end
    end
    return pickFrom(owed or {}, money)
end

-- GF-030-B (R13-16, 未實機驗證): COD mails I sent. Each order of the mail
-- keeps { at, money (the mail's COD), to, key } in its local pay record
-- (never on the wire). Gold from `who` of exactly a COD's amount is that COD
-- coming in: its orders still owed are marked paid, and no other order is.
Delivery.COD_KEEP = 35 * 86400 -- a mail lasts 30 days, then a few days for the money mail
function Delivery.markCod(to, money, views)
    money = math.floor(ns.num(money) or 0)
    if not to or money <= 0 or #(views or {}) == 0 then return 0 end
    local t = O().now()
    local key = tostring(t) .. ":" .. tostring(to)
    for _, v in ipairs(views) do
        local p = O().part().pay[v.id]
        if type(p) ~= "table" then p = { wait = true }; O().part().pay[v.id] = p end
        p.cod = { at = t, money = money, to = to, key = key }
    end
    return #views
end
function Delivery.codFrom(who, money)
    local t = O().now()
    local best
    for id, p in pairs(O().part().pay) do
        local c = type(p) == "table" and type(p.cod) == "table" and p.cod or nil
        if c and c.to == who and ns.num(c.money) == money and t - (ns.num(c.at) or 0) <= Delivery.COD_KEEP then
            if not best or (ns.num(c.at) or 0) < best.at or ((ns.num(c.at) or 0) == best.at and str(c.key) < best.key) then
                best = { at = ns.num(c.at) or 0, key = str(c.key) }
            end
        end
    end
    if not best then return nil end
    local ids = {}
    for id, p in pairs(O().part().pay) do
        local c = type(p) == "table" and type(p.cod) == "table" and p.cod or nil
        if c and str(c.key) == best.key then ids[#ids + 1] = id; p.cod = nil end
    end
    return ids
end

-- Gold from a mail of `who` (GF-006-I): one owed order and the money covers
-- its price: that one; several: all when it covers their sum, else the one
-- whose price is exactly the money (only one such); else nothing is marked
-- and the crafter is told to press 已收款 himself. GF-030-B: gold of exactly
-- one of my COD mails to him is that COD ("cod"). Returns "paid", "cod",
-- "short", "ambiguous" or "no-order".
function Delivery.payFromMail(who, money)
    money = ns.num(money) or 0
    local codIds = money > 0 and Delivery.codFrom(who, money)
    if codIds then
        for _, id in ipairs(codIds) do
            local v = O().get(id)
            if v and v.crafter == me() and O().payState(v) == "unpaid" then O().crafter(v, "paid") end
        end
        return "cod", codIds
    end
    local owed = Delivery.owedBy(who)
    if #owed == 0 or money <= 0 then return "no-order" end
    if #owed == 1 and money < O().priceOf(owed[1]) then return "short" end
    local pick = Delivery.pickPay(owed, money)
    if #pick > 0 then
        for _, v in ipairs(pick) do O().crafter(v, "paid") end
        return "paid", pick[1]
    end
    local N = ns.Notify
    if N and N.push then
        N.push({ module = "order_status", key = "mailpay|" .. tostring(who) .. "|" .. tostring(ns.now()),
            text = O().notifyText(owed[1], { code = "mail-pay", who = who }), target = { page = "orders", id = owed[1].id },
            overflow = true })
    end
    return "ambiguous", owed
end

---------------------------------------------------------------------------
-- GF-019-C (owner 2026-12-05): gold I (the customer) mailed to the crafter of
-- my unpaid orders. Only the crafter's side records 已付款 (his J, as above);
-- until his record comes back this client shows 已寄款 on mine. Kept only
-- here, in the order's local pay record (Orders.part().pay[id].sent =
-- { at, money }), never on the wire. Gone when the order is paid (or
-- cancelled, or free), after SENT_KEEP, when the money comes back (a returned
-- mail), or when I clear it myself (the words, after asking).
---------------------------------------------------------------------------

-- Orders I owe `crafter`: mine, a price > 0, not paid, taken (製作中, 待交付,
-- 待付款); oldest first. The mirror of owedBy (what his client can mark paid).
function Delivery.owedTo(crafter)
    local my, out = me(), {}
    if not (my and crafter) or crafter == my then return out end
    for _, v in pairs(O().all()) do
        if v.customer == my and v.crafter == crafter and not v.test and O().payState(v) == "unpaid"
            and (v.state == "making" or v.state == "checking" or v.state == "deal") then
            out[#out + 1] = v
        end
    end
    table.sort(out, function(x, y)
        if x.created ~= y.created then return x.created < y.created end
        return x.id < y.id
    end)
    return out
end

local function payRecord(v, make)
    local pay = O().part().pay -- GF-026-A: the pay records of the guild the character is in
    local p = pay[v.id]
    if type(p) ~= "table" then
        if not make then return nil end
        p = { wait = true } -- as Orders.trackPay would write it (seen unpaid)
        pay[v.id] = p
    end
    return p
end

-- { at, money } when I mailed gold for this order and it is not paid yet.
function Delivery.sentFor(v)
    if not (v and v.id) or v.test then return nil end
    local p = payRecord(v)
    local s = p and p.sent
    if s == nil then return nil end
    local at, money = type(s) == "table" and ns.num(s.at), type(s) == "table" and ns.num(s.money)
    if not (at and money and money > 0) or O().payState(v) ~= "unpaid"
        or O().now() - at > Delivery.SENT_KEEP then
        p.sent = nil
        return nil
    end
    return s
end

-- Still to send for this order (its price less what I already mailed).
function Delivery.sentNeed(v)
    local s = Delivery.sentFor(v)
    return math.max(0, O().priceOf(v) - (s and s.money or 0))
end

-- I mailed `money` copper to `crafter`. Which order: the one still needing
-- exactly that much when only one does (his client's rule too); else
-- oldest first, each up to what it still needs, so the money is counted
-- once; anything over goes on the last one (the tooltip says how much).
-- Returns the orders marked.
function Delivery.markSent(crafter, money)
    money = math.floor(ns.num(money) or 0)
    local owed = money > 0 and Delivery.owedTo(crafter) or {}
    if #owed == 0 then return {} end
    local t = O().now()
    local function add(v, n)
        local s = Delivery.sentFor(v)
        if s then s.money, s.at = s.money + n, t
        else payRecord(v, true).sent = { at = t, money = n } end
    end
    local exact = {}
    for _, v in ipairs(owed) do if Delivery.sentNeed(v) == money then exact[#exact + 1] = v end end
    if #exact == 1 then add(exact[1], money); return exact end
    local out, left = {}, money
    for _, v in ipairs(owed) do
        if left <= 0 then break end
        local n = Delivery.sentNeed(v)
        if n > 0 then
            local give = math.min(left, n)
            add(v, give)
            left = left - give
            out[#out + 1] = v
        end
    end
    if left > 0 then
        local v = out[#out] or owed[1] -- every order already covered: on the oldest
        add(v, left)
        if #out == 0 then out[1] = v end
    end
    return out
end

-- I clear the mark myself (sent to the wrong person, the money came back).
function Delivery.clearSent(v)
    local p = v and payRecord(v)
    if not (p and p.sent) then return false end
    p.sent = nil
    return true
end

-- A mail of mine with `money` came back from `crafter` (returned, or it
-- expired): take that much off the marks to him, newest order first.
function Delivery.sentBack(crafter, money)
    money = ns.num(money) or 0
    if not crafter or money <= 0 then return 0 end
    local owed, n = Delivery.owedTo(crafter), 0
    for i = #owed, 1, -1 do
        if money <= 0 then break end
        local s = Delivery.sentFor(owed[i])
        if s then
            local take = math.min(money, s.money)
            s.money, money, n = s.money - take, money - take, n + 1
            if s.money <= 0 then Delivery.clearSent(owed[i]) end
        end
    end
    return n
end

---------------------------------------------------------------------------
-- Trade (R-7.2)
---------------------------------------------------------------------------

-- current trade: { other, member, snap = { mine, theirs, money } (the window now),
-- final (its items, nil when none), agreed = { snap, final, accepted } (GF-046-A: as last
-- accepted), complete, closed }
local trade

-- GF-046-A: the only member whose first name is `name` (no space in it), else nil.
local function memberByFirstName(name)
    local snap = ns.Roster.current()
    if not snap or name:find(" ", 1, true) then return nil end
    local want, found = ns.keyName(name), nil
    for _, m in ipairs(snap.members) do
        local bare = str(m.name):match("^([^-]+)") or ""
        local first = bare:match("^([^ ]+) ")
        if first and ns.keyName(first) == want then
            if found then return nil end
            found = m
        end
    end
    return found
end

-- Who I trade with: author, member; nil when not a member of my guild.
-- GF-046-A (owner 0.16.61: 2 silver traded, still 未付款): on Forever names are
-- 「名字 姓氏」 and UnitName gives only 「名字」 (GF-001-D16), which no roster
-- name equals, so no trade was followed. The GUID decides; a client that does
-- not give it: the full name, then 「名字」 alone when only one member has it.
local function partner()
    local guid = str((ns.call(UnitGUID, "NPC")))
    if guid:find("^Player%-") and guid ~= ns.selfGUID() then
        local a = S().authorOf(guid)
        local m = a and S().memberFor(a)
        return m and a or nil, m
    end
    local name, realm = ns.call(UnitName, "NPC")
    name = str(name)
    if name == "" then return nil end
    local full = (str(realm) ~= "" and (name .. "-" .. realm)) or name
    local m = ns.Comm.memberFor(full) or ns.Comm.memberFor(name)
    if not m and fn(GetUnitName) then
        local long = str((ns.call(GetUnitName, "NPC", true)))
        if long ~= "" then m = ns.Comm.memberFor(long) end
    end
    if not m and str(realm) == "" then m = memberByFirstName(name) end
    if not m and Delivery.anyOpenOrder() then Delivery.log("trade", "no-partner") end -- for 同步與診斷
    local a = m and S().authorOf(m.guid)
    return a, m
end

local function readSlots(getLink, getInfo)
    local list = {}
    for i = 1, Delivery.TRADE_SLOTS do
        local link = ns.call(getLink, i)
        local id = Delivery.itemIDOf(link)
        if id then
            local _, _, n = ns.call(getInfo, i)
            list[#list + 1] = { id = id, n = ns.num(n) or 1 }
        end
    end
    return list
end

-- accepted (GF-046-A): someone has pressed 交易 on exactly this. What was
-- accepted last is what a completed trade moved: the client may empty the
-- window (money 0) before or after it says 「交易完成」.
function Delivery.snapshot(accepted)
    if not trade or trade.complete or trade.closed then return end
    trade.snap = {
        mine = readSlots(GetTradePlayerItemLink, GetTradePlayerItemInfo),
        theirs = readSlots(GetTradeTargetItemLink, GetTradeTargetItemInfo),
        money = fn(GetTargetTradeMoney) and ns.num((ns.call(GetTargetTradeMoney))) or 0,
    }
    -- Review 2-2: do not depend on TRADE_ACCEPT_UPDATE(1,1) arriving; the bags
    -- before the trade are read every time the contents change.
    local before = {}
    for _, s in ipairs(trade.snap.mine) do before[s.id] = countOf(s.id) end
    for _, s in ipairs(trade.snap.theirs) do before[s.id] = countOf(s.id) end
    if #trade.snap.mine + #trade.snap.theirs > 0 then
        trade.final = { mine = trade.snap.mine, theirs = trade.snap.theirs, before = before }
    else
        trade.final = nil
    end
    local old = trade.agreed
    if accepted == true or (trade.snap.money or 0) > 0 or trade.final or not (old and old.accepted) then
        trade.agreed = { snap = trade.snap, final = trade.final, accepted = accepted == true }
    end
    if ns.OrdersUI and ns.OrdersUI.tradeChanged then ns.OrdersUI.tradeChanged() end
end

function Delivery.current() return trade end

function Delivery.onTradeShow()
    trade = nil
    if not Delivery.features().trade then return end
    local a, m = partner()
    if not a then return end
    if #O().between(me(), a) == 0 and #Delivery.owedBy(a) == 0 then return end -- GF-006-I: 待付款 too
    trade = { other = a, member = m, snap = { mine = {}, theirs = {}, money = 0 } }
    Delivery.snapshot()
end

function Delivery.onAccept(playerAccepted, targetAccepted)
    if not trade or trade.complete or trade.closed then return end
    local accepted = ns.num(playerAccepted) == 1 or ns.num(targetAccepted) == 1
    Delivery.snapshot(accepted)
    if trade.final and accepted then
        -- Survives a disconnect or /reload (R-7.2): turned into reminders at login.
        O().local_().pendingTrade = { at = ns.now(), other = trade.other,
            mine = trade.snap.mine, theirs = trade.snap.theirs }
    end
end

-- The money the customer put in a completed trade (GF-006-I: also for a 成交
-- not paid yet, 待付款). GF-030-B (R13-15): the orders handed over in this
-- trade first, then Delivery.pickPay's rule; no fit: nothing marked, the
-- crafter is told to press 已收款 (was: the oldest order the money covered).
local function payByTrade(t, gaveTo)
    local money = t.snap.money or 0
    if money <= 0 then return false end
    local owed = Delivery.owedBy(t.other)
    if #owed == 0 then return false end
    local pick = Delivery.pickPay(owed, money, gaveTo)
    for _, v in ipairs(pick) do O().crafter(v, "paid") end
    if #pick > 0 then return true end
    local N = ns.Notify
    if N and N.push then
        N.push({ module = "order_status", key = "tradepay|" .. tostring(t.other) .. "|" .. tostring(ns.now()),
            text = O().notifyText(owed[1], { code = "trade-pay", who = t.other }), target = { page = "orders", id = owed[1].id },
            overflow = true })
    end
    Delivery.log("money", "ambiguous", t.other)
    return false
end

local function finish(complete)
    local t = trade
    trade = nil
    O().local_().pendingTrade = nil
    if t and t.agreed then t.snap, t.final = t.agreed.snap, t.agreed.final end -- GF-046-A
    if not (t and t.final) then
        -- GF-006-I: a trade with only money in it (paying after the hand-over)
        -- has no items to judge: complete = the money came.
        if t and complete and payByTrade(t) then
            Delivery.log("trade", "paid", t.other)
            return "paid"
        end
        if t then Delivery.log("trade", complete and "no-pay" or "cancelled") end
        return "cancelled"
    end
    local given, received = Delivery.sum(t.final.mine), Delivery.sum(t.final.theirs)
    local after = {}
    for id in pairs(t.final.before) do after[id] = countOf(id) end
    local code = Delivery.judgeTrade({ complete = complete, given = given, received = received,
        before = t.final.before, after = after })
    if code == "cancelled" then
        Delivery.log("trade", code)
        return code
    end
    local touched, gaveTo = Delivery.apply(t.other, received, given, "trade", code == "ok")
    if code == "ok" or code == "bag-delta" or code == "no-bags" then payByTrade(t, gaveTo) end
    Delivery.log("trade", touched > 0 and code or "no-order", t.other)
    return code
end
Delivery.finish = finish

local completeAt
function Delivery.onInfoMessage(a1, a2)
    if not trade then return end
    -- Review 2-2 B: newer clients pass (messageType, message), older ones just the message.
    local complete = type(ERR_TRADE_COMPLETE) == "string" and (a1 == ERR_TRADE_COMPLETE or a2 == ERR_TRADE_COMPLETE)
    local cancelled = type(ERR_TRADE_CANCELLED) == "string" and (a1 == ERR_TRADE_CANCELLED or a2 == ERR_TRADE_CANCELLED)
    if complete then
        Delivery.markVerified("trade")
        completeAt = ns.now()
        trade.complete = true
        -- GF-046-A: only money: no bags to wait for (and another trade opened
        -- within the wait would lose it).
        if not (trade.agreed or trade).final then finish(true); return end
        -- Wait for the bags (BAG_UPDATE_DELAYED or a few seconds).
        trade.bagTimer = true
        ns.after(Delivery.BAG_WAIT, function()
            if trade and trade.complete then finish(true) end
        end)
    elseif cancelled then
        finish(false)
    end
end

function Delivery.onBagsSettled()
    if trade and trade.complete then finish(true) end
end

function Delivery.onTradeClosed()
    if not trade then return end
    if trade.complete then return end -- the bag wait finishes it
    trade.closed = true -- GF-046-A: nothing read after this is the trade
    local t = trade
    ns.after(Delivery.CLOSE_WAIT, function()
        if trade == t and not t.complete then finish(false) end
    end)
end

-- Login: a trade both accepted but never finished (disconnect, /reload).
-- Never closed by itself; both sides get a reminder (R-7.2).
function Delivery.checkPending()
    local o = O().local_()
    local p = o.pendingTrade
    o.pendingTrade = nil
    if type(p) ~= "table" then return "none" end
    if ns.now() - (p.at or 0) > Delivery.SNAPSHOT_KEEP then
        Delivery.log("trade", "stale-snapshot")
        return "stale"
    end
    Delivery.apply(p.other, Delivery.sum(p.theirs), Delivery.sum(p.mine), "trade", false)
    Delivery.log("trade", "interrupted", p.other)
    return "reminded"
end

---------------------------------------------------------------------------
-- Mail (R-7.3)
---------------------------------------------------------------------------

local sending -- { to = author, items = { [id] = n } }

local function authorByName(name)
    name = str(name)
    if name == "" then return nil end
    local m = ns.Comm.memberFor(name)
    if not m and not name:find("-", 1, true) then m = ns.Comm.memberFor(name .. "-" .. ns.realm()) end
    return m and S().authorOf(m.guid) or nil
end
Delivery.authorByName = authorByName

function Delivery.onSendMail(recipient)
    sending = nil
    local to = authorByName(recipient)
    if not to then return end
    local slots = {}
    for i = 1, Delivery.SEND_SLOTS do
        local _, itemID, _, count = ns.call(GetSendMailItem, i)
        local id = ns.num(itemID)
        if not id and fn(GetSendMailItemLink) then id = Delivery.itemIDOf(ns.call(GetSendMailItemLink, i)) end
        if id then slots[#slots + 1] = { id = id, n = ns.num(count) or 1 } end
    end
    -- GF-019-C: the gold in the mail, read before it goes (COD is money asked
    -- of them, not sent: never counts).
    local money = fn(GetSendMailMoney) and ns.num((ns.call(GetSendMailMoney))) or 0
    local cod = fn(GetSendMailCOD) and ns.num((ns.call(GetSendMailCOD))) or 0
    if cod > 0 then money = 0 end
    if #slots == 0 and money <= 0 then return end
    sending = { to = to, items = Delivery.sum(slots), money = money, cod = cod }
end

function Delivery.onMailSent()
    local s = sending
    sending = nil
    if not s then return end
    -- GF-019-C: gold for the crafter of my unpaid orders: 已寄款 here.
    if (s.money or 0) > 0 then
        local marked = Delivery.markSent(s.to, s.money)
        if #marked > 0 then
            Delivery.log("money", "sent", s.to)
            if ns.OrdersUI and ns.OrdersUI.refresh then ns.OrdersUI.refresh() end
        end
    end
    if not next(s.items) then return end
    -- Only "sent" counts: the mail left (R-7.3). Not sure it arrives, so
    -- this is the crafter's half only; the customer's side checks on taking it.
    Delivery.markVerified("mailSend")
    local touched, gaveTo = Delivery.apply(s.to, nil, s.items, "mail", true)
    -- GF-030-B (R13-16): remember the COD of this mail on its orders.
    if (s.cod or 0) > 0 and Delivery.markCod(s.to, s.cod, gaveTo) > 0 then Delivery.log("money", "cod-sent", s.to) end
    Delivery.log("mail", touched > 0 and "sent" or "no-order", s.to)
end

function Delivery.onMailFailed()
    if sending then Delivery.log("mail", "failed", sending.to) end
    sending = nil
end

-- What a take is about to move: { sender, returned, items = { { id, n, before } } }.
-- Review 2-4: several takes within a few seconds are judged together (one
-- list, the bags compared once per item against the count before the first).
-- Review 2-5: the hook runs after the client's call; if the attachment is
-- already gone, the copy read at MAIL_INBOX_UPDATE is used.
local takings, lastTakeAt = {}, 0
local inboxCache = {}

local function attachment(index, attach)
    local _, itemID, _, count = ns.call(GetInboxItem, index, attach)
    local id = ns.num(itemID)
    if not id and fn(GetInboxItemLink) then id = Delivery.itemIDOf(ns.call(GetInboxItemLink, index, attach)) end
    return id, ns.num(count)
end

-- GF-FIX-E (review M-22): the header says whether a mail has attachments
-- (hasItem: a count on retail, nil when none). nil only counts as "none" once
-- this client has shown the field at least once; until then every slot is read.
local headerHasItem = false
local function readHeader(index)
    local _, _, sender, _, money, cod, _, hasItem, _, wasReturned = ns.call(GetInboxHeaderInfo, index)
    if hasItem ~= nil then headerHasItem = true end
    return { sender = str(sender), cod = ns.num(cod) or 0, returned = wasReturned == true or wasReturned == 1,
        items = {}, hasItem = hasItem, money = ns.num(money) or 0 } -- GF-006-I: money
end
local function readSlots(index, m)
    if m.read then return m end
    local h = m.hasItem
    m.hasItem, m.read = nil, true
    if h == false or h == 0 or (h == nil and headerHasItem) then return m end
    for j = 1, Delivery.RECEIVE_SLOTS do
        local id, n = attachment(index, j)
        if id and n then m.items[j] = { id = id, n = n } end
    end
    return m
end
local function readMail(index) return readSlots(index, readHeader(index)) end

-- Open orders of mine (customer or crafter) exist.
local function anyOpenOrder()
    local my = me()
    if not my then return false end
    for _, v in pairs(O().all()) do
        if v.state ~= "deal" and v.state ~= "cancel" and (v.customer == my or v.crafter == my) then return true end
        if v.crafter == my and O().awaitingPay(v) then return true end -- GF-006-I: 待付款
    end
    return false
end
Delivery.anyOpenOrder = anyOpenOrder
Delivery.inboxReads = 0 -- tests: mails read by the last MAIL_INBOX_UPDATE

local lastTakeKey, lastTakeClock
function Delivery.onInboxUpdate()
    -- The inbox changed: a mail at the same index is another mail now (review M-23).
    lastTakeKey, lastTakeClock = nil, nil
    inboxCache = {}
    Delivery.inboxReads = 0
    if not fn(GetInboxHeaderInfo) then return end
    -- Review M-22: no open order = nothing a mail could settle; the take itself
    -- still reads the mail live (evidence for 可用 is never lost).
    if not anyOpenOrder() then return end
    local n = fn(GetInboxNumItems) and ns.num((ns.call(GetInboxNumItems))) or 50
    -- Headers first (learns whether hasItem exists), then slots of mails with items.
    local heads = {}
    for i = 1, math.min(n, 100) do
        local m = readHeader(i)
        if m.sender == "" and m.hasItem == nil and not fn(GetInboxNumItems) then
            -- No count from the client: an empty header may still have slots; read them to decide.
            readSlots(i, m)
            if not next(m.items) then break end
        end
        heads[#heads + 1] = { i = i, m = m }
    end
    for _, x in ipairs(heads) do
        local m = readSlots(x.i, x.m)
        Delivery.inboxReads = Delivery.inboxReads + 1
        if not (m.sender == "" and not next(m.items) and (m.money or 0) == 0) then inboxCache[x.i] = m end
    end
end

-- The client's frame time: two hooks of one call see the same value; two takes
-- never do (each waits for the server).
local function takeClock()
    if fn(GetTime) then local t = ns.num((ns.call(GetTime))); if t then return "f" .. t end end
    return "s" .. tostring(ns.now())
end

function Delivery.onTake(index, attach)
    local live = readMail(index)
    local cached = inboxCache[index]
    local m = (live.sender ~= "" and next(live.items)) and live or cached
    if not m or m.sender == "" then
        Delivery.log("mail", "not-loaded")
        return "not-loaded"
    end
    local items = {}
    for j, it in pairs(m.items) do
        if not attach or j == attach then items[#items + 1] = { id = it.id, n = it.n } end
    end
    if #items == 0 then Delivery.log("mail", "not-loaded"); return "not-loaded" end
    -- GF-FIX-E (review M-23): the same take reported twice (a second hook) counts
    -- once: same slot, same mail (sender and items), same frame, no inbox change
    -- in between. The next mail moving into slot 1 within the same second is
    -- another mail (MAIL_INBOX_UPDATE came between, or other sender or items).
    table.sort(items, function(x, y) if x.id ~= y.id then return x.id < y.id end return x.n < y.n end)
    local parts = { tostring(index), tostring(attach), m.sender }
    for _, it in ipairs(items) do parts[#parts + 1] = it.id .. "x" .. it.n end
    local key, clock = table.concat(parts, ":"), takeClock()
    if key == lastTakeKey and clock == lastTakeClock then return "duplicate" end
    lastTakeKey, lastTakeClock = key, clock
    if cached and attach then cached.items[attach] = nil elseif cached then cached.items = {} end
    takings[#takings + 1] = { sender = authorByName(m.sender), returned = m.returned, items = items,
        cod = m.cod, at = ns.now() }
    -- The bag count before THIS take (the first take of an item keeps its own).
    for _, it in ipairs(items) do it.before = countOf(it.id) end
    lastTakeAt = ns.now()
    ns.after(Delivery.BAG_WAIT, function()
        if ns.now() - lastTakeAt >= Delivery.BAG_WAIT - 0.01 then Delivery.onBagsSettledMail() end
    end)
    return "waiting"
end

-- GF-006-I: gold taken from a mail (TakeInboxMoney, or AutoLootMailItem which
-- takes it too). Read the sender and the amount now (the hook runs after the
-- call, before the server answers), then after MONEY_WAIT seconds check that
-- my money really went up by that much (GetMoney; a client without it: the
-- take alone). Never in combat (looked at again after it).
local moneyTakes, lastMoneyKey, lastMoneyClock = {}, nil, nil
local function money() return fn(GetMoney) and ns.num((ns.call(GetMoney))) or nil end
function Delivery.onTakeMoney(index)
    local live = readHeader(index)
    local cached = inboxCache[index]
    local m = (live.sender ~= "" and (live.money or 0) > 0) and live or cached
    if not m or m.sender == "" or (m.money or 0) <= 0 then return "no-money" end
    local key, clock = tostring(index) .. ":" .. m.sender .. ":" .. m.money, takeClock()
    if key == lastMoneyKey and clock == lastMoneyClock then return "duplicate" end
    lastMoneyKey, lastMoneyClock = key, clock
    if m.returned then
        -- GF-019-C: my gold came back from him (returned, or it expired): not 已寄款 any more.
        local from = authorByName(m.sender)
        if from and Delivery.sentBack(from, m.money) > 0 then
            Delivery.log("money", "sent-back", from)
            if cached then cached.money = 0 end
            if ns.OrdersUI and ns.OrdersUI.refresh then ns.OrdersUI.refresh() end
        end
        return "returned"
    end
    local who = authorByName(m.sender)
    if not who then Delivery.log("money", "not-member"); return "not-member" end
    if #Delivery.owedBy(who) == 0 then Delivery.log("money", "no-order", who); return "no-order" end
    local take = { who = who, money = m.money, before = money(), at = ns.now() }
    if cached then cached.money = 0 end
    moneyTakes[#moneyTakes + 1] = take
    ns.after(Delivery.MONEY_WAIT, function() Delivery.settleMoney(take) end)
    return "waiting"
end

function Delivery.settleMoney(take, tries)
    if take.done then return take.result end
    if ns.inCombat() then
        tries = (tries or 0) + 1
        if tries <= 60 then ns.after(Delivery.COMBAT_RETRY, function() Delivery.settleMoney(take, tries) end) end
        return "combat"
    end
    take.done = true
    for i, x in ipairs(moneyTakes) do if x == take then table.remove(moneyTakes, i); break end end
    -- Taken = my money is at least what it was at the take plus that gold
    -- (several takes in a row: each one's own before; money only comes in).
    local after = money()
    if take.before and after and after - take.before < take.money then
        take.result = "no-money"
        Delivery.log("money", "no-money", take.who)
        return take.result
    end
    take.result = Delivery.payFromMail(take.who, take.money)
    Delivery.log("money", take.result, take.who)
    return take.result
end

function Delivery.onBagsSettledMail()
    local list = takings
    takings = {}
    if #list == 0 then return end
    -- One bag check per item over every take in the window.
    local byItem = {}
    for _, t in ipairs(list) do
        for _, it in ipairs(t.items) do
            local b = byItem[it.id]
            if not b then byItem[it.id] = { before = it.before, n = it.n } else b.n = b.n + it.n end
        end
    end
    local okItem = {}
    for id, b in pairs(byItem) do okItem[id] = b.before ~= nil and countOf(id) ~= nil and countOf(id) - b.before == b.n end
    for _, t in ipairs(list) do Delivery.settleOne(t, okItem) end
end

function Delivery.settleOne(t, okItem)
    if not t.sender then Delivery.log("mail", "not-member"); return end
    local merged, order = {}, {}
    for _, it in ipairs(t.items) do
        local m = merged[it.id]
        if not m then m = { id = it.id, n = 0 }; merged[it.id] = m; order[#order + 1] = m end
        m.n = m.n + it.n
    end
    local received, sureAll = {}, true
    for _, it in ipairs(order) do
        local code = Delivery.judgeMail({ sender = t.sender, returned = t.returned, id = it.id, n = it.n,
            before = 0, after = okItem[it.id] and it.n or -1 })
        if code == "ok" then Delivery.markVerified("mailTake") end
        if code == "returned" then
            -- A returned mail back at the crafter: take the count back (R-7.3).
            -- GF-030-B (R13-17): the orders handed over by mail first (as the
            -- mail was given out: oldest first), then any other with a count;
            -- the mail's count is shared out, not all on the oldest of the item.
            local mailed, other = {}, {}
            for _, v in ipairs(O().between(me(), t.sender)) do
                if v.crafter == me() and v.item == it.id and (v.gave or 0) > 0 then
                    if v.deliveredHow == "mail" then mailed[#mailed + 1] = v else other[#other + 1] = v end
                end
            end
            for _, v in ipairs(other) do mailed[#mailed + 1] = v end
            local left = it.n
            for _, v in ipairs(mailed) do
                if left <= 0 then break end
                local take = math.min(left, v.gave)
                left = left - take
                O().crafter(v, "gave", -take)
                if v.state == "checking" then O().crafter(v, "undeliver") end
            end
            Delivery.log("mail", "returned", t.sender)
        else
            if code ~= "ok" then sureAll = false end
            received[it.id] = (received[it.id] or 0) + it.n
        end
    end
    if next(received) then
        -- Cash on delivery: taking the item means it was paid (R-7.3). Marked
        -- before the order may close (closed orders cannot change).
        -- GF-030-B (R13-16): the orders this mail fills (as apply gives it out)
        -- when the COD covers their prices; else the only unpaid order of these
        -- items whose price is the COD; else nothing (the crafter's 已收款).
        if t.cod > 0 then
            local mine = {}
            for _, v in ipairs(O().between(me(), t.sender)) do
                if v.customer == me() and received[v.item] and not v.paid then mine[#mine + 1] = v end
            end
            local filled = {}
            for id, n in pairs(received) do
                for _, a in ipairs(Delivery.allocate(mine, id, n, function(v) return v.got end)) do filled[#filled + 1] = a.view end
            end
            local pick = Delivery.pickPay(mine, t.cod, filled)
            for _, v in ipairs(pick) do O().customer(v.id, "paid") end
            if #pick == 0 then Delivery.log("money", "cod-unsure", t.sender) end
        end
        local touched = Delivery.apply(t.sender, received, nil, "mail", sureAll)
        Delivery.log("mail", touched > 0 and (sureAll and "ok" or "bag-delta") or "no-order", t.sender)
    end
end

function Delivery.install()
    if Delivery.installed then return end
    Delivery.installed = true
    if not fn(hooksecurefunc) then return end
    if fn(SendMail) then pcall(hooksecurefunc, "SendMail", function(recipient) Delivery.onSendMail(recipient) end) end
    if fn(TakeInboxItem) then pcall(hooksecurefunc, "TakeInboxItem", function(i, j) Delivery.onTake(i, j) end) end
    if fn(AutoLootMailItem) then pcall(hooksecurefunc, "AutoLootMailItem", function(i) Delivery.onTakeMoney(i); Delivery.onTake(i) end) end
    -- GF-006-I: the gold of a mail (the open mail's money button, the client's 全部打開).
    if fn(TakeInboxMoney) then pcall(hooksecurefunc, "TakeInboxMoney", function(i) Delivery.onTakeMoney(i) end) end
end

function Delivery.resetSession()
    trade, sending, completeAt = nil, nil, nil; takings, inboxCache, lastTakeAt = {}, {}, 0
    lastTakeKey, lastTakeClock, headerHasItem = nil, nil, false
    moneyTakes, lastMoneyKey, lastMoneyClock = {}, nil, nil
end
