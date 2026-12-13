-- Orders (GF-006-B, spec docs/spec/GF-006_crafting-orders_v1.0.md §4–§6):
-- crafting services, orders, closing and reminders. Synced on the GFTKO
-- ledger (Ledger.lua); every member who has the toolkit sees and relays all
-- orders (R-5.5).
--
-- Records (R-5.6): each side writes only its own half.
--   O  (author = crafter)  services: active professions (R-4.2) and fees (R-4.3)
--   W  (author = customer) the customer's open orders and the customer's actions
--   J  (author = crafter)  the crafter's actions on orders
--   M  (author = customer) reserved for web orders (R-9.3, phase 1.5); read, never written here
-- What a row shows is Orders.view(): a pure merge of W (or M) and the J
-- halves (offline tests cover it).
--
-- Value format: entries "/"-separated, fields "k=v" ","-separated, values
-- escaped with Ledger.esc. Numbers base 36. Unknown keys are kept as is.

local _, ns = ...
local str = ns.str

local Orders = {}
ns.Orders = Orders

Orders.PREFIX = "GFTKO"
Orders.ORDER_VERSION = 1
Orders.DAY = 86400
Orders.KEEP_CLOSED = 7 * 86400        -- R-6.10: closed rows move to history after 7 days
Orders.CRAFTER_CLOSE = 14 * 86400     -- R-6.5
Orders.HISTORY_MAX = 100              -- R-6.10, per character
Orders.MAX_OPEN = 30                  -- open orders per customer (keeps W small)
Orders.UNDO = 5                       -- R-6.7
Orders.UNPAID_DAYS = 2 -- GF-006-I: handed over and not paid this many days: remind both sides (each period once)
Orders.STALE_DAYS = { waiting = 2, making = 3, checking = 1, unpaid = Orders.UNPAID_DAYS } -- R-6.9 (adjustable in 同步與診斷)
Orders.ENCHANTING = 333

local function S() return ns.Share end
local function b36(n) return S().b36(n) end
local function unb36(s) return S().unb36(s) end
local esc = function(v) return ns.Ledger.esc(v) end
local unesc = function(v) return ns.Ledger.unesc(v) end
-- spec §12 item 5: a test build moves the order clock forward with
-- /gftk orders shift <days> (local only; records keep the real time).
-- GF-030-B (R13-27): only a test build shifts. A release build ignores a
-- shift left in the save by an earlier test build and clears it, so it never
-- reaches the times on the wire (cr, sa, ac, dt ...).
local function now()
    local o = ns.db and type(ns.db.orders) == "table" and ns.db.orders or nil
    local shift = o and ns.num(o.debugShift) or 0
    if shift ~= 0 and not (ns.isTestBuild and ns.isTestBuild()) then
        o.debugShift, shift = nil, 0
    end
    return S().serverNow() + shift
end
Orders.now = now

---------------------------------------------------------------------------
-- Encoding (pure)
---------------------------------------------------------------------------

-- Numeric fields (base 36 on the wire); everything else is a string.
-- GF-006-F: pr = 下單價格 (the total the customer pays; fe carries the same
-- number so 0.16.24 and older read it as the fee), fm = 1 when the crafter's
-- quoted fee (fq) included the materials.
-- GF-006-F 提出修改: the crafter's J carries xp (proposed price), xm (proposed
-- materials the customer brings, "0" = none), xr (one short reason, text) and
-- xt (when it was proposed: the proposal's id); the customer's W answers with
-- xa = xt (同意) or xd = xt (不同意) and xs (when answered).
-- GF-006-G (owner 2026-12-01 「可設定金額是否公開」): pp = "1" on the
-- customer's W entry = 公開金額 (everyone's list shows the price). A string,
-- not a number (as pd): 0.16.35 and older keep it as unknown text, show
-- nothing new and write it back unchanged. No pp (every older order) = not public.
local NUM = { ver = true, cr = true, rc = true, it = true, q = true, fe = true, fq = true, qt = true,
    pr = true, fm = true, xp = true, xt = true, xa = true, xd = true, xs = true,
    sk = true, sa = true, gt = true, gv = true, ac = true, dt = true, lt = true, rt = true,
    gs = true } -- GF-030-B (R13-18): gs on J = since when gv counts (the crafter's count after a 退回)

function Orders.encodeEntry(e)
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

function Orders.decodeEntry(s)
    local e = {}
    for field in str(s):gmatch("[^,]+") do
        local k, v = field:match("^(%w+)=(.*)$")
        if not k then return nil end
        if NUM[k] then
            local n = unb36(v)
            if not n then return nil end
            e[k] = n
        else
            e[k] = unesc(v)
        end
    end
    return e
end

function Orders.encodeList(list)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = Orders.encodeEntry(e) end
    return table.concat(out, "/")
end

function Orders.decodeList(s)
    local list = {}
    if str(s) == "" then return list end
    for part in str(s):gmatch("[^/]+") do
        local e = Orders.decodeEntry(part)
        if not e or not e.id then return nil end
        list[#list + 1] = e
    end
    return list
end

-- Materials the customer gives: "itemID*count+itemID*count" <-> { [itemID] = count }.
function Orders.encodeMats(m)
    local ids = {}
    for id in pairs(m or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    local out = {}
    for _, id in ipairs(ids) do
        if m[id] and m[id] > 0 then out[#out + 1] = tostring(id) .. "*" .. tostring(m[id]) end
    end
    return table.concat(out, "+")
end
function Orders.decodeMats(s)
    local m = {}
    for id, n in str(s):gmatch("(%d+)%*(%d+)") do m[tonumber(id)] = tonumber(n) end
    return m
end

-- Services (O): "a=164.171,f164=<fee>,r2660=<fee>" (fees base 36; 0 = free).
-- GF-006-F: "mf164=1" / "mr2660=1" = that fee includes the materials (含料);
-- no key = the customer brings them (自備料). Old versions skip these keys.
function Orders.encodeServices(sv)
    local active = {}
    for skill, on in pairs(sv.active or {}) do if on then active[#active + 1] = skill end end
    table.sort(active)
    local out = {}
    if #active > 0 then
        local a = {}
        for i, s in ipairs(active) do a[i] = tostring(s) end
        out[#out + 1] = "a=" .. table.concat(a, ".")
    end
    local fk = {}
    for skill in pairs(sv.fees or {}) do fk[#fk + 1] = skill end
    table.sort(fk)
    for _, skill in ipairs(fk) do out[#out + 1] = "f" .. skill .. "=" .. b36(sv.fees[skill]) end
    local rk = {}
    for id in pairs(sv.recipeFees or {}) do rk[#rk + 1] = id end
    table.sort(rk)
    -- "r<recipe>s<skill>": the upload nests recipe fees under their profession.
    for _, id in ipairs(rk) do
        local skill = sv.recipeSkill and sv.recipeSkill[id]
        out[#out + 1] = "r" .. id .. (skill and ("s" .. skill) or "") .. "=" .. b36(sv.recipeFees[id])
    end
    for _, skill in ipairs(fk) do
        if sv.feeMats and sv.feeMats[skill] then out[#out + 1] = "mf" .. skill .. "=1" end
    end
    for _, id in ipairs(rk) do
        if sv.recipeMats and sv.recipeMats[id] then out[#out + 1] = "mr" .. id .. "=1" end
    end
    return table.concat(out, ",")
end
function Orders.decodeServices(s)
    local sv = { active = {}, fees = {}, recipeFees = {}, recipeSkill = {}, feeMats = {}, recipeMats = {} }
    for field in str(s):gmatch("[^,]+") do
        local k, v = field:match("^(%w+)=(.*)$")
        if k == "a" then
            for id in v:gmatch("%d+") do sv.active[tonumber(id)] = true end
        elseif k and k:match("^f%d+$") and unb36(v) then
            sv.fees[tonumber(k:sub(2))] = unb36(v)
        elseif k and k:match("^r%d+$") and unb36(v) then
            sv.recipeFees[tonumber(k:sub(2))] = unb36(v)
        elseif k and k:match("^r%d+s%d+$") and unb36(v) then
            local id, skill = k:match("^r(%d+)s(%d+)$")
            sv.recipeFees[tonumber(id)] = unb36(v)
            sv.recipeSkill[tonumber(id)] = tonumber(skill)
        elseif k and k:match("^mf%d+$") and v == "1" then
            sv.feeMats[tonumber(k:sub(3))] = true
        elseif k and k:match("^mr%d+$") and v == "1" then
            sv.recipeMats[tonumber(k:sub(3))] = true
        end
    end
    -- A flag without its fee means nothing (the fee was cleared).
    for skill in pairs(sv.feeMats) do if sv.fees[skill] == nil then sv.feeMats[skill] = nil end end
    for id in pairs(sv.recipeMats) do if sv.recipeFees[id] == nil then sv.recipeMats[id] = nil end end
    return sv
end

---------------------------------------------------------------------------
-- Ledger
---------------------------------------------------------------------------

local function validGroup(g) return g == "O" or g == "W" or g == "J" or g == "M" end
local function validAuthor(a)
    return type(a) == "string" and a ~= "" and not a:find("[~%.]") and S().memberFor(a) ~= nil
end
local function validValue(_, g, v)
    if #v > 12000 then return false end -- 64 parts of a B/D value
    if g == "O" then return true end
    local list = Orders.decodeList(v)
    if not list then return false end
    -- GF-006-C: M holds web orders only ("w" ids, src w); a game order can never be replaced by one.
    if g == "M" then
        for _, e in ipairs(list) do
            if not str(e.id):match("^w[0-9a-z.]+$") or e.src ~= "w" then return false end
        end
    end
    return true
end

local cache = { version = -1 }
Orders.ledger = ns.Ledger.new({
    id = "orders", prefix = Orders.PREFIX, burst = 6, refill = 0.5, loginDelay = 25,
    validAuthor = validAuthor, validGroup = validGroup, validValue = validValue,
    selfAuthor = function() return S().selfAuthor() end,
    changeDelay = 1, -- GF-001-D25 (was 2): an order change by hand reaches the others within about 2 s
    onChange = function() cache.version = -1; if Orders.onChanged then Orders.onChanged() end; Orders.notifySoon() end,
    onCustom = function(...) return Orders.onCustom(...) end,
    mergeSelf = function(g, v) return Orders.mergeSelf(g, v) end,
})
local led = Orders.ledger

local svCache = {}
-- Decoded services of author a (cached by the record's hash). Callers that
-- change the result must copy it first (setActive/setFee do).
function Orders.services(a)
    local rec = a and led:get(a, "O")
    if not rec then return { active = {}, fees = {}, recipeFees = {}, recipeSkill = {}, feeMats = {}, recipeMats = {} } end
    local c = svCache[a]
    if c and c.h == rec.h then return c.sv end
    local sv = Orders.decodeServices(rec.v)
    svCache[a] = { h = rec.h, sv = sv }
    return sv
end

local function listOf(a, g)
    local rec = a and led:get(a, g)
    return rec and Orders.decodeList(rec.v) or {}
end
Orders.listOf = listOf

-- GF-031-B (GF-REVIEW-13 R13-7, 委託): one entry merged field by field. The
-- entry with the later state time (sa) is the base; what changes without a
-- new sa comes by its own time: W 退回 (rt, with its count gt), the lock
-- (lk by lt), the answer to a proposal (xa / xd by xs, with the price and
-- materials an agree wrote), the count (gt, the larger); J the count (gv by
-- gs, else the larger), the proposal (xp / xm / xr by xt). 已付款 (pd) is
-- kept when either copy has it (a 改回未付款 on one computer can come back
-- from the other's older copy: two computers and a take-back, rare).
function Orders.mergeEntry(g, m, e)
    local base, other = m, e
    if (e.sa or 0) > (m.sa or 0) then base, other = e, m end
    local out = ns.copy(base)
    if g == "W" then
        local rb, ro = out.rt or 0, other.rt or 0
        if ro > rb then out.rt, out.gt = other.rt, other.gt
        elseif ro == rb and (other.gt or 0) > (out.gt or 0) then out.gt = other.gt end
        if (other.lt or 0) > (out.lt or 0) then out.lk, out.lt = other.lk, other.lt end
        if (other.xs or 0) > (out.xs or 0) then
            out.xa, out.xd, out.xs = other.xa, other.xd, other.xs
            if other.xa then out.pr, out.fe, out.m = other.pr, other.fe, other.m end
        end
    else
        local gb, go = out.gs or 0, other.gs or 0
        if go > gb then out.gs, out.gv = other.gs, other.gv
        elseif go == gb and (other.gv or 0) > (out.gv or 0) then out.gv = other.gv end
        if (other.xt or 0) > (out.xt or 0) then out.xp, out.xm, out.xr, out.xt = other.xp, other.xm, other.xr, other.xt end
    end
    if other.pd == "1" then out.pd = "1" end
    return out
end

-- GF-031-B (R13-7): an entry of an older copy that I do not hold any more
-- was taken off on purpose: moved to my history, or closed long enough ago
-- that maintain() would have moved it (W: 7 days after its close; J: the
-- order closed and past its keep time, or gone for 30 days). It does not
-- come back.
local function droppedOnPurpose(g, e, t)
    local o = ns.db and type(ns.db.orders) == "table" and ns.db.orders or nil
    local key = ns.Data and ns.Data.player and ns.Data.player().guid
    local h = o and type(o.history) == "table" and key and o.history[key]
    if type(h) == "table" then
        for _, x in ipairs(h) do if type(x) == "table" and x.id == e.id then return true end end
    end
    if g == "W" then
        return (e.st == "x" or e.st == "d") and t - (e.sa or t) >= Orders.KEEP_CLOSED
    end
    local v = Orders.all()[e.id]
    if v then return (v.state == "deal" or v.state == "cancel") and Orders.keepUntil(v) <= t end
    return t - (e.sa or t) >= 30 * Orders.DAY
end

-- Review 3-3: another computer of mine wrote a copy of my W or J that differs
-- from ours (an older one; GF-031-B: or a newer one from before this login,
-- Ledger guardOwn). Merge it: every id from both (GF-031-B R13-7: not one I
-- took off on purpose), each entry field by field (mergeEntry); then write
-- it as ours again. Returns true when ours changed.
function Orders.mergeSelf(g, v)
    if g ~= "W" and g ~= "J" then return false end
    local incoming = Orders.decodeList(v)
    if not incoming then return false end
    local me = S().selfAuthor()
    local mine = listOf(me, g)
    local at = {}
    for i, e in ipairs(mine) do at[e.id] = i end
    local t = now()
    local changed = false
    for _, e in ipairs(incoming) do
        local i = at[e.id]
        if i then
            local merged = Orders.mergeEntry(g, mine[i], e)
            if Orders.encodeEntry(merged) ~= Orders.encodeEntry(mine[i]) then mine[i] = merged; changed = true end
        elseif not (g == "W" and not Orders.ownsId(me, e.id)) and not droppedOnPurpose(g, e, t) then
            mine[#mine + 1] = e
            at[e.id] = #mine
            changed = true
        end
    end
    if changed then led:put(g, Orders.encodeList(mine)) end
    return changed
end

-- GF-031-B (GF-REVIEW-13 R13-10): a game order's id names its customer:
-- "g" .. Share.hash(author) .. "." (newId, 0.11.0 and later; the first
-- 0.11.0 build, never released, wrote the author id itself: still taken).
-- A "g" id that names another author holding records here is not a's
-- order: not used, so a copy with the same id cannot take the order over.
-- An id naming nobody known is left as it is (nothing to take over; older
-- test data). Other ids (web "w", checked with M) are not checked here.
local owners = { version = -1 }
local function ownerOf(p)
    if owners.version ~= led.version then
        local by = {}
        for _, x in ipairs(led:authors()) do by[S().hash(x)] = x; by[x] = x end
        owners = { version = led.version, by = by }
    end
    return owners.by[p]
end
function Orders.ownsId(a, id)
    if type(id) ~= "string" or id:sub(1, 1) ~= "g" then return true end
    local p = id:match("^g([^%.]*)%.")
    if not p then return true end
    if type(a) == "string" and (p == S().hash(a) or p == a) then return true end
    return ownerOf(p) == nil
end

-- GF-031-B (GF-REVIEW-13 R13-12): the two times of a crafter's J that decide
-- an order against the customer are used only when they can be true: the
-- accept (ac) that makes the earliest crafter of a guild order, and the
-- delivery (dt) and close (sa) of the crafter's 14-day close. Not before the
-- order was made (cr, CR_SLACK for clocks; a web order's cr comes from the
-- website: FUTURE) and not after the time of the record they came in
-- (+ FUTURE, as the ledger allows; a test build's own shift on top). An
-- accept at 0 or a 14-day close dated before the order or ahead is left
-- out; honest data always fits. Orders.view gets the records' times (recT).
Orders.CR_SLACK = 60
function Orders.timeLow(w)
    local lo = (w and w.cr) or 0
    if w and w.src ~= nil and w.src ~= "g" then return lo - ns.Ledger.FUTURE end
    return lo - Orders.CR_SLACK
end
function Orders.timeHigh(recT, a, shift)
    local t = recT and a and recT[a]
    if not t then return math.huge end
    return t + ns.Ledger.FUTURE + math.max(0, shift or 0)
end

---------------------------------------------------------------------------
-- Services and fees (R-4.2 – R-4.5)
---------------------------------------------------------------------------

-- { [skill] = { [guid] = true } } of every crafter taking orders, rebuilt when
-- the ledger changes (the recipe page asks for every crafter of every row).
local activeCache = { version = -1 }
function Orders.activeSets()
    if activeCache.version == led.version then return activeCache.sets end
    local sets = {}
    for _, a in ipairs(led:authors()) do
        if led:get(a, "O") then
            for skill in pairs(Orders.services(a).active) do
                sets[skill] = sets[skill] or {}
                sets[skill][S().guidOf(a)] = true
            end
        end
    end
    activeCache = { version = led.version, sets = sets }
    return sets
end

function Orders.isActive(guid, skill)
    if not guid then return false end
    local set = Orders.activeSets()[tonumber(skill) or -1]
    return set ~= nil and set[guid] == true
end

function Orders.isActiveAny(guid)
    if not guid then return false end
    for _, set in pairs(Orders.activeSets()) do if set[guid] then return true end end
    return false
end

-- R-4.3/R-4.4: recipe fee, else profession fee, else nil (not filled in).
-- 0 is free and is final (no fallback). GF-006-F: the second value is true
-- when that fee includes the materials (含料), false when the customer brings
-- them (自備料, the default), nil when there is no fee.
function Orders.feeOf(sv, skill, recipe)
    if recipe and sv.recipeFees[recipe] ~= nil then
        return sv.recipeFees[recipe], (sv.recipeMats and sv.recipeMats[recipe]) == true
    end
    if skill and sv.fees[skill] ~= nil then
        return sv.fees[skill], (sv.feeMats and sv.feeMats[skill]) == true
    end
    return nil, nil
end
function Orders.feeFor(guid, skill, recipe)
    local a = guid and S().authorOf(guid)
    if not a then return nil end
    return Orders.feeOf(Orders.services(a), skill, recipe)
end

-- Guild order (R-4.3): the lowest filled-in fee among the crafters; nil when nobody filled one in.
-- GF-006-F: also whether that fee includes the materials.
function Orders.lowestFee(crafters, skill, recipe)
    local best, bestMats
    for _, m in ipairs(crafters or {}) do
        local f, withMats = Orders.feeFor(m.guid, skill, recipe)
        if f ~= nil and (best == nil or f < best) then best, bestMats = f, withMats end
    end
    return best, bestMats
end

local function myServices() return ns.copy(Orders.services(S().selfAuthor())) end

function Orders.setActive(skill, on)
    local sv = myServices()
    sv.active[skill] = on and true or nil
    return led:put("O", Orders.encodeServices(sv))
end

-- fee nil = not filled in (the key is removed), 0 = free.
-- GF-006-F: withMats = true when the fee includes the materials (含料).
function Orders.setFee(skill, fee, withMats)
    local sv = myServices()
    sv.fees[skill] = fee
    sv.feeMats = sv.feeMats or {}
    sv.feeMats[skill] = (fee ~= nil and withMats) and true or nil
    return led:put("O", Orders.encodeServices(sv))
end
function Orders.setRecipeFee(recipe, fee, skill, withMats)
    local sv = myServices()
    sv.recipeFees[recipe] = fee
    sv.recipeMats = sv.recipeMats or {}
    sv.recipeMats[recipe] = (fee ~= nil and withMats) and true or nil
    sv.recipeSkill = sv.recipeSkill or {}
    sv.recipeSkill[recipe] = fee ~= nil and (skill or sv.recipeSkill[recipe]) or nil
    return led:put("O", Orders.encodeServices(sv))
end

-- R-4.2 sort for a list of crafters: active and online, active, online, others.
function Orders.sortCrafters(list, skill)
    local set = Orders.activeSets()[tonumber(skill) or -1]
    if not set then return list end -- nobody active: the list keeps its order (online first)
    local function rank(m)
        local active = m.guid ~= nil and set[m.guid] == true
        if active and m.online then return 0 end
        if active then return 1 end
        if m.online then return 2 end
        return 3
    end
    local ranked = {}
    for i, m in ipairs(list or {}) do ranked[i] = { m = m, r = rank(m), i = i } end
    table.sort(ranked, function(x, y)
        if x.r ~= y.r then return x.r < y.r end
        return x.i < y.i
    end)
    for i, x in ipairs(ranked) do list[i] = x.m end
    return list
end

---------------------------------------------------------------------------
-- Merge (pure, R-5.6): one order's state from its halves
---------------------------------------------------------------------------

-- w: the customer's entry (from W, or from M for a web order without a W
-- entry yet); jobs: { [crafter author] = J entry for this order }; cust: the
-- customer's author. Returns the view (see the fields below).
-- v1.4a tie rule: GUID strings compared byte by byte (never locale order).
function Orders.guidLess(x, y)
    local n = math.min(#x, #y)
    for i = 1, n do
        local a, b = x:byte(i), y:byte(i)
        if a ~= b then return a < b end
    end
    return #x < #y
end
local function authorLess(x, y) return Orders.guidLess(S().guidOf(x), S().guidOf(y)) end

-- recT (GF-031-B R13-12): { [crafter] = the time of their J record, shift },
-- given by Orders.all(); nil = times not checked (a pure merge, as before).
function Orders.view(w, jobs, cust, web, recT)
    local v = {
        id = w.id, customer = cust, src = w.src or "g", created = w.cr or 0, recipe = w.rc, item = w.it,
        skill = w.sk, qty = math.max(1, w.q or 1), mats = Orders.decodeMats(w.m), fee = w.fe or 0,
        feeQuoted = w.fq, quote = w.qt, guild = w.cf == "*" or w.cf == nil, ext = w.ex,
        price = w.pr, feeMats = w.fm == 1 or nil,
        pricePublic = w.pp == "1", -- GF-006-G
        dest = (type(w.ds) == "string" and w.ds ~= "") and w.ds or nil, -- GF-042-A: 要召到哪 (text)
        got = w.gt or 0, gave = 0, state = "waiting", since = w.cr or 0,
    }
    jobs = jobs or {}
    -- Who has it?
    local crafter, job
    if not v.guild then
        crafter = w.cf
        job = jobs[crafter]
    else
        -- v1.4a: the lock wins; the locked crafter dropping it (statusAt >= lockedAt)
        -- puts it back to 等接單. Only crafters who accept after that drop can
        -- take it (review 3-1: it is never handed to someone who was too late).
        local lockedJob = w.lk and jobs[w.lk]
        local dropped = lockedJob and lockedJob.st == "b" and (lockedJob.sa or 0) >= (w.lt or 0)
        if w.lk and lockedJob and not dropped then
            crafter, job = w.lk, lockedJob
        elseif w.lk and not lockedJob and (w.st == "d" or w.st == "x") then
            -- GF-030-B (R13-13): closed by the customer while locked; the locked
            -- crafter's J is gone since (his 7 days): still his order, never
            -- another crafter's old accept.
            crafter = w.lk
        else
            local after = dropped and (lockedJob.sa or 0) or nil
            local best
            local lo = recT and Orders.timeLow(w) or -math.huge
            for a, j in pairs(jobs) do
                -- GF-031-B (R13-12): an accept that cannot be true does not count.
                if (j.st == "a" or j.st == "d" or j.st == "m" or j.st == "c") and j.ac and (not after or j.ac > after)
                    and j.ac >= lo and j.ac <= Orders.timeHigh(recT, a, recT and recT.shift) then
                    if not best or j.ac < best.ac or (j.ac == best.ac and authorLess(a, best.a)) then best = { a = a, ac = j.ac } end
                end
            end
            if best then crafter, job = best.a, jobs[best.a] end
        end
    end
    v.crafter = crafter
    v.declined = {}
    for a, j in pairs(jobs) do
        if j.st == "n" or j.st == "b" then v.declined[a] = true end
        if j.st == "b" and (j.sa or 0) > (v.droppedAt or 0) then v.droppedAt = j.sa end
    end
    -- returnedAt (rt); 0.11.0 wrote only st = "r" with its time in sa.
    local returnedAt = w.rt or (w.st == "r" and w.sa) or 0
    v.returnedAt = returnedAt > 0 and returnedAt or nil
    if job then
        v.gave = job.gv or 0
        -- GF-030-B (R13-18): after a 退回 the hand-over counts again from 0,
        -- until the crafter's count restarts (gs) or he handed it over again.
        if returnedAt > 0 and (job.gs or 0) < returnedAt and not (job.dt and job.dt > returnedAt) then v.gave = 0 end
    end
    -- GF-006-F: the crafter's proposal (提出修改) and the customer's answer.
    if job and job.xt then
        local p = { price = job.xp, mats = Orders.decodeMats(job.xm), reason = job.xr, at = job.xt, by = crafter }
        if w.xa == job.xt then p.status = "accepted"
        elseif w.xd == job.xt then p.status = "declined"
        else p.status = "pending" end
        p.answeredAt = p.status ~= "pending" and w.xs or nil
        v.proposal = p
    end
    v.progress = math.max(v.got, v.gave)
    v.paid = (w.pd == "1") or (job and job.pd == "1") or false
    -- GF-006-I (local, not on the wire): who said it was paid, when it was handed over.
    v.paidBy = (job and job.pd == "1") and "crafter" or (w.pd == "1" and "customer") or nil
    -- GF-019-B (local): the crafter's J is there (a J without pd = 改回未付款;
    -- a J that is gone = his 7 days after the close, not a change of the payment).
    v.hasJob = job ~= nil
    v.deliveredAt = job and job.dt or nil

    -- Closes: the earliest one wins (R-6.6).
    local closes = {}
    if w.st == "x" then closes[#closes + 1] = { close = "cancel", by = "customer", how = "manual", at = w.sa or 0 } end
    if w.st == "d" then closes[#closes + 1] = { close = "deal", by = "customer", how = w.ch or "manual", at = w.sa or 0 } end
    -- GF-006-C: cancelled on the website (the M copy of a web order).
    if web and web.st == "x" then closes[#closes + 1] = { close = "cancel", by = "web", how = "manual", at = web.sa or 0 } end
    if job and not v.guild and (job.st == "n" or job.st == "b") then
        closes[#closes + 1] = { close = "cancel", by = "crafter", how = "manual", at = job.sa or 0 }
    end
    -- v1.4a: valid only when closedAt - deliveredAt >= 14 days and the last
    -- return (returnedAt) is not after the delivery.
    -- GF-031-B (R13-12): delivered not before the order, closed not after its record.
    if job and job.st == "c" and job.dt and (job.sa or 0) - job.dt >= Orders.CRAFTER_CLOSE
        and not (returnedAt > job.dt)
        and not (recT and (job.dt < Orders.timeLow(w) or (job.sa or 0) > Orders.timeHigh(recT, crafter, recT.shift))) then
        closes[#closes + 1] = { close = "deal", by = "crafter", how = "timeout", at = job.sa or 0 }
    end
    if #closes > 0 then
        -- v1.4a: the earliest closedAt; the same second -> the customer's.
        local rank = { customer = 0, web = 1, crafter = 2 }
        table.sort(closes, function(x, y)
            if x.at ~= y.at then return x.at < y.at end
            return rank[x.by] < rank[y.by]
        end)
        local c = closes[1]
        v.state = c.close
        v.close, v.closedBy, v.closeHow, v.closedAt = c.close, c.by, c.how, c.at
        v.since = c.at
        return v
    end
    if not crafter or not job then
        v.state, v.since = "waiting", w.cr or 0
        if w.st == "p" then v.uncertain = true end
        return v
    end
    local delivered = (job.st == "d" or job.st == "m" or job.st == "c") and job.dt
    if delivered and not (returnedAt > job.dt) then
        v.state, v.since = "checking", job.dt
        v.deliveredHow = job.st == "m" and "mail" or (job.ch or "manual")
    elseif w.st == "p" then
        v.state, v.since, v.uncertain = "checking", w.sa or 0, true
    elseif returnedAt > 0 and (w.st == "r" or returnedAt > (job.dt or 0)) then
        v.state, v.since, v.returned = "making", returnedAt, true
    else
        v.state, v.since = "making", job.ac or job.sa or 0
    end
    return v
end

-- Every order known: { [id] = view }. Cached until the ledger (or the test
-- orders) change.
function Orders.all()
    if cache.version == led.version and cache.testVersion == Orders.testVersion and cache.views then return cache.views end
    local jobsBy, recT = {}, {}
    for _, a in ipairs(led:authors()) do
        local rec = led:get(a, "J")
        recT[a] = rec and rec.t
        for _, j in ipairs(listOf(a, "J")) do
            jobsBy[j.id] = jobsBy[j.id] or {}
            jobsBy[j.id][a] = j
        end
    end
    recT.shift = now() - S().serverNow() -- GF-031-B (R13-12): a test build's clock shift
    local views = {}
    for _, a in ipairs(led:authors()) do
        -- GF-006-C: M = the website's copy of a web order. The customer's own
        -- W entry (once they pressed a button on it) carries their actions;
        -- a cancel on the website still closes it (earliest close wins).
        local web = {}
        for _, m in ipairs(listOf(a, "M")) do web[m.id] = m end
        local seen = {}
        for _, w in ipairs(listOf(a, "W")) do
            -- GF-031-B (R13-10): only an order whose id is this customer's.
            if Orders.ownsId(a, w.id) then
                seen[w.id] = true
                views[w.id] = Orders.view(w, jobsBy[w.id], a, web[w.id], recT)
            end
        end
        for id, m in pairs(web) do
            if not seen[id] then
                local base = ns.copy(m)
                if base.st == "x" then base.st, base.sa = "o", base.cr end
                views[id] = Orders.view(base, jobsBy[id], a, m, recT)
            end
        end
    end
    -- GF-UI-B: test orders (local only, never in the ledger).
    Orders.addTestViews(views)
    cache.version, cache.testVersion, cache.views = led.version, Orders.testVersion, views
    return views
end

function Orders.get(id) return Orders.all()[id] end

-- Open orders between me and author other (both directions), oldest first.
function Orders.between(me, other)
    local list = {}
    for _, v in pairs(Orders.all()) do
        if v.state ~= "deal" and v.state ~= "cancel" then
            if (v.customer == me and v.crafter == other) or (v.customer == other and v.crafter == me) then
                list[#list + 1] = v
            end
        end
    end
    table.sort(list, function(x, y)
        if x.created ~= y.created then return x.created < y.created end
        return x.id < y.id
    end)
    return list
end

---------------------------------------------------------------------------
-- Writing my half
---------------------------------------------------------------------------

local function myList(g)
    local list = listOf(S().selfAuthor(), g)
    return list
end

-- Review 1-2: a write can fail (12,000 bytes). Make room by moving the
-- oldest closed rows to history first; if it still does not fit, report it.
Orders.MAX_VALUE = 12000
local function isClosedEntry(g, e, views)
    if g == "W" then return e.st == "x" or e.st == "d" end
    local v = views[e.id]
    return v ~= nil and (v.state == "deal" or v.state == "cancel")
end
local function saveList(g, list)
    local v = Orders.encodeList(list)
    if #v > Orders.MAX_VALUE then
        local views = Orders.all()
        local closed = {}
        for i, e in ipairs(list) do if isClosedEntry(g, e, views) then closed[#closed + 1] = { i = i, at = e.sa or 0 } end end
        table.sort(closed, function(x, y) if x.at ~= y.at then return x.at < y.at end return x.i < y.i end)
        local drop = {}
        local k = 0
        while #v > Orders.MAX_VALUE and k < #closed do
            k = k + 1
            drop[closed[k].i] = true
            local kept = {}
            for i, e in ipairs(list) do if not drop[i] then kept[#kept + 1] = e end end
            v = Orders.encodeList(kept)
        end
        if #v > Orders.MAX_VALUE then return "full" end
        for i in pairs(drop) do
            local view = views[list[i].id]
            if view then Orders.toHistory(view) end
        end
    end
    local r = led:put(g, v)
    if r == "stored" or r == "same" then return r end
    return r
end
local function saved(r) return r == "stored" or r == "same" end

local function findIn(list, id)
    for i, e in ipairs(list) do if e.id == id then return e, i end end
    return nil
end

local seq = 0
-- Contract (savedvariables §crafting): only [0-9a-z.], at most 64 characters.
-- The customer's part is a hash of their author id; time + sequence make it unique.
function Orders.newId()
    -- GF-006-B2: the sequence no longer wraps at 36 (two orders in the same
    -- second could get the same id); an id already in my W is never reused.
    local mine = {}
    for _, e in ipairs(listOf(S().selfAuthor(), "W")) do mine[e.id] = true end
    local id
    repeat
        seq = seq + 1
        id = "g" .. S().hash(S().selfAuthor()) .. "." .. b36(S().serverNow()) .. b36(seq)
    until not mine[id]
    return id
end

-- GF-006-F (owner 2026-11-29): an order has one 下單價格 (o.price, the total
-- the customer pays the crafter). It goes in pr and, for 0.16.24 and older
-- (which read fe as the fee and check a trade's money against it), in fe too.
-- An order placed without a price (old callers) keeps fe = o.fee, no pr.
-- fm = 1: the crafter's quoted fee fq included the materials.
function Orders.priceFields(e, o)
    if o.price ~= nil then
        local p = math.max(0, math.floor(tonumber(o.price) or 0))
        e.pr, e.fe = p, p
    else
        e.fe = math.max(0, math.floor(o.fee or 0))
    end
    if o.feeQuoted ~= nil and o.feeMats then e.fm = 1 end
    if o.pricePublic then e.pp = "1" end -- GF-006-G: 公開金額
    return e
end

-- GF-006-F: what the customer pays: the 下單價格, or on an order from 0.16.24
-- and older (no pr) the fee it had, as before.
function Orders.priceOf(v)
    if not v then return 0 end
    if v.price ~= nil then return v.price end
    return v.fee or 0
end

-- R-5.2: o = { recipe, item, skill, qty, crafter (author or "*"), mats = { [itemID] = n },
-- price (copper, GF-006-F) or fee (old callers), feeQuoted (nil/0/n), feeMats, quote,
-- pricePublic (GF-006-G: true = 公開金額) }.
-- Returns the id or nil, reason.
-- GF-UI-B: an order to myself is a test order (only in the test mode).
-- GF-042-A: 要召到哪 on a 召喚 order (the W field ds, text; 0.16.59 and older
-- keep it as an unknown key). Never uploaded (wHalf lists its fields).
Orders.DEST_MAX = 45 -- bytes, about 15 Chinese characters
function Orders.cleanDest(s) return ns.cleanText(str(s), Orders.DEST_MAX) end

function Orders.place(o)
    -- GF-042-A: a class service was ordered inside the guild only (its makers
    -- are shared on GFTKS, which never leaves the guild; notes §6).
    -- GF-044-A (owner 2026-12-13): an order to the whole guild may also go to
    -- anyone (不限定): the crafter outside checks for himself (Orders.canMake).
    -- Still never to a named crafter outside (nobody outside shares services).
    local CS = ns.ClassServices
    local service = CS and CS.isSkill(o.skill) or false
    if service and o.xgTo then return nil, "guild-only" end
    -- GF-044-A: 要召到哪 that leaves the guild passes the notes' filter (cross-guild §10.3).
    if service and Orders.cleanDest(o.dest) ~= "" and o.scope == "x" and (Orders.xgOn() or ns.guildState() == "none") then
        local XG = ns.CrossGuild
        if XG and not XG.noteCheck(Orders.cleanDest(o.dest)) then return nil, "dest-blocked" end
    end
    -- GF-035-E: an order to a crafter outside the guild, or any order without a
    -- guild, lives in db.xg (never in the guild's ledger).
    if o.xgTo or (o.scope == "x" and ns.guildState() == "none") then return Orders.xgPlace(o) end
    local me = S().selfAuthor()
    if not me then return nil, "no-author" end
    if o.crafter == me then return Orders.placeTest(o) end
    local list = myList("W")
    -- Review 7-6: declined or dropped orders are not "open".
    local open = 0
    local views = Orders.all()
    for _, e in ipairs(list) do
        local v = views[e.id]
        if e.st ~= "x" and e.st ~= "d" and not (v and (v.state == "deal" or v.state == "cancel")) then open = open + 1 end
    end
    if open >= Orders.MAX_OPEN then return nil, "too-many" end
    if not o.recipe then return nil, "no-recipe" end
    local t = now()
    local e = {
        id = Orders.newId(), src = "g", ver = Orders.ORDER_VERSION, cr = t, rc = o.recipe, it = o.item,
        sk = o.skill, q = math.max(1, math.floor(o.qty or 1)), cf = o.crafter or "*",
        m = Orders.encodeMats(o.mats), fq = o.feeQuoted, qt = o.quote, st = "o", sa = t,
    }
    Orders.priceFields(e, o)
    -- GF-035-E (contract §3): 不限定 = the string field xg on W (older
    -- versions keep it as an unknown key). Only an order to the whole guild:
    -- an order to a named member never leaves the guild.
    if o.scope == "x" and e.cf == "*" and Orders.xgOn() then e.xg = "1" end -- GF-044-A: services too
    if service then
        local dest = Orders.cleanDest(o.dest)
        if dest ~= "" then e.ds = dest end
    end
    list[#list + 1] = e
    local r = saveList("W", list)
    if not saved(r) then return nil, r == "full" and "full" or r end
    if e.xg then Orders.xgChanged() end
    return e.id
end

-- Customer actions: "cancel" (x), "deal" (d, how), "return" (r), "unsure" (p),
-- "got" (n more received), "paid", "lock" (crafter).
function Orders.customer(id, action, arg)
    if Orders.isTestId(id) then return Orders.testCustomer(id, action, arg) end
    if Orders.xgOwnEntry(id) then return Orders.xgCustomer(id, action, arg) end -- GF-035-E
    local list = myList("W")
    local e = findIn(list, id)
    if not e then
        -- GF-006-C: my web order (M) gets its W entry when I first act on it.
        local m = findIn(listOf(S().selfAuthor(), "M"), id)
        if not m or m.st == "x" then return false, "unknown" end
        e = ns.copy(m)
        list[#list + 1] = e
    end
    if e.st == "x" or e.st == "d" then return false, "closed" end
    local t = now()
    local okA, whyA = Orders.applyCustomer(e, action, arg, t)
    if not okA then return false, whyA end
    -- GF-FIX-E (review L-25): like crafter(): a list that did not fit was not saved.
    local r = saveList("W", list)
    if not saved(r) then return false, r == "full" and "full" or r end
    if e.xg == "1" and Orders.xgChanged then Orders.xgChanged() end -- GF-035-E: an order also outside the guild
    return true
end

-- The customer's action on one W entry e (pure; GF-035-E: the cross-guild
-- orders use the same one).
function Orders.applyCustomer(e, action, arg, t)
    if action == "cancel" then e.st, e.sa = "x", t
    elseif action == "deal" then e.st, e.sa, e.ch = "d", t, arg or "manual"
    elseif action == "return" then e.st, e.sa, e.rt = "r", t, t; e.gt = nil -- GF-030-B (R13-18): counted again
    elseif action == "unsure" then e.st, e.sa = "p", t
    elseif action == "got" then e.gt = (e.gt or 0) + (arg or 0)
    elseif action == "paid" then e.pd = "1"
    elseif action == "lock" then e.lk, e.lt = arg, t
    elseif action == "agree" or action == "disagree" then
        local ok, why = Orders.applyAnswer(e, arg, action == "agree", t)
        if not ok then return false, why end
    else return false, "action" end
    return true
end

---------------------------------------------------------------------------
-- GF-006-F 提出修改 (owner 2026-11-29: 「工匠發現內容有問題，要與下單者溝通，
-- 比如價格與材料」). The crafter proposes a new 下單價格 and how many of each
-- material the customer brings, with one short reason; the customer agrees
-- (the order takes the new content) or disagrees (it stays as it was; the
-- crafter then makes it as it is or drops it with 退單). One open proposal
-- per order; the crafter can withdraw it. Only new keys: 0.16.24 keeps them
-- as unknown text and shows nothing.
---------------------------------------------------------------------------

Orders.REASON_MAX = 45 -- bytes, about 15 Chinese characters (as the 黑箱 申領 note)
function Orders.cleanReason(s) return ns.cleanText(str(s), Orders.REASON_MAX) end

-- p = { price (copper), mats = { [itemID] = count }, reason }. Writes them on my J entry e.
function Orders.applyPropose(e, p, t)
    if type(p) ~= "table" then return false, "bad" end
    local price = tonumber(p.price)
    if not price or price < 0 then return false, "no-price" end
    local m = Orders.encodeMats(p.mats)
    -- A new proposal gets a new id (time), never one an answer already points at.
    local at = math.max(t, (e.xt or 0) + 1)
    e.xp, e.xm, e.xr, e.xt = math.floor(price), m ~= "" and m or "0", Orders.cleanReason(p.reason), at
    if e.xr == "" then e.xr = nil end
    -- A directed order I had not taken yet: proposing takes it (退單 gives it back).
    if e.st == nil then e.st, e.ac, e.sa = "a", t, t end
    return true
end
function Orders.applyWithdraw(e)
    e.xp, e.xm, e.xr, e.xt = nil, nil, nil, nil
end
-- On my W entry e: agree (the new price and materials) or disagree with proposal p (a view's).
function Orders.applyAnswer(e, p, yes, t)
    if type(p) ~= "table" or not p.at or p.status ~= "pending" then return false, "none" end
    if yes then
        local price = math.max(0, math.floor(tonumber(p.price) or 0))
        e.pr, e.fe = price, price
        e.m = Orders.encodeMats(p.mats)
        if e.m == "" then e.m = nil end
        e.xa, e.xd = p.at, nil
    else
        e.xd, e.xa = p.at, nil
    end
    e.xs = t
    return true
end

-- Can I (author me) propose a change on view v? The crafter of an open
-- order: one directed to me (taken or not yet) or a guild order I took.
function Orders.canPropose(v, me)
    if not (v and me) or v.state == "deal" or v.state == "cancel" then return false end
    if v.test then return v.state ~= "waiting" or v.crafter ~= nil end
    if v.customer == me then return false end
    return v.crafter == me
end
-- Is there a proposal waiting for my answer (I am the customer)?
function Orders.proposalFor(v, me)
    local p = v and v.proposal
    if not (p and p.status == "pending") then return nil end
    if v.state == "deal" or v.state == "cancel" then return nil end
    if v.customer ~= me and not v.test then return nil end
    return p
end

-- Crafter actions on order v (a view): "accept", "decline", "release",
-- "delivered" (how), "mailed", "gave" (n), "close" (R-6.5), "paid".
function Orders.crafter(v, action, arg)
    if v.test or Orders.isTestId(v.id) then return Orders.testCrafter(v, action, arg) end
    if v.xgAuthor then return Orders.xgCrafter(v, action, arg) end -- GF-035-E: an order from outside the guild
    -- Review 3-4 / R-6.6: nothing changes after the order closed.
    local current = Orders.get(v.id)
    -- GF-006-I: 已收款 still works after 成交 (paid later by mail or in person); never on a cancelled order.
    -- GF-019-B: 改回未付款 too (the crafter takes his 已收款 back).
    local payLater = (action == "paid" or action == "unpaid") and current and current.state == "deal"
    if current and (current.state == "deal" or current.state == "cancel") and not payLater then return false, "closed" end
    local list = myList("J")
    local e = findIn(list, v.id)
    local t = now()
    -- GF-019-B: only what I wrote (pd on my J) can be taken back.
    if action == "unpaid" and not (e and e.pd) then return false, "none" end
    if action ~= "gave" and action ~= "paid" and action ~= "unpaid" then Orders.part().unsure[v.id] = nil end
    if not e then
        e = { id = v.id, cu = v.customer }
        list[#list + 1] = e
    end
    local okA, whyA = Orders.applyCrafter(e, action, arg, current, t)
    if not okA then return false, whyA end
    local r = saveList("J", list)
    if not saved(r) then return false, r == "full" and "full" or r end
    return true
end

-- The crafter's action on one J entry e (pure; current = the order's view
-- now). GF-035-E: the cross-guild orders use the same one.
function Orders.applyCrafter(e, action, arg, current, t)
    if action == "accept" then e.st, e.ac, e.sa = "a", t, t
    elseif action == "decline" then e.st, e.sa = "n", t
    elseif action == "release" then e.st, e.sa = "b", t
    elseif action == "delivered" then e.st, e.sa, e.dt, e.ch = "d", t, t, arg or "manual"
    elseif action == "mailed" then e.st, e.sa, e.dt, e.ch = "m", t, t, "mail"
    elseif action == "gave" then
        -- GF-030-B (R13-18): the first hand-over after a 退回 starts the count again.
        local ra = current and current.returnedAt
        if ra and (arg or 0) > 0 and (e.gs or 0) < ra and not (e.dt and e.dt > ra) then e.gv, e.gs = 0, t end
        e.gv = math.max(0, (e.gv or 0) + (arg or 0)); if e.st == nil then e.st, e.ac, e.sa = "a", t, t end
    elseif action == "undeliver" then e.st, e.sa = "a", t; e.dt = nil
    elseif action == "close" then
        if not (e.dt and t - e.dt >= Orders.CRAFTER_CLOSE) then return false, "too-early" end
        e.st, e.sa = "c", t
    elseif action == "paid" then e.pd = "1"
    elseif action == "unpaid" then e.pd = nil -- GF-019-B 改回未付款 (no pd = 未付款, also for old clients)
    elseif action == "propose" then
        local ok, why = Orders.applyPropose(e, arg, t)
        if not ok then return false, why end
    elseif action == "withdraw" then
        if not e.xt then return false, "none" end
        Orders.applyWithdraw(e)
    else return false, "action" end
    return true
end

-- What the viewer may press (R-6.2). me: my author.
function Orders.buttons(v, me)
    if v.xg then return Orders.xgButtons(v, me) end -- GF-035-E
    local out = {}
    local function add(b) out[#out + 1] = b end
    -- GF-006-I: an order handed over and not paid yet: the crafter's 已收款, also after 成交.
    local payBtn = (v.state == "checking" or v.state == "deal") and Orders.payState(v) == "unpaid"
    if v.state == "deal" then
        if payBtn and (v.test or v.crafter == me) then add("paid") end
        return out
    end
    if v.state == "cancel" then return out end
    -- GF-UI-B: a test order (to myself): both sides' buttons in one row.
    if v.test then
        if Orders.proposalFor(v, me) then add("answer") end
        if v.state == "waiting" then add("accept"); add("cancel")
        elseif v.state == "making" then add("deliver"); add("cancel")
        elseif v.state == "checking" then add("deal"); add("return"); add("cancel") end
        if payBtn then add("paid") end
        if Orders.canPropose(v, me) then add("propose") end
        return out
    end
    local isCustomer, isCrafter = v.customer == me, v.crafter == me
    -- GF-006-F: 看修改 (the customer has a proposal to answer) first, 修改 (the crafter) last.
    if isCustomer and Orders.proposalFor(v, me) then add("answer") end
    if v.state == "waiting" then
        if isCustomer then add("cancel")
        elseif not v.guild and isCrafter then add("accept"); add("decline")
        elseif v.guild and not (v.declined and v.declined[me]) then add("accept") end
    elseif v.state == "making" then
        if isCustomer then add("deal"); add("cancel") end
        if isCrafter then add("deliver"); add("release") end
    elseif v.state == "checking" then
        if isCustomer then add("deal"); add("return"); add("cancel") end
        if isCrafter then
            add("release")
            if payBtn then add("paid") end -- GF-006-I
            if v.deliveredHow and now() - (v.since or 0) >= Orders.CRAFTER_CLOSE then add("close") end
        end
    end
    if Orders.canPropose(v, me) then add("propose") end
    return out
end

-- Press a button (from the orders page). Returns true on success.
function Orders.press(v, button)
    local me = S().selfAuthor()
    if button == "cancel" then return Orders.customer(v.id, "cancel")
    elseif button == "deal" then return Orders.customer(v.id, "deal", "manual")
    elseif button == "return" then return Orders.customer(v.id, "return")
    elseif button == "accept" then return Orders.crafter(v, "accept")
    elseif button == "decline" then return Orders.crafter(v, "decline")
    elseif button == "release" then return Orders.crafter(v, "release")
    elseif button == "deliver" then return Orders.crafter(v, "delivered", "manual")
    elseif button == "close" then return Orders.crafter(v, "close")
    elseif button == "paid" then return Orders.crafter(v, "paid") -- GF-006-I 已收款
    elseif button == "unpaid" then return Orders.crafter(v, "unpaid") -- GF-019-B 改回未付款
    elseif button == "xgwatch" then return Orders.xgWatch(v.xgAuthor) -- GF-035-E 等他上線時通知我
    end
    return false, me and "button" or "no-author"
end

---------------------------------------------------------------------------
-- Guild orders: lock the winner (R-5.3), prune closed rows (R-6.10)
---------------------------------------------------------------------------

-- GF-030-B (R13-1, owner D-029 (a)): a paid 成交 whose payment only my J
-- says (pd on my J, not the customer's W) is not dropped after the 7 days
-- while the customer's W still has the order: the customer may have been away
-- and would see it 待付款 for ever. It is cut to a short stub (what the
-- order's view needs: who, state, times, pd) and kept until the customer
-- moved it to history (the order is gone: dropped at once) or STUB_KEEP
-- after the close. ~70 bytes each; a full J drops the oldest closed first.
Orders.STUB_KEEP = 90 * 86400
local STUB_KEYS = { id = true, cu = true, st = true, sa = true, ac = true, dt = true, pd = true }
function Orders.stubOf(j)
    local s = {}
    for k in pairs(STUB_KEYS) do s[k] = j[k] end
    return s
end
local function isStub(j)
    for k in pairs(j) do if not STUB_KEYS[k] then return false end end
    return true
end
local function keepStub(v, j, t)
    return v.state == "deal" and j.pd == "1" and v.paidBy == "crafter"
        and t - (v.closedAt or 0) < Orders.STUB_KEEP
end

-- GF-030-B (R13-19): a guild order is locked only after the login catch-up
-- began (ns.ordersStarted) and the same crafter was seen on two maintenance
-- passes in a row (about a minute apart), so a J that was late does not lose
-- the order to a later accept. Session only.
local lockSeen = {}
function Orders.resetLockSeen() lockSeen = {} end

function Orders.maintain()
    local me = S().selfAuthor()
    if not me then return end
    Orders.cleanTest()
    local t = now()
    local views = Orders.all()
    -- GF-006-I: first what this client sees of the payments (paidAt counts below).
    for _, v in pairs(views) do if v.customer == me or v.crafter == me then Orders.trackPay(v, t) end end
    -- GF-006-K: my 成交紀錄 (before a 成交 moves to history below).
    if ns.Recommend then ns.Recommend.observe(views) end
    -- Customer: lock guild orders to the earliest crafter.
    local list = myList("W")
    local dirty = false
    local keep = {}
    local seenNow = {}
    for _, e in ipairs(list) do
        local v = views[e.id]
        -- GF-030-B (R13-13): never on a closed order; (R13-19) seen twice.
        if v and v.guild and v.crafter and e.lk ~= v.crafter and v.state ~= "waiting"
            and v.state ~= "deal" and v.state ~= "cancel" and ns.ordersStarted
            and not (e.xg == "1" and Orders.xgTakenOutside(e.id)) then -- GF-035-E: never lock it away from an outside crafter
            seenNow[e.id] = v.crafter
            if lockSeen[e.id] == v.crafter then
                e.lk, e.lt = v.crafter, t
                dirty = true
            end
        end
        if v and (v.state == "deal" or v.state == "cancel") and Orders.keepUntil(v) <= t then
            Orders.toHistory(v)
            dirty = true
        else
            keep[#keep + 1] = e
        end
    end
    lockSeen = seenNow
    if dirty then saveList("W", keep) end
    -- Crafter: drop jobs of closed orders after 7 days, and of orders gone for 30 days.
    local jobs = myList("J")
    local kept, changedJ = {}, false
    for _, j in ipairs(jobs) do
        local v = views[j.id]
        local old = v and (v.state == "deal" or v.state == "cancel") and Orders.keepUntil(v) <= t
        local gone = not v and t - (j.sa or t) >= 30 * Orders.DAY
        -- GF-030-B (R13-1): a stub has nothing else to wait for; the order gone = drop it now.
        -- (A stub was cut at least KEEP_CLOSED after its state time.)
        if not v and isStub(j) and j.pd == "1" and t - (j.sa or t) >= Orders.KEEP_CLOSED then gone = true end
        -- Review 7-6: a guild order someone else got is not my history.
        if old and v.crafter == me then Orders.toHistory(v) end
        if old and v.crafter == me and keepStub(v, j, t) then
            if not isStub(j) then kept[#kept + 1] = Orders.stubOf(j); changedJ = true
            else kept[#kept + 1] = j end
        elseif old or gone then changedJ = true else kept[#kept + 1] = j end
    end
    if changedJ then saveList("J", kept) end
    -- Review 1-7: forget reminders of orders that are gone; unsure marks after 10 minutes.
    -- GF-026-A: only this guild's part (another guild's orders are not in views).
    local o = Orders.part()
    views = Orders.all()
    for key in pairs(o.seen) do
        local id = key:match("^(.-)|")
        if not (id and (views[id] or Orders.xgKnows(id))) then o.seen[key] = nil end -- GF-035-E: xgKnows
    end
    for id, at in pairs(o.unsure) do
        if not views[id] or ns.now() - (at or 0) > 600 then o.unsure[id] = nil end
    end
    -- GF-006-I: what this client saw of the payments (gone orders are forgotten).
    for id in pairs(o.pay) do if not views[id] then o.pay[id] = nil end end
    -- Review 1-8: records of members no longer on the roster (every client drops them alike).
    if ns.Roster.current() then
        for _, a in ipairs(led:authors()) do
            if not S().memberFor(a) then
                for _, g in ipairs({ "O", "W", "J", "M" }) do led:drop(a, g) end
            end
        end
    end
    -- GF-014-05: the time reminders (逾期, 可結案) are seen here, on the existing
    -- once-a-minute maintenance (Init.lua), not on a timer of their own.
    Orders.notifySoon()
    if Orders.xgOn() then pcall(Orders.xgMaintain) end -- GF-035-E
end

-- Local data: GreenFangToolkitDB.orders (history, seen, trades, unsure).
-- GF-FIX-H: a damaged save (a list that is a string, ...) is checked once per
-- table: the broken entry is dropped, everything else stays.
local LOCAL_TABLES = { "history", "seen", "trades", "unsure", "reagents", "pay" } -- GF-006-I: pay
local checked = setmetatable({}, { __mode = "k" })
local function scrubLocal(o)
    for key, list in pairs(o.history) do
        if type(list) ~= "table" then
            o.history[key] = nil
        else
            for i = #list, 1, -1 do
                if type(list[i]) ~= "table" then table.remove(list, i) end
            end
        end
    end
    for id, at in pairs(o.unsure) do
        if type(at) ~= "number" then o.unsure[id] = nil end
    end
end
function Orders.local_()
    local db = ns.db
    if type(db.orders) ~= "table" then db.orders = {} end
    local o = db.orders
    for i = 1, #LOCAL_TABLES do
        local k = LOCAL_TABLES[i]
        if type(o[k]) ~= "table" then o[k] = {} end
    end
    -- Checked again only when one of the two tables was replaced.
    if checked[o.history] ~= o.unsure then
        scrubLocal(o)
        checked[o.history] = o.unsure
    end
    return o
end

-- GF-026-A (plan §2.3): seen / unsure / pay are keyed by order id and pruned
-- against the orders of the guild the character is in now, so each guild
-- keeps its own. The legacy guild (ns.Config.legacyGuild, the only guild
-- before GF-026) keeps them where they always were: the top level of
-- db.orders, so an older version still finds them. Any other guild gets
-- db.orders.byGuild[<Sync.guildKey>]. No guild: a table that is never saved.
local PART_TABLES = { "seen", "unsure", "pay" }
local noGuildPart
function Orders.part()
    local o = Orders.local_()
    local guild = ns.currentGuildName()
    if guild and guild == ns.Config.legacyGuild then
        -- GF-030-B (R13-28): the legacy guild of one realm (the first one this
        -- save saw it on); the same name on another realm gets its own part.
        local realm = ns.realm()
        if type(o.legacyRealm) ~= "string" or o.legacyRealm == "" then o.legacyRealm = realm end
        if realm == nil or realm == "" or o.legacyRealm == realm then return o end
    end
    local key = guild and ns.Sync.guildKey()
    if not key then
        noGuildPart = noGuildPart or { seen = {}, unsure = {}, pay = {} }
        return noGuildPart
    end
    if type(o.byGuild) ~= "table" then o.byGuild = {} end
    local p = o.byGuild[key]
    if type(p) ~= "table" then p = {}; o.byGuild[key] = p end
    for i = 1, #PART_TABLES do
        local k = PART_TABLES[i]
        if type(p[k]) ~= "table" then p[k] = {} end
    end
    return p
end

function Orders.toHistory(v)
    if v.test then return end -- GF-UI-B: test orders leave no history
    local o = Orders.local_()
    local key = ns.Data.player().guid or "?"
    o.history[key] = o.history[key] or {}
    local h = o.history[key]
    for _, x in ipairs(h) do if x.id == v.id then return end end
    table.insert(h, 1, { id = v.id, recipe = v.recipe, item = v.item, skill = v.skill, qty = v.qty,
        customer = v.customer, crafter = v.crafter, close = v.close, closedBy = v.closedBy,
        closeHow = v.closeHow, closedAt = v.closedAt, fee = v.fee, price = v.price, mats = Orders.encodeMats(v.mats) })
    while #h > Orders.HISTORY_MAX do table.remove(h) end
end

---------------------------------------------------------------------------
-- GF-006-I (owner 2026-12-02: 「工匠交付了 但沒有收到款怎辦? 因為目前COD有問題沒開放，
-- 會需要對方另外郵寄或當面交費用」): the payment of an order. No new key on
-- the wire: pd = "1" on the crafter's J (已收款, a trade or a mail with the
-- money) or on the customer's W (COD, as before) says it was paid.
--   payState: nil (free, cancelled), "unpaid", "paid"
--   待付款: 成交 and not paid (a price > 0): kept on the list, never moved to
--   history, until it is paid; then KEEP_CLOSED from when this client saw it paid.
-- 0.16.37 and older read the same pd and move a 成交 to history after 7 days
-- as before (they do not know 待付款).
---------------------------------------------------------------------------

function Orders.payState(v)
    if not v or v.state == "cancel" then return nil end
    if Orders.priceOf(v) <= 0 then return nil end
    return v.paid and "paid" or "unpaid"
end
function Orders.awaitingPay(v) return v ~= nil and v.state == "deal" and Orders.payState(v) == "unpaid" end
-- GF-019-B (owner 2026-12-02, D-022): the crafter's 未付款 / 已付款 words on
-- the row take a click. 未付款 = 已收款 (製作中 too: a trade or mailed gold
-- already marked a 製作中 order paid, only the button could not); 已付款 =
-- 改回未付款, only a pd the crafter wrote (his J; the customer's own pd is
-- not his). Returns "paid", "unpaid" or nil (the words are only words).
function Orders.payAction(v, me)
    local st = Orders.payState(v)
    if not st then return nil end
    if not (v.test or (me and v.crafter == me and v.customer ~= me)) then return nil end
    if st == "unpaid" then
        if v.state == "making" or v.state == "checking" or v.state == "deal" then return "paid" end
        return nil
    end
    if v.paidBy == "crafter" then return "unpaid" end
    return nil
end
-- GF-019-B: seen paid here, and the crafter's J is gone since (his 7 days after
-- the close; an old client's too): still paid for this client, not 待付款.
local function paidThenGone(v)
    local p = Orders.part().pay[v.id]
    return type(p) == "table" and (p.paidAt ~= nil or p.seen == true) and not v.hasJob
end
-- Handed over and not paid: since when (the delivery; else the 成交 or the state time).
function Orders.payDueSince(v)
    if Orders.payState(v) ~= "unpaid" then return nil end
    if v.state == "deal" then return v.deliveredAt or v.closedAt end
    if v.state == "checking" then return v.deliveredAt or v.since end
    return nil
end
-- Until when a closed order stays on the list (then history).
function Orders.keepUntil(v)
    if Orders.awaitingPay(v) and not paidThenGone(v) then return math.huge end
    local base = v.closedAt or 0
    local p = Orders.part().pay[v.id]
    if type(p) == "table" and p.paidAt and p.paidAt > base then base = p.paidAt end
    return base + Orders.KEEP_CLOSED
end
-- What this client saw: wait = it saw the order unpaid (with a price); paidAt
-- = when it then saw it paid. Orders already paid before this version (never
-- seen unpaid) get no paidAt and no 「已確認收款」 notice.
function Orders.trackPay(v, t)
    if not v or v.test then return end
    local st = Orders.payState(v)
    if not st then return end
    local pay = Orders.part().pay
    local p = pay[v.id]
    if st == "unpaid" then
        if type(p) ~= "table" then pay[v.id] = { wait = true }
        elseif (p.paidAt or p.seen) and v.hasJob then
            -- GF-019-B: it was paid here and is not any more: the crafter's
            -- 改回未付款 (backAt: the customer's notice, once).
            pay[v.id] = { wait = true, backAt = t or now(), cod = p.cod } -- GF-030-B: my COD mark stays
        end
    elseif type(p) ~= "table" then
        pay[v.id] = { seen = true } -- GF-019-B: paid when first seen (no 「確認收到」 notice, as before)
    elseif p.wait and not p.paidAt then
        p.paidAt = t or now()
    end
end

---------------------------------------------------------------------------
-- Reminders (R-6.8, R-6.9)
---------------------------------------------------------------------------

-- /gftk orders days <waiting> <making> <checking> (R-6.9: adjustable).
function Orders.setStaleDays(a, b, c)
    local s = ns.settings()
    if type(s.modules) ~= "table" then s.modules = {} end
    if type(s.modules.orders) ~= "table" then s.modules.orders = {} end
    local function d(x) x = tonumber(x); return x and x >= 1 and x <= 30 and math.floor(x) or nil end
    if not (d(a) and d(b) and d(c)) then return false end
    s.modules.orders.stale = { waiting = d(a), making = d(b), checking = d(c) }
    return true
end

function Orders.staleDays()
    local s = ns.settings().modules
    local mine = type(s) == "table" and type(s.orders) == "table" and s.orders.stale or nil
    local out = {}
    for k, d in pairs(Orders.STALE_DAYS) do out[k] = (type(mine) == "table" and ns.num(mine[k])) or d end
    out.unpaid = out.unpaid or Orders.UNPAID_DAYS -- GF-006-I
    return out
end

-- Does the viewer know this recipe (guild orders they could take)?
function Orders.canMake(v, guid)
    if not (v.recipe and v.skill) then return false end
    -- GF-041-A: a class service: the member's shared CS value says.
    local CS = ns.ClassServices
    if CS and CS.isSkill(v.skill) then return CS.canDo(guid, v.recipe) end
    local r = ns.Recipes and ns.Recipes.of(guid, v.skill)
    if not r then return false end
    for _, id in ipairs(r.ids) do if id == v.recipe then return true end end
    return false
end

-- Attention for one order: nil, or { key, decide = true/false, code }.
-- seen: { [key] = true } from Orders.part().seen.
function Orders.attention(v, me, myGuid, t, days)
    days = days or Orders.staleDays()
    local isCustomer, isCrafter = v.customer == me, v.crafter == me
    local function stale(kind)
        local d = (days[kind] or 1) * Orders.DAY
        local age = t - (v.since or t)
        if age < d then return nil end
        return math.floor(age / d)
    end
    -- GF-006-I: handed over, not paid for unpaid days (each period once, as stale).
    local function unpaid()
        if not (isCustomer or isCrafter) then return nil end
        local since = Orders.payDueSince(v)
        if not since then return nil end
        local d = (days.unpaid or Orders.STALE_DAYS.unpaid) * Orders.DAY
        if t - since < d then return nil end
        local n = math.floor((t - since) / d)
        return { key = v.id .. "|unpaid|" .. n, decide = false, code = "unpaid", red = true }
    end
    if v.state == "deal" then
        local u = unpaid()
        if u then return u end
    end
    if v.state == "deal" or v.state == "cancel" then
        local other = (isCustomer and v.closedBy == "crafter") or (isCrafter and v.closedBy == "customer")
        if other then return { key = v.id .. "|closed", decide = false, code = v.state } end
        return nil
    end
    if v.state == "waiting" then
        if isCustomer then
            -- Review 7-6 / R-6.9: a crafter dropped my guild order (it is open again).
            if v.guild and v.droppedAt then
                return { key = v.id .. "|dropped|" .. v.droppedAt, decide = false, code = "dropped" }
            end
            local n = stale("waiting")
            if n then return { key = v.id .. "|stale|" .. n, decide = false, code = "stale", red = true } end
            return nil
        end
        if not v.guild and v.crafter == nil then return nil end
        if not v.guild and v.crafter == me then return { key = v.id .. "|new", decide = true, code = "new" } end
        if v.guild and not (v.declined and v.declined[me]) and Orders.canMake(v, myGuid) then
            return { key = v.id .. "|new", decide = false, code = "new" }
        end
        return nil
    end
    -- GF-006-F: a proposal waiting for my answer; my proposal turned down.
    local p = v.proposal
    if p and isCustomer and p.status == "pending" then
        return { key = v.id .. "|proposal|" .. p.at, decide = true, code = "proposal" }
    end
    if p and isCrafter and p.status == "declined" then
        return { key = v.id .. "|declined|" .. p.at, decide = false, code = "declined" }
    end
    -- Review 7-4: a trade cut off after both accepted: the crafter decides too.
    if isCrafter and (v.state == "making" or v.state == "checking") then
        local at = Orders.part().unsure[v.id]
        if at and ns.now() - at <= 600 then return { key = v.id .. "|unsure", decide = true, code = "unsure" } end
    end
    if v.state == "making" then
        if isCrafter and v.returned then return { key = v.id .. "|returned|" .. (v.since or 0), decide = false, code = "returned" } end
        if isCrafter or isCustomer then
            local n = stale("making")
            if n then return { key = v.id .. "|stale|" .. n, decide = false, code = "stale", red = true } end
        end
        return nil
    end
    if v.state == "checking" then
        if isCustomer then
            local n = stale("checking")
            return { key = v.id .. "|check|" .. (n or 0), decide = true, code = v.uncertain and "unsure" or "check", red = n ~= nil }
        end
        if isCrafter and now() - (v.since or t) >= Orders.CRAFTER_CLOSE then
            return { key = v.id .. "|close", decide = true, code = "close" }
        end
        if isCrafter then return unpaid() end -- GF-006-I
    end
    return nil
end

---------------------------------------------------------------------------
-- GF-006-G (owner 2026-12-01 「可設定金額是否公開，並可以篩選是否看得到別人的
-- 單」): 看別人的單 (a check box on the page, off by default, remembered) adds
-- the orders between other members, to look at only: no buttons, no
-- reminders, no count. Closed ones stay as long as the customer keeps them
-- (KEEP_CLOSED, 7 days), as on my own list.
-- 公開金額 (pp): who sees the price of an order that is not public: the
-- customer, the named crafter, the crafter who took it, and on a guild order
-- every member who knows the recipe (they could take it). Everyone else sees
-- 「不公開」. The price is still in the order's data that every client keeps
-- and relays (the ledger is shared): this hides it on the screen only.
---------------------------------------------------------------------------

function Orders.priceVisible(v, me, myGuid)
    if not v then return false end
    if v.test or v.pricePublic then return true end
    if me and (v.customer == me or v.crafter == me) then return true end
    if v.guild and myGuid and Orders.canMake(v, myGuid) then return true end
    return false
end

-- Settings (account-wide, ns.db.settings.modules.orders): showOthers, pricePublic.
local function orderSettings()
    local s = ns.settings()
    if type(s.modules) ~= "table" then s.modules = {} end
    if type(s.modules.orders) ~= "table" then s.modules.orders = {} end
    return s.modules.orders
end
function Orders.showOthers() return orderSettings().showOthers == true end
function Orders.setShowOthers(on) orderSettings().showOthers = on and true or nil end
function Orders.pricePublicDefault() return orderSettings().pricePublic == true end
function Orders.setPricePublicDefault(on) orderSettings().pricePublic = on and true or nil end

-- Is an order between others still worth listing? Open ones, and closed ones
-- for KEEP_CLOSED after they closed (then they go, as mine go to history).
local function othersKeeps(v, t)
    if v.test then return false end
    if v.state == "deal" or v.state == "cancel" then return Orders.keepUntil(v) > t end -- GF-006-I: 待付款 stays
    return true
end

-- Rows the viewer sees, with attention; and the minimap count (unseen).
-- GF-006-G: withOthers -> a third list, the orders between other members
-- (attention always nil: never a reminder, never in a count).
function Orders.rowsFor(me, myGuid, withOthers)
    local t = now()
    local seen = Orders.part().seen
    local days = Orders.staleDays()
    local received, placed, others = {}, {}, {}
    for _, v in pairs(Orders.all()) do
        local list
        if v.customer == me then
            list = placed
        elseif v.crafter == me or (v.state == "waiting" and ((not v.guild and v.crafter == me)
            or (v.guild and Orders.canMake(v, myGuid) and not (v.declined and v.declined[me])))) then
            list = received
        elseif withOthers and othersKeeps(v, t) then
            others[#others + 1] = { view = v, other = true }
        end
        if list then
            local att = Orders.attention(v, me, myGuid, t, days)
            if att and not att.decide and seen[att.key] then att = nil end
            list[#list + 1] = { view = v, attention = att }
        end
    end
    local function order(x, y)
        local ax, ay = x.attention and 0 or 1, y.attention and 0 or 1
        if ax ~= ay then return ax < ay end
        local cx = (x.view.state == "deal" or x.view.state == "cancel") and 1 or 0
        local cy = (y.view.state == "deal" or y.view.state == "cancel") and 1 or 0
        if cx ~= cy then return cx < cy end
        if x.view.created ~= y.view.created then return x.view.created > y.view.created end
        return x.view.id < y.view.id
    end
    if Orders.xgOn() then Orders.xgAddRows(me, myGuid, t, seen, days, received, placed) end -- GF-035-E
    table.sort(received, order)
    table.sort(placed, order)
    if withOthers then table.sort(others, order) end
    return received, placed, others
end

function Orders.attentionCount()
    local me = S().selfAuthor()
    if not me then return 0 end
    local received, placed = Orders.rowsFor(me, ns.Data.player().guid)
    local n = 0
    for _, list in ipairs({ received, placed }) do
        for _, row in ipairs(list) do if row.attention then n = n + 1 end end
    end
    return n
end

-- Opening the page: "notify" reminders count as seen (R-6.8).
function Orders.markSeen()
    local me = S().selfAuthor()
    if not me then return end
    local seen = Orders.part().seen
    local received, placed = Orders.rowsFor(me, ns.Data.player().guid)
    for _, list in ipairs({ received, placed }) do
        for _, row in ipairs(list) do
            if row.attention and not row.attention.decide then seen[row.attention.key] = true end
        end
    end
end

---------------------------------------------------------------------------
-- Upload (savedvariables §crafting, upload-api v1.4 §3.10): the halves one
-- author wrote. character.self gets the uploader's own, member.share the
-- subject's. No names, no free text (no note, no ext from the game).
---------------------------------------------------------------------------

Orders.UPLOAD_ORDERS = 100
Orders.UPLOAD_SKILLS = 12
Orders.UPLOAD_RECIPES = 500
local CST = { o = "open", p = "review", r = "returned", d = "deal", x = "cancel" }
local SRC = { g = true, w = true, d = true }
local JST = { a = "accept", n = "decline", b = "drop", d = "delivered", m = "delivered", c = "delivered" }
local HOW = { trade = true, mail = true, manual = true }

local function validId(id) return type(id) == "string" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end
Orders.validUploadId = validId
local function guidOf(a) return a and S().guidOf(a) or nil end
local function num(n) return type(n) == "number" and n >= 0 and math.floor(n) or nil end

function Orders.wHalf(e, a, t)
    local h = {
        recordedAt = t, src = SRC[e.src] and e.src or "g", ver = e.ver or 1, created = num(e.cr),
        customer = guidOf(a), crafter = (e.cf == nil or e.cf == "*") and "*" or guidOf(e.cf),
        lock = e.lk and guidOf(e.lk) or nil, lockedAt = e.lk and num(e.lt) or nil,
        returnedAt = num(e.rt),
        recipe = num(e.rc), item = num(e.it),
        qty = math.max(1, num(e.q) or 1), fee = num(e.fe) or 0, feeQuoted = num(e.fq), quote = num(e.qt),
        price = num(e.pr), feeWithMats = (e.fq ~= nil and e.fm == 1) or nil,
        -- GF-006-F: the answer to a proposal (its proposedAt) and when.
        proposalAgreed = num(e.xa), proposalDeclined = num(e.xd), proposalAnsweredAt = num(e.xs),
        cst = CST[e.st or "o"] or "open", got = num(e.gt) or 0,
    }
    for id, n in pairs(Orders.decodeMats(e.m)) do
        h.mats = h.mats or {}
        h.mats[tostring(id)] = n
    end
    if e.st == "d" then
        h.close, h.closedBy, h.closedAt = "deal", "customer", num(e.sa)
        h.closeHow = HOW[e.ch] and e.ch or "manual"
    elseif e.st == "x" then
        h.close, h.closedBy, h.closeHow, h.closedAt = "cancel", "customer", "manual", num(e.sa)
    end
    return h
end

function Orders.jHalf(e, t, view)
    local h = { recordedAt = t, jst = JST[e.st or "a"] or "accept", gave = num(e.gv) or 0,
        acceptedAt = num(e.ac), deliveredAt = num(e.dt), statusAt = num(e.sa) }
    -- GF-006-F: an open proposal (no reason: no free text is uploaded).
    if num(e.xt) and num(e.xp) then
        h.proposal = { proposedAt = num(e.xt), price = num(e.xp) }
        for id, n in pairs(Orders.decodeMats(e.xm)) do
            h.proposal.mats = h.proposal.mats or {}
            h.proposal.mats[tostring(id)] = n
        end
    end
    if h.deliveredAt then
        h.deliveredHow = e.st == "m" and "mail" or (HOW[e.ch] and e.ch or "manual")
    end
    local directed = view ~= nil and not view.guild
    if e.st == "c" then
        h.close, h.closedBy, h.closeHow, h.closedAt = "deal", "crafter", "timeout", num(e.sa)
    elseif directed and (e.st == "n" or e.st == "b") then
        h.close, h.closedBy, h.closeHow, h.closedAt = "cancel", "crafter", "manual", num(e.sa)
    end
    return h
end

-- crafting = { services?, orders? } for author a, or nil when there is nothing.
function Orders.craftingFor(a)
    if not a then return nil end
    local out = {}
    local o = led:get(a, "O")
    if o then
        local sv = Orders.decodeServices(o.v)
        local value, skills = {}, 0
        local function slot(skill)
            local k = tostring(skill)
            if not value[k] then
                if skills >= Orders.UPLOAD_SKILLS then return nil end
                skills = skills + 1
                value[k] = { active = sv.active[skill] == true }
            end
            return value[k]
        end
        -- Over the caps the smallest IDs are kept (the same result every time).
        local ids = {}
        for id in pairs(sv.recipeFees) do ids[#ids + 1] = id end
        table.sort(ids)
        local skillOf = {}
        local list, seen = {}, {}
        local function addSkill(skill) if skill and not seen[skill] then seen[skill] = true; list[#list + 1] = skill end end
        for skill in pairs(sv.active) do addSkill(skill) end
        for skill in pairs(sv.fees) do addSkill(skill) end
        for _, id in ipairs(ids) do
            skillOf[id] = sv.recipeSkill[id] or (ns.Recipes and ns.Recipes.skillOfRecipe(id))
            addSkill(skillOf[id])
        end
        table.sort(list)
        for _, skill in ipairs(list) do
            local v = slot(skill)
            if v and sv.fees[skill] ~= nil then
                v.fee = sv.fees[skill]
                if sv.feeMats[skill] then v.feeWithMats = true end -- GF-006-F
            end
        end
        local perSkill = {}
        for _, id in ipairs(ids) do
            local skill = skillOf[id]
            local v = skill and value[tostring(skill)]
            if v and (perSkill[skill] or 0) < Orders.UPLOAD_RECIPES then
                v.recipes = v.recipes or {}
                v.recipes[tostring(id)] = sv.recipeFees[id]
                if sv.recipeMats[id] then -- GF-006-F: this recipe's fee includes the materials
                    v.recipesWithMats = v.recipesWithMats or {}
                    v.recipesWithMats[tostring(id)] = true
                end
                perSkill[skill] = (perSkill[skill] or 0) + 1
            end
        end
        if next(value) then out.services = { recordedAt = o.t, value = value } end
    end
    local orders, count, entries = {}, 0, {}
    local wrec, jrec = led:get(a, "W"), led:get(a, "J")
    for _, e in ipairs(wrec and Orders.decodeList(wrec.v) or {}) do
        -- GF-UI-B: a test order is never in the ledger; never uploaded either way.
        -- GF-031-B (R13-10): not an order whose id is someone else's.
        if validId(e.id) and not Orders.isTestId(e.id) and Orders.ownsId(a, e.id) then
            local closed = e.st == "d" or e.st == "x"
            entries[#entries + 1] = { id = e.id, w = e, closed = closed, at = closed and (e.sa or 0) or (e.cr or 0) }
        end
    end
    local views = Orders.all()
    for _, e in ipairs(jrec and Orders.decodeList(jrec.v) or {}) do
        -- Review 5-4: a job whose order is not known any more is not uploaded.
        if validId(e.id) and views[e.id] and not views[e.id].test then
            local v = views[e.id]
            local closed = v ~= nil and (v.state == "deal" or v.state == "cancel")
            entries[#entries + 1] = { id = e.id, j = e, view = v, closed = closed,
                at = closed and (v.closedAt or e.sa or 0) or ((v and v.created) or e.ac or e.sa or 0) }
        end
    end
    -- Over the cap (100 per author): oldest closed (closedAt) first, then oldest open (created).
    table.sort(entries, function(x, y)
        if x.closed ~= y.closed then return not x.closed end
        if x.at ~= y.at then return x.at > y.at end
        return x.id < y.id
    end)
    for _, it in ipairs(entries) do
        local slotted = orders[it.id]
        if not slotted and count < Orders.UPLOAD_ORDERS then
            slotted = {}
            orders[it.id] = slotted
            count = count + 1
        end
        if slotted then
            if it.w then slotted.w = Orders.wHalf(it.w, a, wrec.t) end
            if it.j then slotted.j = Orders.jHalf(it.j, jrec.t, it.view) end
        end
    end
    if count > 0 then out.orders = orders end
    if not out.services and not out.orders then return nil end
    return out
end

-- { cO = { t, h }, cW = ..., cJ = ... } of author a: member.share change detection.
function Orders.uploadState(a)
    local out = {}
    for _, g in ipairs({ "O", "W", "J" }) do
        local r = a and led:get(a, g)
        if r then out["c" .. g] = { t = r.t, h = r.h } end
    end
    return out
end

---------------------------------------------------------------------------
-- Reagent lists over GFTKO (R-8.5): R~recipe asks, S~recipe~output~yield~list answers.
---------------------------------------------------------------------------

-- GF-FIX-E (review L-25): nobody answered within ASK_AGAIN seconds -> may ask again.
Orders.ASK_AGAIN = 300
local asked, answering = {}, {}
function Orders.askReagents(recipe)
    if not recipe or (asked[recipe] and ns.now() - asked[recipe] < Orders.ASK_AGAIN) then return false end
    asked[recipe] = ns.now()
    return led:enqueue(led:msg("R", b36(recipe)), nil, true)
end

function Orders.onCustom(kind, fields, _, channel)
    if kind == "R" and channel == "GUILD" then
        local recipe = unb36(fields[1])
        local r = recipe and ns.Prices and ns.Prices.cachedReagents(recipe)
        if not r then return "no-reagents" end
        answering[recipe] = true
        ns.after(S().rand(1, 5), function()
            if not answering[recipe] then return end
            answering[recipe] = nil
            led:enqueue(led:msg("S", b36(recipe), ns.Prices.encodeReagents(r)), nil, true)
        end)
        return "ok"
    elseif kind == "S" and channel == "GUILD" then
        local recipe = unb36(fields[1])
        if not recipe then return "malformed" end
        answering[recipe] = nil -- someone answered
        local r = ns.Prices and ns.Prices.decodeReagents(fields[2])
        if r and asked[recipe] and not ns.Prices.cachedReagents(recipe) then
            ns.Prices.storeReagents(recipe, r, "guild")
            -- GF-006-D: an open order window waiting for this list fills its materials now.
            if ns.OrdersUI and ns.OrdersUI.reagentsArrived then ns.OrdersUI.reagentsArrived(recipe) end
        end
        return "ok"
    end
    return "unknown-type"
end

---------------------------------------------------------------------------
-- GF-UI-B: the order test mode (owner: one player tests the whole flow and
-- every screen alone). 同步與診斷 → 測試 turns it on. While it is on, an
-- order to myself can be placed; the same row then has both sides' buttons
-- (接單, 已交付, 成交 / 退回, 取消). Test orders live only in
-- GreenFangToolkitDB.orders.test on this computer: they are never written
-- to the GFTKO ledger, so they are never sent over guild addon messages and
-- never uploaded (character.self / member.share read the ledger only).
-- Turning the mode off deletes them. Ids start with "t".
---------------------------------------------------------------------------

Orders.testVersion = 0
local function testStore()
    local o = Orders.local_()
    if type(o.test) ~= "table" then o.test = {} end
    local t = o.test
    if type(t.W) ~= "table" then t.W = {} end
    if type(t.J) ~= "table" then t.J = {} end
    return t
end
local function testChanged()
    Orders.testVersion = Orders.testVersion + 1
    cache.version = -1
    if Orders.onChanged then Orders.onChanged() end
end

function Orders.isTestId(id) return type(id) == "string" and id:sub(1, 1) == "t" end
function Orders.testOn()
    local db = ns.db
    return type(db) == "table" and type(db.orders) == "table" and db.orders.testMode == true
end
function Orders.testCount()
    local db = ns.db
    local t = type(db) == "table" and type(db.orders) == "table" and db.orders.test
    return type(t) == "table" and type(t.W) == "table" and #t.W or 0
end

-- Off: every test order (and its reminders and unsure marks) is deleted.
function Orders.setTestMode(on)
    local o = Orders.local_()
    o.testMode = on and true or nil
    if not on then
        o.test = nil
        local part = Orders.part() -- GF-026-A
        for key in pairs(part.seen) do if Orders.isTestId(key) then part.seen[key] = nil end end
        for id in pairs(part.unsure) do if Orders.isTestId(id) then part.unsure[id] = nil end end
    end
    testChanged()
    return Orders.testOn()
end

-- Test orders left from a session that ended with the mode off are dropped at login.
function Orders.cleanTest()
    local db = ns.db
    if type(db) == "table" and type(db.orders) == "table" and db.orders.testMode ~= true and db.orders.test ~= nil then
        db.orders.test = nil
        testChanged()
    end
end

local testSeq = 0
function Orders.placeTest(o)
    if not Orders.testOn() then return nil, "self" end
    if not o.recipe then return nil, "no-recipe" end
    local t = now()
    local store = testStore()
    local ids = {}
    for _, e in ipairs(store.W) do ids[e.id] = true end
    local id
    repeat
        testSeq = testSeq + 1
        id = "t" .. b36(S().serverNow()) .. "." .. b36(testSeq)
    until not ids[id]
    local e = {
        id = id, src = "g", ver = Orders.ORDER_VERSION, cr = t, rc = o.recipe, it = o.item,
        sk = o.skill, q = math.max(1, math.floor(o.qty or 1)), cf = S().selfAuthor(),
        m = Orders.encodeMats(o.mats), fq = o.feeQuoted, qt = o.quote, st = "o", sa = t,
    }
    Orders.priceFields(e, o)
    store.W[#store.W + 1] = e
    testChanged()
    return id
end

function Orders.testCustomer(id, action, arg)
    if not Orders.testOn() then return false, "unknown" end
    local e = findIn(testStore().W, id)
    if not e then return false, "unknown" end
    if e.st == "x" or e.st == "d" then return false, "closed" end
    local t = now()
    if action == "cancel" then e.st, e.sa = "x", t
    elseif action == "deal" then e.st, e.sa, e.ch = "d", t, arg or "manual"
    elseif action == "return" then e.st, e.sa, e.rt = "r", t, t
    elseif action == "unsure" then e.st, e.sa = "p", t
    elseif action == "got" then e.gt = (e.gt or 0) + (arg or 0)
    elseif action == "paid" then e.pd = "1"
    elseif action == "agree" or action == "disagree" then
        local ok, why = Orders.applyAnswer(e, arg, action == "agree", t)
        if not ok then return false, why end
    else return false, "action" end
    testChanged()
    return true
end

function Orders.testCrafter(v, action, arg)
    if not Orders.testOn() then return false, "unknown" end
    local current = Orders.get(v.id)
    if not current then return false, "unknown" end
    local payLater = (action == "paid" or action == "unpaid") and current.state == "deal" -- GF-006-I, GF-019-B
    if (current.state == "deal" or current.state == "cancel") and not payLater then return false, "closed" end
    local list = testStore().J
    local e = findIn(list, v.id)
    local t = now()
    if action == "unpaid" and not (e and e.pd) then return false, "none" end -- GF-019-B
    if not e then
        e = { id = v.id, cu = v.customer }
        list[#list + 1] = e
    end
    if action == "accept" then e.st, e.ac, e.sa = "a", t, t
    elseif action == "decline" then e.st, e.sa = "n", t
    elseif action == "release" then e.st, e.sa = "b", t
    elseif action == "delivered" then e.st, e.sa, e.dt, e.ch = "d", t, t, arg or "manual"
    elseif action == "mailed" then e.st, e.sa, e.dt, e.ch = "m", t, t, "mail"
    elseif action == "gave" then e.gv = math.max(0, (e.gv or 0) + (arg or 0)); if e.st == nil then e.st, e.ac, e.sa = "a", t, t end
    elseif action == "undeliver" then e.st, e.sa = "a", t; e.dt = nil
    elseif action == "paid" then e.pd = "1"
    elseif action == "unpaid" then e.pd = nil -- GF-019-B
    elseif action == "propose" then
        local ok, why = Orders.applyPropose(e, arg, t)
        if not ok then return false, why end
    elseif action == "withdraw" then
        if not e.xt then return false, "none" end
        Orders.applyWithdraw(e)
    else return false, "action" end
    testChanged()
    return true
end

-- The test orders as views (marked test = true), into views.
function Orders.addTestViews(views)
    if not Orders.testOn() then return end
    local me = S().selfAuthor()
    if not me then return end
    local store = testStore()
    local jobs = {}
    for _, j in ipairs(store.J) do jobs[j.id] = { [me] = j } end
    for _, w in ipairs(store.W) do
        local v = Orders.view(w, jobs[w.id], me)
        v.test = true
        views[w.id] = v
    end
end

---------------------------------------------------------------------------
-- GF-UI-C (owner: 「測試取消的單要能清掉」): 同步與診斷 → 清除紀錄. Deletes
-- my own closed orders (成交 / 取消): my W entries of closed orders, my J
-- entries of closed orders, the closed test orders, and this character's
-- order history. Open orders and other members' halves are never touched.
-- Returns { w, j, test, history } counts.
---------------------------------------------------------------------------

function Orders.closedCounts()
    local views = Orders.all()
    local me = S().selfAuthor()
    local n = { w = 0, j = 0, test = 0, history = 0 }
    local function closed(v) return v and (v.state == "deal" or v.state == "cancel") end
    if me then
        for _, e in ipairs(listOf(me, "W")) do if e.st == "x" or e.st == "d" or closed(views[e.id]) then n.w = n.w + 1 end end
        for _, j in ipairs(listOf(me, "J")) do if closed(views[j.id]) then n.j = n.j + 1 end end
    end
    local db = ns.db
    local t = type(db) == "table" and type(db.orders) == "table" and db.orders.test
    for _, e in ipairs(type(t) == "table" and type(t.W) == "table" and t.W or {}) do
        if e.st == "x" or e.st == "d" or closed(views[e.id]) then n.test = n.test + 1 end
    end
    local key = ns.Data.player().guid or "?"
    local h = Orders.local_().history[key]
    n.history = type(h) == "table" and #h or 0
    n.total = n.w + n.j + n.test + n.history
    return n
end

function Orders.clearClosed()
    local views = Orders.all()
    local me = S().selfAuthor()
    local n = Orders.closedCounts()
    local function closed(v) return v and (v.state == "deal" or v.state == "cancel") end
    if me then
        local keepW, keepJ = {}, {}
        for _, e in ipairs(listOf(me, "W")) do
            if not (e.st == "x" or e.st == "d" or closed(views[e.id])) then keepW[#keepW + 1] = e end
        end
        for _, j in ipairs(listOf(me, "J")) do
            if not closed(views[j.id]) then keepJ[#keepJ + 1] = j end
        end
        if n.w > 0 then led:put("W", Orders.encodeList(keepW)) end
        if n.j > 0 then led:put("J", Orders.encodeList(keepJ)) end
    end
    local db = ns.db
    local t = type(db) == "table" and type(db.orders) == "table" and db.orders.test
    if type(t) == "table" then
        local keepT, gone = {}, {}
        for _, e in ipairs(type(t.W) == "table" and t.W or {}) do
            if e.st == "x" or e.st == "d" or closed(views[e.id]) then gone[e.id] = true else keepT[#keepT + 1] = e end
        end
        local keepTJ = {}
        for _, j in ipairs(type(t.J) == "table" and t.J or {}) do if not gone[j.id] then keepTJ[#keepTJ + 1] = j end end
        t.W, t.J = keepT, keepTJ
        if next(gone) then
            Orders.testVersion = Orders.testVersion + 1
            cache.version = -1
        end
    end
    local key = ns.Data.player().guid or "?"
    Orders.local_().history[key] = nil
    -- Reminders of what is gone (GF-026-A: this guild's part only).
    local o = Orders.part()
    views = Orders.all()
    for k in pairs(o.seen) do
        local id = k:match("^(.-)|")
        if not (id and views[id]) then o.seen[k] = nil end
    end
    if Orders.onChanged then Orders.onChanged() end
    return n
end

function Orders.resetSession()
    asked, answering, cache, svCache, activeCache = {}, {}, { version = -1 }, {}, { version = -1 }
    Orders.resetLockSeen() -- GF-030-B (R13-19)
    led:resetSession()
end

---------------------------------------------------------------------------
-- GF-014-04: 業務通知 for what others did to my orders (Notify.lua). Two
-- kinds, one switch each: order_new (someone ordered from me by name, the
-- website too) and order_status (the other side took, delivered, dropped,
-- returned, closed or cancelled it). One event = one fact with its own time
-- ("<id>|making|<since>"), announced once ever (Notify.once): a relay, a
-- resend or the replay after /reload says nothing again. What I did myself
-- (my own side of the order, test orders) is never announced. In combat the
-- scan waits for the end of combat (Notify.onAfterCombat). The scan reads the
-- cached views (Orders.all) once per ledger change, on the next frame.
---------------------------------------------------------------------------

Orders.NOTIFY_TEXT = {
    new = "%s 指定你做 %s",
    taken = "%s 接了你的委託 %s",
    delivered = "%s 交貨了 %s，請確認收貨",
    dropped = "%s放棄了你的委託 %s，已回到等接單",
    ["cancel-crafter"] = "%s 取消了你的委託 %s",
    ["deal-crafter"] = "%s 交貨已滿期，委託 %s 自動成交",
    returned = "%s 退回了 %s，請再交一次",
    ["deal-customer"] = "%s 確認成交 %s",
    ["cancel-customer"] = "%s 取消了委託 %s",
    ["cancel-web"] = "%s 在網站取消了委託 %s",
    -- GF-014-05
    guild = "%s 發了你會做的公會委託 %s",
    ["stale-waiting"] = "你的委託 %s 已經 %d 天沒有人接單",
    ["stale-making"] = "委託 %s 製作中已超過 %d 天",
    -- GF-006-F
    proposal = "%s 想修改委託 %s（價格或材料），請到委託清單回覆",
    ["proposal-yes"] = "%s 同意了你對委託 %s 的修改",
    ["proposal-no"] = "%s 不同意你對委託 %s 的修改：照原內容做，或退單",
    close = "委託 %s 交貨已滿 14 天，可以結案",
    -- GF-006-I
    ["unpaid-customer"] = "你還沒付款給 %s：委託 %s",
    ["unpaid-crafter"] = "%s 還沒付款：委託 %s",
    paid = "%s 確認收到委託 %s 的款項",
    ["unpaid-back"] = "%s 把委託 %s 改回未付款", -- GF-019-B
    ["mail-pay"] = "%s 寄來的金幣對不上哪一張單（例如 %s）：請到委託清單按「已收款」",
    ["trade-pay"] = "%s 交易給的金幣對不上哪一張單（例如 %s）：請到委託清單按「已收款」", -- GF-030-B (R13-15)
}
-- GF-014-05: texts without a person (item name, days).
Orders.NOTIFY_NO_NAME = { ["stale-waiting"] = true, ["stale-making"] = true, close = true }
Orders.notifyStats = { scans = 0, events = 0, pushed = 0, waited = 0 }

local function N() return ns.Notify end

-- The events of one order for me: { { module, key, code, at, who, n } }.
-- GF-014-05: myGuid / t / days add the reminders of Orders.attention: a
-- guild order I can make (order_guild), stale (order_remind, each period
-- once, like the ❗) and the crafter's 14-day close (order_remind).
function Orders.notifyEvents(v, me, myGuid, t, days)
    local out = {}
    if not (v and me) or v.test or Orders.isTestId(v.id) then return out end
    local isCustomer, isCrafter = v.customer == me, v.crafter == me
    local function add(module, kind, code, at, who, n)
        out[#out + 1] = { module = module, key = v.id .. "|" .. kind .. "|" .. tostring(at or 0), code = code, at = at, who = who, n = n }
    end
    -- GF-014-05 order_guild: someone else's open guild order I know the recipe of.
    if not isCustomer and v.state == "waiting" and v.guild and myGuid and v.customer
        and not (v.declined and v.declined[me]) and Orders.canMake(v, myGuid) then
        add("order_guild", "guild", "guild", v.created, v.customer)
    end
    if isCustomer == isCrafter then return out end -- not mine, or my own order to myself
    -- GF-014-05 order_remind (time only; t / days as in Orders.attention).
    if t then
        days = days or Orders.staleDays()
        local function stale(kind)
            local d = (days[kind] or 1) * Orders.DAY
            local since = v.since or t
            local n = t - since >= d and math.floor((t - since) / d) or nil
            if n then add("order_remind", "stale|" .. kind .. "|" .. n, "stale-" .. kind, since + n * d, nil, n * (days[kind] or 1)) end
        end
        if v.state == "waiting" and isCustomer and not (v.guild and v.droppedAt) then stale("waiting") end
        if v.state == "making" and not (isCrafter and v.returned) then stale("making") end
        if v.state == "checking" and isCrafter and t - (v.since or t) >= Orders.CRAFTER_CLOSE then
            add("order_remind", "close", "close", (v.since or t) + Orders.CRAFTER_CLOSE)
        end
        -- GF-006-I: not paid for unpaid days after the hand-over: both sides, each period once.
        local since = Orders.payDueSince(v)
        if since then
            local d = (days.unpaid or Orders.STALE_DAYS.unpaid) * Orders.DAY
            if t - since >= d then
                local n = math.floor((t - since) / d)
                add("order_remind", "unpaid|" .. n, isCustomer and "unpaid-customer" or "unpaid-crafter", since + n * d,
                    isCustomer and v.crafter or v.customer)
            end
        end
    end
    -- GF-006-I: the crafter confirmed the money (once, when this client saw it go from unpaid to paid).
    if isCustomer and v.paidBy == "crafter" then
        local p = Orders.part().pay[v.id]
        if type(p) == "table" and p.paidAt then add("order_status", "paid", "paid", p.paidAt, v.crafter) end
    end
    -- GF-019-B: the crafter took his 已收款 back (once each time this client saw it go back).
    if isCustomer and Orders.payState(v) == "unpaid" then
        local p = Orders.part().pay[v.id]
        if type(p) == "table" and p.backAt then add("order_status", "unpaidback", "unpaid-back", p.backAt, v.crafter) end
    end
    local closed = v.state == "deal" or v.state == "cancel"
    -- GF-006-F: 提出修改 and its answer (also when it arrives after a login).
    local p = v.proposal
    if p and not closed then
        if isCustomer and p.status == "pending" then add("order_status", "proposal|" .. p.at, "proposal", p.at, v.crafter) end
        if isCrafter and p.status ~= "pending" and p.answeredAt then
            add("order_status", "answer|" .. p.at, p.status == "accepted" and "proposal-yes" or "proposal-no", p.answeredAt, v.customer)
        end
    end
    if isCrafter then
        if v.state == "waiting" and not v.guild then add("order_new", "new", "new", v.created, v.customer) end
        if v.state == "making" and v.returned then add("order_status", "returned", "returned", v.since, v.customer) end
        if closed and (v.closedBy == "customer" or v.closedBy == "web") then
            add("order_status", "close", v.state .. "-" .. v.closedBy, v.since, v.customer)
        end
    else
        if v.state == "making" and not v.returned and v.crafter then add("order_status", "making", "taken", v.since, v.crafter) end
        if v.state == "checking" and not v.uncertain and v.crafter then add("order_status", "checking", "delivered", v.since, v.crafter) end
        if v.state == "waiting" and v.guild and v.droppedAt then
            add("order_status", "dropped", "dropped", v.droppedAt, nil)
        end
        if closed and v.closedBy == "crafter" then add("order_status", "close", v.state .. "-crafter", v.since, v.crafter) end
    end
    return out
end

local function nameOf(a, code)
    if code == "dropped" then return "接單的工匠" end
    local m = a and S().memberFor(a)
    return m and ns.shortName(m.name) or "有人"
end
function Orders.notifyItemName(v)
    -- GF-042-A: a class service by its own name (法師解讀 and the portals have
    -- no item), 「召喚儀式（到 X）」 with 要召到哪.
    local CS = ns.ClassServices
    if CS and CS.isService(v.recipe) and (CS.get(v.recipe).item == nil) then
        local name = CS.name(v.recipe)
        if v.dest then name = name .. "（到 " .. v.dest .. "）" end
        return name
    end
    local name = v.item and ns.itemInfo(v.item)
    if type(name) ~= "string" or name == "" then name = v.item and ("物品 #" .. tostring(v.item)) or "委託" end
    if (v.qty or 1) > 1 then name = name .. " x" .. v.qty end
    return name
end
function Orders.notifyText(v, ev)
    local fmt = Orders.NOTIFY_TEXT[ev.code] or "%s 更新了委託 %s"
    if Orders.NOTIFY_NO_NAME[ev.code] then return string.format(fmt, Orders.notifyItemName(v), ev.n or 0) end
    return string.format(fmt, nameOf(ev.who, ev.code), Orders.notifyItemName(v))
end
-- GF-014-05: the notice an event merges into (one per order and kind).
local NOTIFY_KEY = { order_new = "new|", order_guild = "guild|", order_remind = "remind|" }

function Orders.notifyScan()
    local Nt = N()
    if not Nt then return 0 end
    if ns.inCombat() then Orders.notifyStats.waited = Orders.notifyStats.waited + 1; Orders.notifyPending = true; return 0 end
    Orders.notifyPending = false
    local me = S().selfAuthor()
    if not me or ns.guildState() ~= "guild" then return 0 end
    Orders.notifyStats.scans = Orders.notifyStats.scans + 1
    local views, pushed = Orders.all(), 0
    local myGuid, t, days = ns.Data.player().guid, now(), Orders.staleDays()
    for _, v in pairs(views) do
        if v.customer == me or v.crafter == me then Orders.trackPay(v, t) end -- GF-006-I
        for _, ev in ipairs(Orders.notifyEvents(v, me, myGuid, t, days)) do
            if Nt.once(ev.module, ev.key, ev.at) then
                Orders.notifyStats.events = Orders.notifyStats.events + 1
                if Nt.fresh(ev.module, ev.at) then
                    local r = Nt.push({ module = ev.module, key = (NOTIFY_KEY[ev.module] or "order|") .. v.id,
                        text = Orders.notifyText(v, ev), target = { page = "orders", id = v.id }, overflow = true })
                    if r == "stored" or r == "merged" or r == "quiet" or r == "queued" then pushed = pushed + 1 end
                end
            end
        end
    end
    Orders.notifyStats.pushed = Orders.notifyStats.pushed + pushed
    -- Events of orders that left the ledger are forgotten (their keys start with the id).
    for _, module in ipairs({ "order_new", "order_status", "order_guild", "order_remind" }) do
        Nt.forget(module, function(k) local id = k:match("^(.-)|"); return id ~= nil and (views[id] ~= nil or Orders.xgKnows(id)) end)
    end
    return pushed
end
function Orders.notifySoon() ns.coalesce("orders-notify", 0, Orders.notifyScan) end
-- Notify.lua loads after this file: it takes ns.notifyHooks over at its load.
ns.notifyHooks = ns.notifyHooks or {}
table.insert(ns.notifyHooks, function() if Orders.notifyPending then Orders.notifyScan() end end)

---------------------------------------------------------------------------
-- GF-035-E 跨公會委託與指定工匠 (contract docs/contracts/cross-guild.md v0.2:
-- §6.3, §3 xg, §4 O / J, §8 轉述, §11, §14). Built on the X0 core
-- (CrossGuild.lua, docs/research/GF-035-A_x0-notes.md §2).
--
-- Nothing here runs while the cross-guild switch is off (XG.active()): no
-- rows, no snapshot, no prompt; the guild's orders are as in 0.16.53.
--
--   O (snapshot, channel): my 不限定 orders, newest first, at most 5 for
--     strangers (the core cuts): a guild order marked xg = "1" on my W, and
--     my orders kept in db.xg.own.O (to a named crafter outside the guild,
--     or every order when I have no guild). Fields (contract §6.3): id, cr,
--     rc, it, sk, q, pr (only 公開金額), m (who brings which material), cf
--     (the named outside crafter's key), st / sa / rt / gt (the customer's
--     half of the state), tk / ts (who has it, which of his J I hold). Never:
--     payment records, notes, web text, quotes, orders named to a member.
--   J (@customer, channel): an outside crafter's half of one order:
--     <order id> ~ <J entry (Orders.encodeEntry, without cu and xr)> ~ <version>.
--     Kept by the customer in db.xg.got.J[crafter].items[order id].
--   Both halves are merged with Orders.view (the same pure function as the
--   guild's W / J); the buttons, undo and history are the guild's ones.
--
-- Stores (db.xg, the core keeps their limits): own.O = my outside orders
-- { [id] = W entry (+ local pa = waiting since, dl = delivered at) };
-- own.J = my J halves of outside orders { ["<customer key>|<id>"] =
-- { j = J entry, cu = customer key, at, jv = version sent, sent = time } };
-- pend = { [id] = { at, to = crafter key } } named orders not delivered yet.
---------------------------------------------------------------------------

local function XGc() return ns.CrossGuild end
function Orders.xgOn()
    local XG = XGc()
    return XG ~= nil and XG.active() == true
end
Orders.XG_PEND = 5 * 86400       -- contract §6.3: a named order not delivered in 5 days is void
Orders.XG_J_KEEP = 30 * 86400    -- an outside J half kept since its last word (the order's end drops it sooner)
Orders.XG_RESEND = 60            -- an unanswered J goes again when the customer is heard, this far apart
Orders.XG_ACCEPT_SLACK = 600     -- a first accept cannot be dated earlier than its arrival minus this
Orders.xgVersion = 0
local xgMem = { watch = {}, knows = {}, jver = 0, dealt = {}, setupFor = nil, loop = 0 }
function Orders.xgMemory() return xgMem end

local function xgBump()
    Orders.xgVersion = Orders.xgVersion + 1
    if Orders.onChanged then pcall(Orders.onChanged) end
    ns.coalesce("orders-xg-notify", 0, function() Orders.xgNotifyScan() end)
end
Orders.xgBump = xgBump

function Orders.xgChanged()
    local XG = XGc()
    if not (XG and Orders.xgOn()) then return false end
    XG.changed("O")
    xgBump()
    return true
end

-- Who I am as a customer on my own rows: my guild author, else my cross-guild key.
function Orders.xgMe()
    local me = S().selfAuthor()
    if me then return me end
    local XG = XGc()
    if XG and Orders.xgOn() then return XG.myKey() end
    return nil
end
function Orders.xgMyKey()
    local XG = XGc()
    return XG and XG.myKey() or nil
end

local function xgStore()
    local XG = XGc()
    return XG and XG.store(false) or nil
end
local function ownO()
    local x = xgStore()
    return x and type(x.own) == "table" and type(x.own.O) == "table" and x.own.O or nil
end
local function ownJ()
    local x = xgStore()
    return x and type(x.own) == "table" and type(x.own.J) == "table" and x.own.J or nil
end
function Orders.xgOwnEntry(id)
    local o = ownO()
    local e = o and o[id]
    return type(e) == "table" and e or nil
end

---------------------------------------------------------------------------
-- The O item (contract §6.3; X0 notes §2.1: XG.esc on every value)
---------------------------------------------------------------------------

Orders.XG_ITEM_KEYS = { "id", "cr", "rc", "it", "sk", "q", "pr", "m", "cf", "st", "sa", "rt", "gt", "tk", "ts",
    "ds" } -- GF-044-A: 要召到哪 of a service order (older versions keep it as an unknown key)
local ITEM_NUM = { cr = true, rc = true, it = true, sk = true, q = true, pr = true, sa = true, rt = true, gt = true, ts = true }
local ITEM_ST = { o = true, x = true, d = true, r = true, p = true }

function Orders.xgEncodeItem(f)
    local XG = XGc()
    local out = {}
    for _, k in ipairs(Orders.XG_ITEM_KEYS) do
        local v = f[k]
        if v ~= nil and v ~= "" then
            if ITEM_NUM[k] then
                if type(v) == "number" and v >= 0 then out[#out + 1] = k .. "=" .. b36(math.floor(v)) end
            else
                out[#out + 1] = k .. "=" .. XG.esc(v)
            end
        end
    end
    return table.concat(out, ";")
end

function Orders.xgDecodeItem(s)
    local XG = XGc()
    local f = {}
    for _, part in ipairs(XG.split(str(s), ";")) do
        local k, v = part:match("^(%w+)=(.*)$")
        if k then
            if ITEM_NUM[k] then
                local n = unb36(v)
                if n == nil then return nil end
                f[k] = n
            else
                f[k] = XG.unesc(v)
            end
        end
    end
    return f
end

-- The newest J half each outside crafter sent for each of my orders:
-- { [order id] = { [crafter key] = J entry } }.
local function outsideJobs()
    local x = xgStore()
    local by = {}
    local got = x and x.got and x.got.J
    if type(got) ~= "table" then return by end
    local t = ns.now()
    for crafter, e in pairs(got) do
        for id, it in pairs(type(e) == "table" and type(e.items) == "table" and e.items or {}) do
            if type(it) == "table" and type(it.r) == "table" and (it.k or 0) > t then
                by[id] = by[id] or {}
                by[id][crafter] = it.r
            end
        end
    end
    return by
end
Orders.xgOutsideJobs = outsideJobs

-- An xg view carries: xg = true; xgCustomerKey / xgCrafterKey (the
-- cross-guild keys of both sides, for X5's 評分); xgAuthor (the customer's
-- key on an order from outside: I am its crafter or could be); xgRelayed /
-- xgBy (轉述); xgTo / xgPending (my order to a named outside crafter).
local function isOutside(a) return a ~= nil and a ~= "*" and S().memberFor(a) == nil end

-- My orders that reach outside the guild: { [id] = view }.
function Orders.xgPlacedViews()
    local out = {}
    if not Orders.xgOn() then return out end
    local XG = XGc()
    local myKey = XG.myKey()
    local me = Orders.xgMe()
    local outside = outsideJobs()
    local x = xgStore()
    local pend = x and x.pend or {}
    for id, e in pairs(ownO() or {}) do
        if type(e) == "table" then
            local ext = outside[id] or {}
            local jobs = {}
            if e.cf and e.cf ~= "*" then jobs[e.cf] = ext[e.cf] else for a, j in pairs(ext) do jobs[a] = j end end
            local v = Orders.view(e, jobs, me)
            v.xg, v.xgOwn = true, true
            v.xgTo = (e.cf and e.cf ~= "*") and e.cf or nil
            v.xgPending = v.xgTo ~= nil and e.dl == nil and v.state == "waiting" and (pend[id] ~= nil or e.pa ~= nil)
            v.xgVoid = e.xv == "1" or nil
            v.xgCustomerKey, v.xgCrafterKey = myKey, v.crafter
            out[id] = v
        end
    end
    local self = S().selfAuthor()
    if self then
        local mine = {}
        for _, e in ipairs(listOf(self, "W")) do
            if e.xg == "1" and (e.cf == nil or e.cf == "*") and Orders.ownsId(self, e.id) then mine[e.id] = e end
        end
        if next(mine) then
            local all = Orders.all()
            local jobsBy
            for id, e in pairs(mine) do
                local base = all[id]
                local v
                if outside[id] then
                    if not jobsBy then
                        jobsBy = {}
                        for _, a in ipairs(led:authors()) do
                            for _, j in ipairs(listOf(a, "J")) do
                                if mine[j.id] then jobsBy[j.id] = jobsBy[j.id] or {}; jobsBy[j.id][a] = j end
                            end
                        end
                    end
                    local jobs = {}
                    for a, j in pairs(jobsBy[id] or {}) do jobs[a] = j end
                    for a, j in pairs(outside[id]) do if not jobs[a] then jobs[a] = j end end
                    v = Orders.view(e, jobs, self)
                elseif base then
                    v = ns.copy(base)
                end
                if v then
                    v.xg = true
                    v.xgCustomerKey = myKey
                    v.xgCrafterKey = isOutside(v.crafter) and v.crafter or nil
                    out[id] = v
                end
            end
        end
    end
    return out
end

-- My guild order (xg) is held by a crafter outside the guild (the lock is never written for him).
function Orders.xgTakenOutside(id)
    if not Orders.xgOn() then return false end
    local v = Orders.xgPlacedViews()[id]
    return v ~= nil and v.xgCrafterKey ~= nil
end

-- Orders from outside I can see as a crafter: named to me, or 不指定 and I
-- know the recipe (Orders.canMake), or one I already answered. Relayed ones
-- are listed too (they cannot be taken, contract §8).
function Orders.xgCrafterViews()
    local out = {}
    if not Orders.xgOn() then return out end
    local XG = XGc()
    local myKey = XG.myKey()
    if not myKey then return out end
    local myGuid = ns.Data and ns.Data.player().guid
    local mj = ownJ() or {}
    for _, it in ipairs(XG.items("O", { filter = true })) do
        local f, author = it.rec, it.author
        if type(f) == "table" and f.id and not XG.isMe(author) then
            local wrap = mj[author .. "|" .. f.id]
            local named = f.cf ~= nil and f.cf ~= ""
            local takenByOther = f.tk ~= nil and f.tk ~= "" and f.tk ~= myKey
            if not takenByOther and (not named or f.cf == myKey) then
                local w = { id = f.id, src = "g", cr = f.cr, rc = f.rc, it = f.it, sk = f.sk, q = f.q,
                    pr = f.pr, fe = f.pr, pp = f.pr and "1" or nil, m = f.m, cf = named and f.cf or "*",
                    st = f.st or "o", sa = f.sa, rt = f.rt, gt = f.gt }
                -- GF-044-A: 要召到哪 from outside passes the notes' filter; a blocked one hides the order.
                local blocked = false
                if f.ds ~= nil and f.ds ~= "" then
                    local ds = XG.note(f.ds)
                    if ds then w.ds = ds ~= "" and Orders.cleanDest(ds) or nil else blocked = true end
                end
                local jobs = {}
                if type(wrap) == "table" and type(wrap.j) == "table" then jobs[myKey] = wrap.j end
                local v = not blocked and Orders.view(w, jobs, author) or nil
                if v and (named or jobs[myKey] or Orders.canMake(v, myGuid)) then
                    v.xg, v.xgAuthor = true, author
                    v.xgRelayed, v.xgBy = it.relayed == true, it.by
                    v.xgCustomerKey, v.xgCrafterKey = author, v.crafter
                    v.xgLabel, v.xgColor = it.label, it.color
                    out[#out + 1] = v
                end
            end
        end
    end
    return out
end

-- Every cross-guild order I am a side of (or could take), for X5's 評分 and
-- the notices: a list of views.
function Orders.xgViews()
    local list = {}
    for _, v in pairs(Orders.xgPlacedViews()) do list[#list + 1] = v end
    for _, v in ipairs(Orders.xgCrafterViews()) do list[#list + 1] = v end
    return list
end

function Orders.xgKnows(id)
    return id ~= nil and xgMem.knows[id] == true
end

---------------------------------------------------------------------------
-- My snapshot (contract §6.3; core: XG.register snapshot)
---------------------------------------------------------------------------

local function closedRecently(v, t)
    return (v.state == "deal" or v.state == "cancel") and t - (v.closedAt or v.since or 0) < Orders.KEEP_CLOSED
end

function Orders.xgItemOf(e, v)
    local f = { id = e.id, cr = e.cr, rc = e.rc, it = e.it, sk = e.sk, q = e.q, m = e.m, st = e.st, sa = e.sa,
        rt = e.rt, gt = e.gt }
    if e.m == "" then f.m = nil end
    if e.pp == "1" then f.pr = e.pr or e.fe end -- 出價 only when 公開金額
    if e.cf and e.cf ~= "*" then f.cf = e.cf end
    -- GF-044-A: 要召到哪, only on a service order and only when it passes the notes' filter.
    local CS = ns.ClassServices
    if e.ds and CS and CS.isSkill(e.sk) then
        local XG = XGc()
        local ds = XG and XG.noteCheck(e.ds) or nil
        if ds and ds ~= "" then f.ds = ds end
    end
    if v and v.crafter then
        if isOutside(v.crafter) then
            f.tk = v.crafter
            local job = outsideJobs()[e.id]
            job = job and job[v.crafter]
            f.ts = job and job.jv or nil
        else
            f.tk = "*" -- someone in the guild took it (no name leaves)
        end
    end
    return f
end

function Orders.xgSnapshot()
    if not Orders.xgOn() then return {} end
    local t = now()
    local views = Orders.xgPlacedViews()
    local outside = outsideJobs()
    local list = {}
    local function consider(e)
        local v = views[e.id]
        if not v then return end
        local named = e.cf and e.cf ~= "*"
        if named and not e.dl then return end -- not delivered yet (pend)
        local open = v.state ~= "deal" and v.state ~= "cancel"
        if open or (closedRecently(v, t) and (named or outside[e.id])) then
            list[#list + 1] = { open = open, cr = e.cr or 0, id = e.id, s = Orders.xgEncodeItem(Orders.xgItemOf(e, v)) }
        end
    end
    for _, e in pairs(ownO() or {}) do if type(e) == "table" then consider(e) end end
    local self = S().selfAuthor()
    if self then
        for _, e in ipairs(listOf(self, "W")) do
            if e.xg == "1" and (e.cf == nil or e.cf == "*") then consider(e) end
        end
    end
    table.sort(list, function(a, b)
        if a.open ~= b.open then return a.open end
        if a.cr ~= b.cr then return a.cr > b.cr end
        return a.id > b.id
    end)
    local out = {}
    for i, x in ipairs(list) do out[i] = x.s end
    return out
end

-- An O item from outside (core parse): nil drops it (contract §4 D-029, §5.4).
local function xgValidId(id) return type(id) == "string" and #id <= 64 and id:match("^[0-9a-z.]+$") ~= nil end
function Orders.xgParse(s, msg)
    local f = Orders.xgDecodeItem(s)
    if not f or not xgValidId(f.id) then return nil end
    local lead = f.id:sub(1, 1)
    if lead ~= "x" and lead ~= "g" then return nil end
    -- §5.4: an order number "x<hash(author)>." names its customer.
    if lead == "x" and f.id:match("^x([^%.]*)%.") ~= S().hash(msg.author) then return nil end
    if not (f.rc and f.rc > 0 and f.sk and f.cr) then return nil end
    f.q = f.q or 1
    if f.q < 1 or f.q > 200 then return nil end
    local high = S().serverNow() + (XGc().FUTURE or 600)
    if f.cr > high or (f.sa and f.sa > high) or (f.rt and f.rt > high) then return nil end
    if f.st and not ITEM_ST[f.st] then return nil end
    if f.m and (#f.m > 200 or not f.m:match("^[%d%*%+]*$")) then return nil end
    if f.cf and (f.cf == "" or #f.cf > 120) then f.cf = nil end
    if f.tk and #f.tk > 120 then f.tk = nil end
    -- GF-044-A: 要召到哪 (a service order only; at most the sender's limit).
    if f.ds ~= nil then
        local CS = ns.ClassServices
        if not (CS and CS.isSkill(f.sk)) or #f.ds > Orders.DEST_MAX then f.ds = nil end
    end
    return f.id, f
end

---------------------------------------------------------------------------
-- J: the outside crafter's half (contract §4, §6.3)
---------------------------------------------------------------------------

local J_KEYS = { id = true, st = true, ac = true, sa = true, dt = true, ch = true, gv = true, gs = true, pd = true,
    xp = true, xm = true, xt = true }
local J_ST = { a = true, n = true, b = true, d = true, m = true, c = true }

-- The J entry as it goes out: no cu (my local note of the customer), no xr (留言).
function Orders.xgJText(j)
    local c = {}
    for k, v in pairs(j) do if J_KEYS[k] then c[k] = v end end
    return Orders.encodeEntry(c)
end

local function sendJ(wrap)
    local XG = XGc()
    if not (XG and Orders.xgOn() and type(wrap) == "table" and wrap.cu and wrap.j) then return false end
    local ver = math.max(S().serverNow(), xgMem.jver + 1, (wrap.jv or 0) + 1)
    xgMem.jver = ver
    local okSend = XG.send("J", { XG.esc(wrap.j.id), XG.esc(Orders.xgJText(wrap.j)), b36(ver) },
        { to = wrap.cu, dedupe = "J:" .. wrap.cu .. "|" .. wrap.j.id })
    if okSend then wrap.jv, wrap.sent = ver, ns.now() end
    return okSend
end
Orders.xgSendJ = sendJ

-- A J came for one of my orders (core onMessage; the @ is checked there).
function Orders.xgOnJ(msg)
    local XG = XGc()
    if not msg.to then return false, "no-to" end
    if msg.class == "g" then return false, "same-guild" end -- my guild's crafters use the ledger
    if XG.isBlack(msg.author) then return false, "black" end
    local id = XG.unesc(msg.fields[1] or "")
    local j = Orders.decodeEntry(XG.unesc(msg.fields[2] or ""))
    local ver = unb36(msg.fields[3] or "")
    if not (xgValidId(id) and j and j.id == id and ver) then return false, "malformed" end
    for k in pairs(j) do if not J_KEYS[k] then j[k] = nil end end
    if j.st and not J_ST[j.st] then return false, "malformed" end
    local t = S().serverNow()
    local high = t + (XG.FUTURE or 600)
    for _, k in ipairs({ "ac", "sa", "dt", "xt", "gs" }) do if j[k] and j[k] > high then return false, "future" end end
    -- Mine? (and named to him, contract §6.3: only the named crafter sends J)
    local e = Orders.xgOwnEntry(id)
    if not e then
        local self = S().selfAuthor()
        for _, w in ipairs(self and listOf(self, "W") or {}) do
            if w.id == id and w.xg == "1" and (w.cf == nil or w.cf == "*") then e = w; break end
        end
    end
    if not e then return false, "unknown" end
    if e.cf and e.cf ~= "*" and e.cf ~= msg.author then return false, "not-named" end
    if e.cf and e.cf ~= "*" and not e.dl then Orders.xgDeliver(id) end -- he answered: it reached him
    local x = XG.store(true)
    x.got.J = type(x.got.J) == "table" and x.got.J or {}
    local byA = x.got.J[msg.author]
    if type(byA) ~= "table" then byA = { v = 0, at = 0, items = {} }; x.got.J[msg.author] = byA end
    byA.items = type(byA.items) == "table" and byA.items or {}
    local old = byA.items[id] and byA.items[id].r
    if old and (old.jv or 0) >= ver then return false, "old" end
    -- An accept cannot be dated before it arrived (minus the clock slack): the
    -- earliest accept wins a 不指定 order (Orders.view), so an old date would jump the queue.
    if old and old.ac and j.ac then j.ac = old.ac
    elseif j.ac then j.ac = math.max(j.ac, t - Orders.XG_ACCEPT_SLACK) end
    j.jv = ver
    byA.items[id] = { r = j, k = ns.now() + Orders.XG_J_KEEP }
    byA.at, byA.v = ns.now(), math.max(byA.v or 0, ver)
    XG.changed("O") -- tk / ts: the crafter sees what I hold
    xgBump()
    return true, "ok"
end

---------------------------------------------------------------------------
-- Placing, my customer actions, delivery of a named order (contract §6.3, §11)
---------------------------------------------------------------------------

local xgSeq = 0
function Orders.xgNewId()
    local XG = XGc()
    local own = ownO() or {}
    local id
    repeat
        xgSeq = xgSeq + 1
        id = "x" .. S().hash(XG.myKey()) .. "." .. b36(S().serverNow()) .. "." .. b36(xgSeq)
    until not own[id]
    return id
end

-- o as Orders.place, plus xgTo = the named crafter's key (outside the guild).
function Orders.xgPlace(o)
    local XG = XGc()
    if not (XG and Orders.xgOn()) then return nil, "off" end
    local myKey = XG.myKey()
    if not myKey then return nil, "no-author" end
    if not o.recipe then return nil, "no-recipe" end
    local to = o.xgTo
    if to then
        if XG.isMe(to) then return nil, "self" end
        if XG.sameGuild(to) then return nil, "same-guild" end
        if XG.isBlack(to) then return nil, "black" end
    end
    local x = XG.store(true)
    x.own.O = type(x.own.O) == "table" and x.own.O or {}
    local open = 0
    for _, v in pairs(Orders.xgPlacedViews()) do
        if v.xgOwn and v.state ~= "deal" and v.state ~= "cancel" then open = open + 1 end
    end
    if open >= Orders.MAX_OPEN then return nil, "too-many" end
    local t = now()
    local e = {
        id = Orders.xgNewId(), src = "g", ver = Orders.ORDER_VERSION, cr = t, rc = o.recipe, it = o.item,
        sk = o.skill, q = math.max(1, math.floor(o.qty or 1)), cf = to or "*",
        m = Orders.encodeMats(o.mats), fq = o.feeQuoted, qt = o.quote, st = "o", sa = t,
    }
    if e.m == "" then e.m = nil end
    Orders.priceFields(e, o)
    -- GF-044-A: 要召到哪 on a service order (Orders.place checked it).
    local CS = ns.ClassServices
    if CS and CS.isSkill(o.skill) then
        local dest = Orders.cleanDest(o.dest)
        if dest ~= "" then e.ds = dest end
    end
    x.own.O[e.id] = e
    if to then
        e.pa = t
        x.pend[e.id] = { at = t, to = to }
        if XG.online(to) then Orders.xgDeliver(e.id) end
    end
    Orders.xgChanged()
    return e.id
end

-- A named order goes out (its crafter was heard): into my O snapshot.
function Orders.xgDeliver(id)
    local e = Orders.xgOwnEntry(id)
    local x = xgStore()
    if x and x.pend then x.pend[id] = nil end
    if not e or e.dl then return false end
    if e.st == "x" or e.st == "d" then return false end
    e.dl = ns.now()
    Orders.xgChanged()
    return true
end

function Orders.xgCustomer(id, action, arg)
    local e = Orders.xgOwnEntry(id)
    if not e then return false, "unknown" end
    if e.st == "x" or e.st == "d" then return false, "closed" end
    local okA, why = Orders.applyCustomer(e, action, arg, now())
    if not okA then return false, why end
    if action == "cancel" then
        local x = xgStore()
        if x and x.pend then x.pend[id] = nil end
    end
    Orders.xgChanged()
    return true
end

-- Change a guild order between 只在公會內 and 不限定 (contract §11: back to
-- 只在公會內 = withdrawn outside).
function Orders.xgSetScope(id, scope)
    local self = S().selfAuthor()
    if not self then return false, "no-author" end
    local list = myList("W")
    local e = findIn(list, id)
    if not e or (e.cf and e.cf ~= "*") then return false, "unknown" end
    if e.st == "x" or e.st == "d" then return false, "closed" end
    local want = (scope == "x" and Orders.xgOn()) and "1" or nil
    if e.xg == want then return true end
    e.xg = want
    local r = saveList("W", list)
    if not saved(r) then return false, r end
    local XG = XGc()
    if XG and XG.active() then XG.changed("O") end
    xgBump()
    return true
end

---------------------------------------------------------------------------
-- The crafter's side of an order from outside
---------------------------------------------------------------------------

local function findCrafterView(author, id)
    for _, v in ipairs(Orders.xgCrafterViews()) do
        if v.xgAuthor == author and v.id == id then return v end
    end
    return nil
end

function Orders.xgCrafter(v, action, arg)
    local XG = XGc()
    if not (XG and Orders.xgOn()) then return false, "off" end
    if v.xgRelayed then return false, "relayed" end -- contract §8: 轉述的委託不能接單
    local myKey = XG.myKey()
    local author = v.xgAuthor
    local current = findCrafterView(author, v.id) or v
    if current.xgRelayed then return false, "relayed" end
    local payLater = (action == "paid" or action == "unpaid") and current.state == "deal"
    if (current.state == "deal" or current.state == "cancel") and not payLater then return false, "closed" end
    -- Only the named crafter (contract §6.3), or anyone on a 不指定 order.
    if not current.guild and current.crafter ~= myKey then return false, "not-named" end
    local x = XG.store(true)
    x.own.J = type(x.own.J) == "table" and x.own.J or {}
    local key = author .. "|" .. v.id
    local wrap = x.own.J[key]
    local e = type(wrap) == "table" and type(wrap.j) == "table" and ns.copy(wrap.j) or nil
    if action == "unpaid" and not (e and e.pd) then return false, "none" end
    e = e or { id = v.id }
    local okA, why = Orders.applyCrafter(e, action, arg, current, now())
    if not okA then return false, why end
    e.xr = nil -- 留言 stays here (contract §6.3)
    wrap = type(wrap) == "table" and wrap or {}
    wrap.j, wrap.cu, wrap.at = e, author, ns.now()
    x.own.J[key] = wrap
    sendJ(wrap)
    xgBump()
    return true
end

-- What may be pressed on an xg row: 轉述 = only 「等他上線時通知我」 (contract
-- §8); otherwise the guild's own buttons (Orders.buttons), as the side I am.
function Orders.xgButtons(v, me)
    if v.xgRelayed then
        if xgMem.watch[v.xgAuthor] then return {} end
        return { "xgwatch" }
    end
    if v.xgAuthor then me = Orders.xgMyKey() end
    local plain = setmetatable({ xg = false }, { __index = v })
    return Orders.buttons(plain, me)
end

-- 等他上線時通知我 (session only): a notice when the author is heard.
function Orders.xgWatch(author)
    if not author then return false end
    xgMem.watch[author] = true
    xgBump()
    return true
end
function Orders.xgWatching(author) return author ~= nil and xgMem.watch[author] == true end

---------------------------------------------------------------------------
-- Rows on the 委託 page (Orders.rowsFor)
---------------------------------------------------------------------------

function Orders.xgAddRows(me, myGuid, t, seen, days, received, placed)
    local at = {}
    for i, row in ipairs(placed) do at[row.view.id] = i end
    for id, v in pairs(Orders.xgPlacedViews()) do
        local att = Orders.attention(v, v.customer, myGuid, t, days)
        if att and not att.decide and seen[att.key] then att = nil end
        local row = { view = v, attention = att }
        if at[id] then placed[at[id]] = row else placed[#placed + 1] = row end
    end
    local myKey = Orders.xgMyKey()
    for _, v in ipairs(Orders.xgCrafterViews()) do
        local att = nil
        if not v.xgRelayed then
            att = Orders.attention(v, myKey, myGuid, t, days)
            if att and not att.decide and seen[att.key] then att = nil end
        end
        -- Closed ones stay as long as the customer still sends them.
        received[#received + 1] = { view = v, attention = att }
    end
end

---------------------------------------------------------------------------
-- Notices (GF-014-04 style; Notify.lua): 「有人要做 X」 for a 不指定 order I
-- can make, 「X 指定你做 Y」, and the other side's steps (Orders.notifyEvents).
---------------------------------------------------------------------------

Orders.NOTIFY_TEXT.xgWant = "有人要做 %s"
Orders.NOTIFY_TEXT.xgOnline = "%s 上線了，可以接他的委託"
Orders.NOTIFY_TEXT.xgVoid = "指定給 %s 的委託 %s 5 天沒送到，已作廢"

function Orders.xgNotifyText(v, ev)
    if ev.code == "guild" then return string.format(Orders.NOTIFY_TEXT.xgWant, Orders.notifyItemName(v)) end
    if Orders.NOTIFY_NO_NAME[ev.code] then return Orders.notifyText(v, ev) end
    local fmt = Orders.NOTIFY_TEXT[ev.code] or "%s 更新了委託 %s"
    local XG = XGc()
    local who = ev.who
    local name
    if who and isOutside(who) and XG then name = XG.short(who) else name = nameOf(who, ev.code) end
    return string.format(fmt, name, Orders.notifyItemName(v))
end

local function pushEvent(Nt, v, ev)
    if not Nt.once(ev.module, ev.key, ev.at) then return 0 end
    if not Nt.fresh(ev.module, ev.at) then return 0 end
    local r = Nt.push({ module = ev.module, key = (NOTIFY_KEY[ev.module] or "order|") .. v.id,
        text = Orders.xgNotifyText(v, ev), target = { page = "orders", id = v.id }, overflow = true })
    return (r == "stored" or r == "merged" or r == "quiet" or r == "queued") and 1 or 0
end

function Orders.xgNotifyScan()
    if not Orders.xgOn() then xgMem.knows = {}; return 0 end
    local Nt = N()
    if not Nt then return 0 end
    if ns.inCombat() then Orders.xgNotifyPending = true; return 0 end
    Orders.xgNotifyPending = false
    local myGuid = ns.Data.player().guid
    local t, days = now(), Orders.staleDays()
    local knows, pushed = {}, 0
    for id, v in pairs(Orders.xgPlacedViews()) do
        knows[id] = true
        Orders.trackPay(v, t)
        for _, ev in ipairs(Orders.notifyEvents(v, v.customer, myGuid, t, days)) do pushed = pushed + pushEvent(Nt, v, ev) end
    end
    local myKey = Orders.xgMyKey()
    for _, v in ipairs(Orders.xgCrafterViews()) do
        knows[v.id] = true
        if not v.xgRelayed then
            for _, ev in ipairs(Orders.notifyEvents(v, myKey, myGuid, t, days)) do pushed = pushed + pushEvent(Nt, v, ev) end
        end
    end
    xgMem.knows = knows
    return pushed
end
table.insert(ns.notifyHooks, function() if Orders.xgNotifyPending then Orders.xgNotifyScan() end end)

---------------------------------------------------------------------------
-- Heard someone (core "seen"): deliver my named orders to him, send him my
-- J halves he has not confirmed, 「等他上線時通知我」.
---------------------------------------------------------------------------

function Orders.xgOnSeen(key)
    if not Orders.xgOn() or not key then return end
    local x = xgStore()
    if not x then return end
    for id, p in pairs(x.pend or {}) do
        if type(p) == "table" and p.to == key then Orders.xgDeliver(id) end
    end
    local XG = XGc()
    local mj = ownJ()
    if mj then
        local nowT = ns.now()
        local myKey = XG.myKey()
        local items
        for _, wrap in pairs(mj) do
            if type(wrap) == "table" and wrap.cu == key and type(wrap.j) == "table" then
                if not items then
                    items = {}
                    for _, it in ipairs(XG.items("O")) do
                        if it.author == key and not it.relayed and type(it.rec) == "table" then items[it.rec.id] = it.rec end
                    end
                end
                local f = items[wrap.j.id]
                local acked = f and f.tk == myKey and (f.ts or 0) >= (wrap.jv or 0)
                local lost = f and f.tk and f.tk ~= "" and f.tk ~= myKey
                if not acked and not lost and nowT - (wrap.sent or 0) >= Orders.XG_RESEND then sendJ(wrap) end
            end
        end
    end
    if xgMem.watch[key] then
        xgMem.watch[key] = nil
        local Nt = N()
        if Nt then
            Nt.push({ module = "order_status", key = "xgwatch|" .. key,
                text = string.format(Orders.NOTIFY_TEXT.xgOnline, XG.short(key)), target = { page = "orders" }, overflow = true })
        end
        xgBump()
    end
end

---------------------------------------------------------------------------
-- Every minute (Orders.maintain in a guild; the loop below without one):
-- a named order not delivered in 5 days is void; closed rows go to history
-- after KEEP_CLOSED; old J halves go.
---------------------------------------------------------------------------

-- X5: Orders.xgOnDeal(fn) — fn(view) for each cross-guild 成交 seen (once a session per order).
Orders.xgDealHooks = {}
function Orders.xgOnDeal(fn) table.insert(Orders.xgDealHooks, fn) end

function Orders.xgMaintain()
    if not Orders.xgOn() then return end
    local x = xgStore()
    if not x then return end
    local t = now()
    local changed = false
    local views = Orders.xgPlacedViews()
    local XG = XGc()
    for _, v in ipairs(Orders.xgViews()) do Orders.trackPay(v, t) end
    for id, e in pairs(ownO() or {}) do
        if type(e) ~= "table" then
            x.own.O[id] = nil
        else
            local v = views[id]
            if e.cf and e.cf ~= "*" and not e.dl and e.st ~= "x" and e.st ~= "d"
                and t - (e.pa or e.cr or t) >= Orders.XG_PEND then
                e.st, e.sa, e.xv = "x", t, "1" -- 作廢 (xv: local, why it closed)
                x.pend[id] = nil
                changed = true
                local Nt = N()
                if Nt and v then
                    Nt.push({ module = "order_status", key = "xgvoid|" .. id,
                        text = string.format(Orders.NOTIFY_TEXT.xgVoid, XG.short(e.cf), Orders.notifyItemName(v)),
                        target = { page = "orders", id = id }, overflow = true })
                end
            elseif v and (v.state == "deal" or v.state == "cancel") and Orders.keepUntil(v) <= t then
                Orders.toHistory(v)
                x.own.O[id] = nil
                if x.got and type(x.got.J) == "table" then
                    for _, byA in pairs(x.got.J) do if type(byA) == "table" and type(byA.items) == "table" then byA.items[id] = nil end end
                end
                changed = true
            end
        end
    end
    -- My J halves: gone with the order (closed and kept long enough), or unheard for 30 days.
    local mj = ownJ()
    if mj then
        local cviews = {}
        for _, v in ipairs(Orders.xgCrafterViews()) do cviews[v.xgAuthor .. "|" .. v.id] = v end
        local nowT = ns.now()
        for key, wrap in pairs(mj) do
            local v = cviews[key]
            if type(wrap) ~= "table" then
                mj[key] = nil
            elseif v and (v.state == "deal" or v.state == "cancel") and Orders.keepUntil(v) <= t then
                Orders.toHistory(v)
                mj[key] = nil
            elseif not v and nowT - (wrap.at or 0) >= Orders.XG_J_KEEP then
                mj[key] = nil
            end
        end
    end
    -- Deals for X5 (評分): each 成交 once per session.
    for _, v in ipairs(Orders.xgViews()) do
        if v.state == "deal" and not xgMem.dealt[v.id] then
            xgMem.dealt[v.id] = true
            for _, fn in ipairs(Orders.xgDealHooks) do pcall(fn, v) end
        end
    end
    if changed then Orders.xgChanged() else xgBump() end
end

local function xgLoop(gen)
    ns.after(60, function()
        if gen ~= xgMem.loop or not Orders.xgOn() then return end
        -- In a guild Orders.maintain (Init.lua) already runs it every minute.
        if ns.guildState() ~= "guild" then pcall(Orders.xgMaintain) end
        xgLoop(gen)
    end)
end

---------------------------------------------------------------------------
-- X6 (配方頁) 入口 and the registration with the core (CrossGuild.lua loads
-- after this file: registered on the first frame, or when first needed)
---------------------------------------------------------------------------

-- o = { rc = recipe, it = item, sk = skill, cf = crafter (outside key, a
-- guild author, or nil), scope = "g" | "x" | nil, fee = his quoted fee or
-- nil, feeMats = true when that fee includes the materials }.
-- Opens the existing order window with these values. Returns the draft.
function Orders.openNew(o)
    if type(o) ~= "table" or not o.rc or not ns.OrdersUI then return nil end
    local outside = o.cf ~= nil and isOutside(o.cf) and Orders.xgOn()
    return ns.OrdersUI.openOrder({ recipe = o.rc, item = o.it, skill = o.sk, crafter = (not outside) and o.cf or nil,
        scope = o.scope, xgTo = outside and o.cf or nil, fee = o.fee, feeMats = o.feeMats })
end

function Orders.xgSetup()
    local XG = XGc()
    if not XG or xgMem.setupFor == XG then return false end
    xgMem.setupFor = XG
    XG.register("O", {
        relay = true,
        snapshot = function() return Orders.xgSnapshot() end,
        parse = function(s, msg) return Orders.xgParse(s, msg) end,
        onData = function() xgBump() end,
    })
    XG.register("J", { onMessage = function(msg) return Orders.xgOnJ(msg) end })
    XG.on("seen", function(key) Orders.xgOnSeen(key) end)
    XG.on("cfg", function() xgBump() end)
    XG.on("state", function(state)
        if state == "ok" then
            xgMem.loop = xgMem.loop + 1
            xgLoop(xgMem.loop)
            XG.changed("O")
        elseif state == "off" then
            xgMem.loop = xgMem.loop + 1
        end
    end)
    return true
end
ns.after(0, function() Orders.xgSetup() end)
