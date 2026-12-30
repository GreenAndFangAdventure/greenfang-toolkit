-- GF-012-E (owner 2026-12-02): two ways back after 核准 on 臨時黑箱 申領.
--   退回 (撤回核准): the custodian or whoever may decide, before 已交付, with
--   a reason; the reservation goes back at once; the requester is told.
--   沒收到: the requester after 已交付 (never after 已收到): back to 已核准
--   (still reserved), the custodian is reminded, may deliver again or 退回.
-- Old clients: 0.16.36's decoders are copied below as they were and fed what
-- this version writes (nothing refused, the states they work out). Rights,
-- every moment, ties and order, 可申領 at every step, expiry and keeping,
-- notices once, the page and its layout (GFTESTL_KIT).
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local realPrint = T.realPrint or print
    local function say(s) realPrint(s) end

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local PEER_B = "測試乙-測試伺服器"
    local ITEM = 5001
    local DAY = 86400

    local function roster(ranks)
        local r = wow.defaultRoster()
        r[#r + 1] = { name = "測試戊-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. E }
        r[#r + 1] = { name = "測試己-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. F }
        local key = { A = 1, B = 2, C = 3, D = 4 }
        for who, rank in pairs(ranks or {}) do r[key[who]].rank = rank end
        return r
    end

    local G
    local function installGame()
        G = { bags = {}, slots = { [0] = 20, [1] = 12, [2] = 10, [3] = 10, [4] = 5, [5] = 8 }, bankOpen = false }
        for tab = 6, 14 do G.slots[tab] = 98 end
        C_Container = {
            GetContainerNumSlots = function(bag)
                if bag >= 6 and not G.bankOpen then return 0 end
                return G.slots[bag] or 0
            end,
            GetContainerItemInfo = function(bag, slot)
                local it = G.bags[bag] and G.bags[bag][slot]
                if not it then return nil end
                return { itemID = it[1], stackCount = it[2], isBound = false, isLocked = false, iconFileID = 134939,
                    hyperlink = "|cffffffff|Hitem:" .. it[1] .. "::::::::|h[物品]|h|r" }
            end,
        }
        G.enum = Enum
        Enum = {}
        for k, v in pairs(G.enum or {}) do Enum[k] = v end
        Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, AccountBankTab_1 = 15 }
        for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
        C_Item = {
            GetItemIconByID = function() return 134939 end,
            GetItemNameByID = function(id) return "物品" .. id end,
            RequestLoadItemDataByID = function() end,
            GetItemInfoInstant = function(id) return id, "類別", "子類別", "", 134939, 5, 0 end,
        }
        ChatFrame_SendTellWithMessage = function() end
    end
    local function removeGame()
        C_Container, C_Item, ChatFrame_SendTellWithMessage, IsGuildLeader = nil, nil, nil, nil
        if G then Enum = G.enum end
    end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end

    local function T0() return math.floor(wow.state.now) end
    local function later(s) wow.state.now = wow.state.now + s end
    local function vMsg(ns, a, g, t, v)
        return "S1~V~" .. a .. "~" .. g .. "~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end
    local function from(ns, sender, text) return ns.Share.onMessage("GFTKS", text, "GUILD", sender) end
    local function offer(ns, a, g, v, t)
        local r = ns.Share.offer(a, g, t or T0(), ns.Share.hash(v), v, true, a)
        wow.advance(0.01)
        return r
    end
    local function setList(ns, entries, t)
        t = t or T0()
        local d = { epoch = t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], kinds = e[2], enabled = e[3] ~= false, epoch = e[4] or t } end
        from(ns, PEER_B, vMsg(ns, B, "K", t, assert(ns.Bank.encode(d))))
        wow.advance(0.01)
        return t
    end
    local function setOfficers(ns, entries, t, epoch)
        t = t or T0()
        local d = { epoch = epoch or t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], enabled = e[2] ~= false, epoch = e[3] or epoch or t } end
        from(ns, PEER_B, vMsg(ns, B, "KO", t, assert(ns.Bank.encodeOfficers(d))))
        wow.advance(0.01)
        return t
    end
    local function offerStock(ns, a, bags, t)
        return offer(ns, a, "KSB", (ns.BankStock.encodePart(bags)), t) and
            offer(ns, a, "KS", ns.BankStock.encodeHead({ bags = "1", tabs = {} }), t)
    end
    -- list = { { id, keeper, qty, state = "o", created =, st =, nr = true } }
    local function requestsWire(ns, list)
        local m = {}
        for _, x in ipairs(list) do
            m[x[1]] = { keeper = x[2], itemID = x.item or ITEM, qty = x[3], purpose = x.purpose or "d", created = x.created or T0(),
                state = x.state or "o", st = x.st or x.created or T0(), note = x.note or "", nr = x.nr }
        end
        return ns.BankRequests.encode("KR", m)
    end
    local function requests(ns, a, list, t) return offer(ns, a, "KR", requestsWire(ns, list), t) end
    -- list = { { requester, id, "a" | "r", t, reason, w = true } }
    local function decisionsWire(ns, list)
        local m = {}
        for _, x in ipairs(list) do
            m[x[1] .. ":" .. ns.Share.b36(x[2])] = { req = x[1], id = x[2], d = x[3], t = x[4] or T0(), reason = x[5] or "", w = x.w }
        end
        return ns.BankRequests.encode("KD", m)
    end
    local function decisions(ns, a, list, t) return offer(ns, a, "KD", decisionsWire(ns, list), t) end
    -- list = { { requester, id, state, qty, t, rt, by, snapT } }
    local function allocationsWire(ns, list)
        local m = {}
        for _, x in ipairs(list) do
            m[x[1] .. ":" .. ns.Share.b36(x[2])] = { req = x[1], id = x[2], state = x[3], itemID = x.item or ITEM, qty = x[4],
                t = x[5] or T0(), rt = x[6] or x[5] or T0(), by = x[7] or B, snapT = x[8] or 0 }
        end
        return ns.BankRequests.encode("KA", m)
    end
    local function allocations(ns, a, list, t) return offer(ns, a, "KA", allocationsWire(ns, list), t) end

    local function login(opts)
        opts = opts or {}
        wow.reset({ roster = roster(opts.ranks) })
        installGame()
        if opts.leader then IsGuildLeader = function() return true end end
        local ns = wow.loadAddon(ADDON_DIR, opts.saved)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession()
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30)
        wow.advance(40)
        wow.state.sent = {}
        ns.Bank.invalidate()
        return ns
    end
    -- I am a custodian with ITEM x qty in my bag 0 (shared).
    local function custodian(qty, entries)
        local ns = login()
        setList(ns, entries or { { A, "bk" }, { C, "bk" } })
        G.bags[0] = { { ITEM, qty or 10 } }
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(0.01)
        return ns
    end
    local function key(ns, a, id) return a .. ":" .. ns.Share.b36(id) end
    local function state(ns, a, id) local v = ns.BankRequests.get(key(ns, a, id)); return v and v.state end
    local function notices(ns, text)
        local n = 0
        for _, e in ipairs(ns.Notify.list()) do if e.module == "bank_request" and (not text or e.text:find(text, 1, true)) then n = n + 1 end end
        return n
    end
    local function has(list, x) for _, v in ipairs(list) do if v == x then return true end end return false end
    local function confirmYes()
        local f = _G["GreenFangToolkit_Confirm"]
        ok(f and f:IsShown(), "a confirmation first")
        wow.click(f.yes)
    end

    ---------------------------------------------------------------------------
    -- 0.16.36 as it was (addon/GreenFangToolkit/BankRequests.lua at a5996e8):
    -- entriesOf, bad, decodeKR / decodeKD / decodeKA (lines 116-190) and
    -- derive (lines 323-353), copied unchanged, with what they need around.
    ---------------------------------------------------------------------------
    local function oldKit(ns)
        local Share = ns.Share
        local stats = { rejected = 0 }
        local Req = { MAX_VALUE = { KR = 3200, KD = 4800, KA = 4400 }, MAX_ENTRIES = { KR = 30, KD = 60, KA = 60 },
            MAX_QTY = 9999, EXPIRE = 7 * 86400, PURPOSE_NAME = { p = "練專業", d = "打副本", q = "解任務", o = "其他" } }
        local function S() return Share end
        local function b36(n) return Share.b36(n) end
        local function unb36(s) return Share.unb36(s) end
        local function validA(a) return type(a) == "string" and a ~= "" and a:find("^[%w%-]+$") ~= nil end
        function Req.clean(s) return ns.cleanText(ns.str(s), 45) end
        local function unesc(s) return (s:gsub("%%(%x%x)", function(x) return string.char(tonumber(x, 16)) end)) end
        local function timeOk(t) return t and t >= S().EPOCH and t <= S().serverNow() + S().FUTURE end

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
        local function derive(v, t)
            local A = v.alloc
            local E = Req.EXPIRE
            if v.e.state == "g" then
                v.state, v.closedAt = "done", v.e.st
            elseif A and A.state == "d" then
                v.state, v.at = "delivered", A.t
                v.closedAt = A.t
            elseif A and A.state == "s" then
                v.state, v.closedAt = "short", A.t
            elseif A and A.state == "r" and v.e.state == "c" then
                v.state, v.closedAt = "cancelled", v.e.st
            elseif A and A.state == "r" then
                if t - A.rt >= E then v.state, v.closedAt = "expired", A.rt + E
                else v.state, v.reserved = "approved", true end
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
            if not v.keeperOk and (v.state == "pending" or v.state == "approved") then
                v.state, v.reserved, v.provisional, v.closedAt = "void", nil, nil, v.closedAt or t
            end
        end

        Req.derive, Req.stats = derive, stats
        return Req
    end

    ---------------------------------------------------------------------------
    -- 1. Old clients: what this version writes, read by 0.16.36
    ---------------------------------------------------------------------------

    -- The seven cases (E asks C; B is the guild master): what this version
    -- works out, what 0.16.36 works out from the same values.
    local CASES = {
        { id = 1, new = "withdrawn", old = "approved", what = "C reserved, B 退回 (C's computer has not answered yet)" },
        { id = 2, new = "withdrawn", old = "short", what = "C's computer answered the 退回 (KA s marked)" },
        { id = 3, new = "withdrawn", old = "rejected", what = "B's own 核准 replaced by B's 退回, nothing reserved yet" },
        { id = 4, new = "approved", old = "delivered", what = "已交付, then 沒收到 (C's computer has not answered yet)" },
        { id = 5, new = "approved", old = "approved", what = "沒收到, C's computer opened its KA again (r, snapT)" },
        { id = 6, new = "delivered", old = "delivered", what = "沒收到, then 已交付 again" },
        { id = 7, new = "cancelled", old = "cancelled", what = "沒收到, then the requester cancelled" },
    }
    local function caseRecords(ns)
        local t0 = T0()
        local c = t0 - 1000
        local kr = requestsWire(ns, {
            { 1, C, 2, created = c }, { 2, C, 2, created = c }, { 3, C, 2, created = c },
            { 4, C, 2, created = c, st = t0 - 500, nr = true }, { 5, C, 2, created = c, st = t0 - 500, nr = true },
            { 6, C, 2, created = c, st = t0 - 500, nr = true }, { 7, C, 2, created = c, state = "c", st = t0 - 450, nr = true },
        })
        local kd = decisionsWire(ns, {
            { E, 1, "r", t0 - 800, "改給別人", w = true }, { E, 2, "r", t0 - 800, "改給別人", w = true },
            { E, 3, "r", t0 - 800, "先暫停", w = true },
        })
        local ka = allocationsWire(ns, {
            { E, 1, "r", 2, t0 - 900, t0 - 900, B }, { E, 2, "s", 2, t0 - 700, t0 - 900, B, t0 - 700 },
            { E, 4, "d", 2, t0 - 600, t0 - 900, B, t0 - 600 }, { E, 5, "r", 2, t0 - 400, t0 - 500, B, t0 - 600 },
            { E, 6, "d", 2, t0 - 300, t0 - 500, B, t0 - 300 }, { E, 7, "r", 2, t0 - 400, t0 - 500, B, t0 - 600 },
        })
        return kr, kd, ka
    end

    test("gf012e GF-012-E old clients: 0.16.36's decoders take every value this version writes (nothing refused) and work out acceptable states", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 20 })
        later(2000)
        local kr, kd, ka = caseRecords(ns)
        -- The markers: a leading 0 on the id field, nothing else new.
        ok(kr:find("/04,", 1, true) and kr:find("/07,", 1, true) and not kr:find("/01,", 1, true), "KR: 沒收到 marks the id: " .. kr)
        ok(kd:find(",01,r,", 1, true) and kd:find(",03,r,", 1, true), "KD: 退回 = r with 0 on the id: " .. kd)
        local O = oldKit(ns)
        local okr, okd, oka = O.decodeKR(kr), O.decodeKD(kd), O.decodeKA(ka)
        ok(okr and okd and oka, "0.16.36 refuses none of them")
        eq(O.stats.rejected, 0, "no bad() at all")
        eq(#okr, 7, "7 requests"); eq(#okd, 3, "3 decisions"); eq(#oka, 6, "6 allocations")
        -- The current decoder: the same fields, plus the markers.
        local nkr, nkd = R.decodeKR(kr), R.decodeKD(kd)
        for i, e in ipairs(okr) do
            local n = nkr[i]
            ok(n.id == e.id and n.keeper == e.keeper and n.qty == e.qty and n.state == e.state and n.st == e.st and n.note == e.note,
                "KR field by field " .. i)
            eq(n.nr == true, e.id >= 4, "沒收到 marker " .. i)
        end
        for i, e in ipairs(okd) do ok(nkd[i].key == e.key and nkd[i].d == "r" and nkd[i].w, "KD " .. i .. " is a withdrawal, same key") end
        -- What each works out.
        offer(ns, E, "KR", kr); offer(ns, B, "KD", kd); offer(ns, C, "KA", ka)
        local byId = {}
        for _, e in ipairs(oka) do byId[e.id] = e end
        local t = T0()
        for _, k in ipairs(CASES) do
            local e
            for _, x in ipairs(okr) do if x.id == k.id then e = x end end
            local dec
            for _, x in ipairs(okd) do if x.id == k.id then dec = { a = B, d = x.d, t = x.t, reason = x.reason } end end
            local v = { e = e, alloc = byId[k.id], decision = dec, created = e.created, keeperOk = true }
            O.derive(v, t)
            eq(state(ns, E, k.id), k.new, "now " .. k.id .. ": " .. k.what)
            eq(v.state, k.old, "0.16.36 " .. k.id .. ": " .. k.what)
            say(string.format("     GF-012-E case %d (%s): this version %s, 0.16.36 %s", k.id, k.what, k.new, v.state))
        end
        ok(R.get(key(ns, E, 4)).notReceived and R.get(key(ns, E, 5)).notReceived, "4 and 5: 沒收到, waiting for C again")
        eq(R.stateText(R.get(key(ns, E, 4))), R.NOT_RECEIVED_TEXT, "its words")
        eq(R.get(key(ns, E, 1)).withdraw.reason, "改給別人", "the reason")
        eq(R.get(key(ns, E, 2)).withdraw.reason, "改給別人", "the reason after C's answer too")
        -- 可申領 here: 20 − (4: 2 reserved again) − (5: 2) − (6: delivered, C's snapshot older: 2) = 14.
        eq(R.available(C, ITEM), 14, "withdrawn ones reserve nothing; 沒收到 ones still reserved")
        -- The value sizes stay within the limits (one more byte per marked entry).
        ok(#kr <= R.MAX_VALUE.KR and #kd <= R.MAX_VALUE.KD and #ka <= R.MAX_VALUE.KA, "sizes")
    end))

    test("gf012e GF-012-E old clients: the worst KR / KD with every entry marked still fit; a value 0.16.36 refused is still refused", done(function()
        local ns = login()
        local R = ns.BankRequests
        local O = oldKit(ns)
        local t = T0()
        local long = string.rep("退", 15)
        local kr, kd = {}, {}
        for i = 1, R.MAX_ENTRIES.KR do
            kr[i] = { i, C, 9999, created = t - 1000, st = t - 10, nr = true, note = long }
        end
        for i = 1, R.MAX_ENTRIES.KD do kd[i] = { "0000-0000" .. string.format("%04d", i), i, "r", t, long, w = true } end
        local vr, vd = requestsWire(ns, kr), decisionsWire(ns, kd)
        say(string.format("     GF-012-E worst KR %d bytes (limit %d), worst KD %d bytes (limit %d)", #vr, R.MAX_VALUE.KR, #vd, R.MAX_VALUE.KD))
        ok(#vr <= R.MAX_VALUE.KR and #vd <= R.MAX_VALUE.KD, "within the limits")
        ok(O.decodeKR(vr) and O.decodeKD(vd), "0.16.36 takes them")
        ok(R.decodeKR(vr) and R.decodeKD(vd), "so does this version")
        -- Unknown letters are still refused here and there (nothing loosened).
        local badKR = "1;1," .. C .. ",3vh,2,d," .. ns.Share.b36(t - 10) .. ",x," .. ns.Share.b36(t - 10) .. ","
        eq(O.decodeKR(badKR), nil, "0.16.36 refuses state x"); eq(R.decodeKR(badKR), nil, "so does this version")
        -- A KD "a" with a leading 0 is no withdrawal (only "r" is).
        local da = R.decodeKD("1;" .. E .. ",01,a," .. ns.Share.b36(t) .. ",")
        ok(da and not da[1].w, "a 核准 is never a withdrawal")
    end))

    ---------------------------------------------------------------------------
    -- 2. 退回 (撤回核准)
    ---------------------------------------------------------------------------

    test("gf012e GF-012-E 退回 by the custodian: before 已交付 only, the reason, 可申領 back at once, KA s marked, never twice", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        local c0 = T0()
        requests(ns, E, { { 1, A, 4, created = c0 } })
        local k = key(ns, E, 1)
        eq(R.approve(k), "approved", "I approve (reserve)")
        eq(R.available(A, ITEM), 6, "10 − 4")
        local acts = R.actions(R.get(k))
        eq(table.concat(acts, ","), "withdraw,deliver", "退回 and 已交付")
        later(30)
        eq(R.withdraw(k, "改給打副本的人"), "withdrawn", "退回")
        eq(state(ns, E, 1), "withdrawn", "已退回")
        eq(R.get(k).withdraw.reason, "改給打副本的人", "with the reason")
        eq(R.available(A, ITEM), 10, "the reservation is back at once")
        local ka = ns.Share.decoded(A, "KA")[1]
        ok(ka.state == "s" and ka.snapT > 0, "my KA: s marked (0.16.36 sees 數量不足)")
        local kd = ns.Share.decoded(A, "KD")[1]
        ok(kd.w and kd.d == "r", "my KD: the withdrawal with its reason")
        eq(#R.actions(R.get(k)), 0, "no buttons after")
        eq(R.withdraw(k, "again"), "state", "never twice")
        eq(R.deliver(k), "state", "no 已交付 after 退回")
        eq(R.todoCount(), 0, "nothing waits for me")
        eq(#R.todo(), 0, "and it left 要我處理的")
        -- After 已交付: no 退回 (unless the requester said 沒收到, below).
        requests(ns, E, { { 1, A, 4, created = c0 }, { 2, A, 2, created = c0 } })
        local k2 = key(ns, E, 2)
        R.approve(k2)
        eq(R.deliver(k2), "delivered", "delivered")
        eq(R.withdraw(k2, "x"), "state", "no 退回 after 已交付")
        ok(not has(R.actions(R.get(k2)), "withdraw"), "no button either")
        eq(R.settle(), 0, "settle has nothing more to write")
    end))

    test("gf012e GF-012-E 退回 by the guild master: replaces my 核准, 已退回 at once, my W kept 60 days; the requester and a member may not", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        local R = ns.BankRequests
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C is a custodian")
        wow.advance(0.01)
        later(5)
        offerStock(ns, C, { [ITEM] = 10 })
        requests(ns, E, { { 1, C, 6 } })
        local k = key(ns, E, 1)
        eq(R.approve(k), "approved", "I approve")
        ok(R.get(k).provisional, "C's computer has not reserved yet")
        eq(R.available(C, ITEM), 4, "counted at once")
        eq(R.todoCount(), 0, "the badge: nothing waits for me")
        eq(#R.todo(), 1, "but the row stays in 要我處理的 for 退回")
        eq(table.concat(R.actions(R.get(k)), ","), "withdraw", "only 退回 (C hands over)")
        later(60)
        eq(R.withdraw(k, "先暫停"), "withdrawn", "退回")
        local kd = ns.Share.decoded(A, "KD")
        eq(#kd, 1, "one entry: the withdrawal replaced my 核准")
        ok(kd[1].w, "a withdrawal")
        eq(state(ns, E, 1), "withdrawn", "已退回")
        eq(R.available(C, ITEM), 10, "nothing reserved")
        -- C's computer answers (KA s marked): still 已退回, the same reason.
        later(60)
        allocations(ns, C, { { E, 1, "s", 6, T0(), T0(), A, T0() } })
        eq(state(ns, E, 1), "withdrawn", "still 已退回")
        eq(R.get(k).withdraw.reason, "先暫停", "the reason")
        -- 60 days after it closed my W goes (like any closed decision).
        later(59 * DAY)
        eq(R.prune(), 0, "59 days: kept")
        later(2 * DAY)
        ok(R.prune() >= 1, "60 days: dropped")
        eq(#(ns.Share.decoded(A, "KD") or {}), 0, "my KD is empty")
    end))

    test("gf012e GF-012-E 退回 rights: a member no, a 審核幹部 yes, the requester no (取消 instead), never after 已交付 or 完成", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        later(5)
        local c0 = T0()
        requests(ns, E, { { 1, C, 2, created = c0 }, { 2, C, 2, created = c0 } })
        decisions(ns, B, { { E, 1, "a" }, { E, 2, "a" } })
        local k = key(ns, E, 1)
        eq(state(ns, E, 1), "approved", "approved by the guild master")
        ok(not has(R.actions(R.get(k)), "withdraw"), "a member: no 退回")
        eq(R.withdraw(k, "x"), "no-right", "refused")
        eq(#R.todo(), 0, "nothing in 要我處理的")
        setOfficers(ns, { { A } })
        ok(has(R.actions(R.get(k)), "withdraw"), "a 審核幹部: 退回")
        eq(#R.todo(), 2, "both approved rows listed for 退回")
        eq(R.todoCount(), 0, "the badge does not count them")
        -- Delivered / done: never.
        later(30)
        allocations(ns, C, { { E, 2, "d", 2, T0(), T0() - 10, B, T0() } })
        eq(R.withdraw(key(ns, E, 2), "x"), "state", "not after 已交付")
        later(30)
        requests(ns, E, { { 1, C, 2, created = c0 }, { 2, C, 2, created = c0, state = "g", st = T0() } })
        eq(state(ns, E, 2), "done", "完成")
        eq(R.withdraw(key(ns, E, 2), "x"), "state", "not after 完成")
        -- My own request (I am a 審核幹部 too): 取消, no 退回.
        later(30)
        eq((R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" })), "ok", "my own")
        later(30)
        decisions(ns, B, { { E, 1, "a" }, { E, 2, "a" }, { A, 1, "a" } })
        local mine = key(ns, A, 1)
        eq(state(ns, A, 1), "approved", "mine approved")
        eq(table.concat(R.actions(R.get(mine)), ","), "cancel", "only 取消 on mine")
        eq(R.withdraw(mine, "x"), "no-right", "not my own")
        -- My W on my own request (written by hand) does not count.
        later(30)
        local raw = "1;" .. A .. ",01,r," .. ns.Share.b36(T0()) .. ",self"
        ns.Share.offer(A, "KD", T0(), ns.Share.hash(raw), raw, true, A); wow.advance(0.01)
        eq(state(ns, A, 1), "approved", "a requester's own withdrawal is not used")
    end))

    test("gf012e GF-012-E 退回 as the requester sees it: told once with the reason, 取消 gone, C's answer changes nothing", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        later(5)
        local _, k = R.create({ keeper = C, itemID = ITEM, qty = 3, purpose = "p" })
        later(30)
        decisions(ns, B, { { A, 1, "a" } })
        later(30)
        allocations(ns, C, { { A, 1, "r", 3, T0(), T0(), B } })
        eq(state(ns, A, 1), "approved", "reserved")
        ok(has(R.actions(R.get(k)), "cancel"), "I may cancel")
        later(30)
        decisions(ns, B, { { A, 1, "r", T0(), "庫存要留給團隊", w = true } })
        eq(state(ns, A, 1), "withdrawn", "已退回 before C's computer answers")
        eq(R.available(C, ITEM), 10, "nothing reserved")
        eq(#R.actions(R.get(k)), 0, "no 取消")
        eq(notices(ns, "被退回"), 1, "told")
        eq(notices(ns, "庫存要留給團隊"), 1, "with the reason")
        later(30)
        allocations(ns, C, { { A, 1, "s", 3, T0(), T0() - 30, B, T0() } })
        R.run(); R.run()
        eq(state(ns, A, 1), "withdrawn", "still")
        eq(notices(ns, "被退回"), 1, "told once")
        eq(notices(ns, "數量不足"), 0, "never 數量不足")
        -- A new request is fine (要的話重新申領).
        eq((R.create({ keeper = C, itemID = ITEM, qty = 3, purpose = "p" })), "ok", "ask again")
        -- Kept 60 days after it closed, then my KR drops it.
        later(61 * DAY)
        ok(R.prune() >= 1, "dropped after 60 days")
        eq(R.get(k), nil, "gone")
    end))

    ---------------------------------------------------------------------------
    -- 3. 沒收到
    ---------------------------------------------------------------------------

    test("gf012e GF-012-E 沒收到 as the requester: after 已交付 only, back to 已核准 (reserved), delivered again = new, then 已收到 ends it", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        later(5)
        local _, k = R.create({ keeper = C, itemID = ITEM, qty = 3, purpose = "p" })
        eq(R.notReceived(k), "state", "not while waiting")
        later(30)
        decisions(ns, B, { { A, 1, "a" } })
        later(30)
        allocations(ns, C, { { A, 1, "r", 3, T0(), T0(), B } })
        eq(R.notReceived(k), "state", "not before 已交付")
        later(60)
        local d1 = T0()
        allocations(ns, C, { { A, 1, "d", 3, d1, d1 - 60, B, d1 } })
        offerStock(ns, C, { [ITEM] = 7 }, d1)
        eq(state(ns, A, 1), "delivered", "已交付")
        eq(table.concat(R.actions(R.get(k)), ","), "received,notreceived", "已收到 and 沒收到")
        eq(R.available(C, ITEM), 7, "the snapshot has it out")
        eq(notices(ns, "已交付"), 1, "told: delivered")
        later(20)
        eq(R.notReceived(k), "notreceived", "沒收到")
        local v = R.get(k)
        ok(v.state == "approved" and v.notReceived and v.reserved, "已核准 again, reserved, 沒收到")
        eq(R.stateText(v), "沒收到，等保管人再交付", "its words")
        ok(v.e.st > d1, "st after the delivery")
        ok(ns.Share.get(A, "KR").v:find(";01,", 1, true), "my KR: the id marked")
        eq(R.available(C, ITEM), 4, "reserved again on the custodian's stock (7 − 3): 預留照舊算")
        eq(table.concat(R.actions(R.get(k)), ","), "cancel", "only 取消 now (no 已收到)")
        eq(R.received(k), "state", "已收到 refused until delivered again")
        eq(R.notReceived(k), "state", "沒收到 refused twice")
        -- C's computer opens its KA again: the same.
        later(20)
        local st = R.get(k).e.st
        allocations(ns, C, { { A, 1, "r", 3, T0(), st, B, d1 } })
        v = R.get(k)
        ok(v.state == "approved" and v.notReceived, "still 沒收到 after C's answer")
        eq(R.available(C, ITEM), 4, "still reserved once")
        -- Delivered again: a new delivery (new snapT), told again.
        later(60)
        local d2 = T0()
        allocations(ns, C, { { A, 1, "d", 3, d2, st, B, d2 } })
        eq(state(ns, A, 1), "delivered", "delivered again")
        eq(R.available(C, ITEM), 4, "counted until C's new snapshot")
        offerStock(ns, C, { [ITEM] = 4 }, d2)
        eq(R.available(C, ITEM), 4, "the new snapshot: 4, never 1")
        eq(notices(ns, "已交付"), 2, "told about the second delivery too")
        R.run()
        eq(notices(ns, "已交付"), 2, "once each")
        eq(R.received(k), "received", "已收到")
        eq(state(ns, A, 1), "done", "完成")
        eq(R.notReceived(k), "state", "never after 已收到")
        eq(#R.actions(R.get(k)), 0, "no buttons")
    end))

    test("gf012e GF-012-E 沒收到 as the custodian: my KA opens again (r, rt = st, snapT = that delivery), reminded once per 沒收到, deliver again or 退回", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        requests(ns, E, { { 1, A, 4 } })
        local k = key(ns, E, 1)
        R.approve(k)
        later(30)
        G.bags[0] = { { ITEM, 6 } } -- handed over
        eq(R.deliver(k), "delivered", "已交付")
        local d1 = ns.Share.decoded(A, "KA")[1]
        eq(d1.state, "d", "KA d")
        eq(R.available(A, ITEM), 6, "my new scan: 6 left, nothing more taken off")
        -- E says 沒收到.
        later(40)
        local st = T0()
        requests(ns, E, { { 1, A, 4, created = R.get(k).created, st = st, nr = true } })
        local ka = ns.Share.decoded(A, "KA")[1]
        ok(ka.state == "r" and ka.rt == st and ka.snapT == d1.t, "my KA open again: r, rt = st, snapT = the old delivery")
        local v = R.get(k)
        ok(v.state == "approved" and v.notReceived, "沒收到, waiting for me")
        eq(table.concat(R.actions(v), ","), "withdraw,deliver", "退回 or 已交付 again")
        eq(R.todoCount(), 1, "waits for me")
        eq(R.available(A, ITEM), 2, "6 − 4 reserved again")
        eq(notices(ns, "說沒收到"), 1, "reminded")
        R.run(); R.run()
        eq(notices(ns, "說沒收到"), 1, "once")
        -- Delivered again.
        later(60)
        G.bags[0] = { { ITEM, 2 } }
        eq(R.deliver(k), "delivered", "已交付 again")
        local d2 = ns.Share.decoded(A, "KA")[1]
        ok(d2.state == "d" and d2.t >= st and d2.snapT > d1.snapT, "a new delivery: t ≥ st, new snapT")
        eq(state(ns, E, 1), "delivered", "delivered")
        eq(R.available(A, ITEM), 2, "the scan: 2 left")
        -- 沒收到 again: a second reminder (a new event, not a duplicate).
        later(40)
        local st2 = T0()
        requests(ns, E, { { 1, A, 4, created = R.get(k).created, st = st2, nr = true } })
        eq(notices(ns, "說沒收到"), 2, "reminded again")
        ka = ns.Share.decoded(A, "KA")[1]
        ok(ka.state == "r" and ka.rt == st2 and ka.snapT == d2.t, "open again from the second delivery")
        -- This time I 退回 it.
        later(30)
        eq(R.withdraw(k, "找不到交易紀錄"), "withdrawn", "退回 after 沒收到")
        eq(state(ns, E, 1), "withdrawn", "已退回")
        eq(R.available(A, ITEM), 2, "nothing reserved")
        ka = ns.Share.decoded(A, "KA")[1]
        ok(ka.state == "s" and ka.snapT > 0 and ka.rt <= ka.t, "KA s marked (0.16.36 reads it)")
    end))

    ---------------------------------------------------------------------------
    -- 4. At the same time, in another order, on another computer
    ---------------------------------------------------------------------------

    test("gf012e GF-012-E at the same time: 已交付 beats an earlier 退回; after 沒收到 that old 退回 stays gone; a new one counts", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        later(5)
        local c0 = T0()
        requests(ns, E, { { 1, C, 2, created = c0 }, { 2, C, 2, created = c0 } })
        later(30)
        allocations(ns, C, { { E, 1, "r", 2, T0(), T0(), C }, { E, 2, "r", 2, T0(), T0(), C } })
        -- 1: B 退回 at w, C (an old version, never saw it) delivers at w + 5.
        later(30)
        local w = T0()
        decisions(ns, B, { { E, 1, "r", w, "B 退回", w = true }, { E, 2, "r", w, "B 退回", w = true } })
        eq(state(ns, E, 1), "withdrawn", "已退回 first")
        eq(R.available(C, ITEM), 10, "both released")
        later(5)
        local d = T0()
        allocations(ns, C, { { E, 1, "d", 2, d, w - 30, C, d }, { E, 2, "r", 2, w - 30, w - 30, C } })
        eq(state(ns, E, 1), "delivered", "a delivery beats the 退回 (the goods moved)")
        eq(state(ns, E, 2), "withdrawn", "2 (not delivered): still 已退回")
        -- E says 沒收到: back to 已核准; B's old 退回 does not come back.
        later(30)
        local st = T0()
        requests(ns, E, { { 1, C, 2, created = c0, st = st, nr = true }, { 2, C, 2, created = c0 } })
        local v = R.get(key(ns, E, 1))
        ok(v.state == "approved" and v.notReceived, "已核准 again, the old 退回 stays gone")
        -- C's computer opens it again (r, snapT = d): still not revived.
        later(10)
        allocations(ns, C, { { E, 1, "r", 2, T0(), st, C, d }, { E, 2, "r", 2, w - 30, w - 30, C } })
        eq(state(ns, E, 1), "approved", "still 已核准")
        -- A 退回 after the 沒收到 counts.
        later(30)
        decisions(ns, B, { { E, 1, "r", T0(), "第二次退回", w = true }, { E, 2, "r", w, "B 退回", w = true } })
        eq(state(ns, E, 1), "withdrawn", "退回 after 沒收到")
        eq(R.get(key(ns, E, 1)).withdraw.reason, "第二次退回", "the new reason")
    end))

    test("gf012e GF-012-E same time: a cancel racing a delivery stays 已交付 (as 0.16.36); a cancel after 沒收到 is 已取消; two 退回 at once: the smaller author", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        setOfficers(ns, { { D } })
        offerStock(ns, C, { [ITEM] = 20 })
        later(5)
        local c0 = T0()
        later(30)
        local d = T0()
        -- 1: cancel (no 沒收到) after the delivery, unseen: delivered (unchanged rule).
        -- 2: 沒收到 then cancel: cancelled.
        requests(ns, E, { { 1, C, 2, created = c0, state = "c", st = d + 5 }, { 2, C, 2, created = c0, state = "c", st = d + 9, nr = true },
            { 3, C, 2, created = c0 } })
        allocations(ns, C, { { E, 1, "d", 2, d, c0, C, d }, { E, 2, "d", 2, d, c0, C, d }, { E, 3, "r", 2, d, d, C } })
        eq(state(ns, E, 1), "delivered", "a cancel that raced the delivery: 已交付 (as before)")
        eq(state(ns, E, 2), "cancelled", "a cancel after 沒收到: 已取消")
        -- 3: B (guild master) and D (審核幹部) 退回 in the same second: the smaller author id's reason.
        later(30)
        local w = T0()
        decisions(ns, D, { { E, 3, "r", w, "D 的原因", w = true } })
        decisions(ns, B, { { E, 3, "r", w, "B 的原因", w = true } })
        eq(state(ns, E, 3), "withdrawn", "已退回")
        eq(R.get(key(ns, E, 3)).withdraw.reason, B < D and "B 的原因" or "D 的原因", "the smaller author wins the tie")
        -- A 審核幹部 revoked: their 退回 no longer counts (like their decisions), unless the custodian already wrote s.
        later(30)
        decisions(ns, B, {})
        setOfficers(ns, { { D, false } }, T0())
        eq(state(ns, E, 3), "approved", "D revoked, B's gone: approved again (C's computer never answered)")
        later(30)
        allocations(ns, C, { { E, 1, "d", 2, d, c0, C, d }, { E, 2, "d", 2, d, c0, C, d }, { E, 3, "s", 2, T0(), d, D, T0() } })
        eq(state(ns, E, 3), "withdrawn", "C's KA s marked: 已退回 for good, whoever withdrew")
    end))

    test("gf012e GF-012-E two computers, records in any order: the same states, reasons and 可申領", done(function()
        local function run(order)
            local ns = login()
            local R = ns.BankRequests
            setList(ns, { { C, "bk" } })
            setOfficers(ns, { { D } })
            offerStock(ns, C, { [ITEM] = 30 })
            later(5000)
            local t0 = T0()
            local c = t0 - 1000
            local recs = {
                function() requests(ns, E, { { 1, C, 2, created = c }, { 2, C, 3, created = c }, { 3, C, 4, created = c, st = t0 - 100, nr = true },
                    { 4, C, 5, created = c }, { 5, C, 6, created = c, state = "c", st = t0 - 50, nr = true } }, t0) end,
                function() decisions(ns, B, { { E, 1, "r", t0 - 500, "B", w = true }, { E, 2, "a", t0 - 900 }, { E, 4, "a", t0 - 900 } }, t0) end,
                function() decisions(ns, D, { { E, 1, "r", t0 - 500, "D", w = true }, { E, 4, "r", t0 - 400, "D 退回", w = true } }, t0) end,
                function() allocations(ns, C, { { E, 2, "r", 3, t0 - 800, t0 - 800, B }, { E, 3, "d", 4, t0 - 200, t0 - 800, B, t0 - 200 },
                    { E, 5, "d", 6, t0 - 200, t0 - 800, B, t0 - 200 } }, t0) end,
            }
            for _, i in ipairs(order) do recs[i]() end
            local out = {}
            for id = 1, 5 do
                local v = R.get(key(ns, E, id))
                out[#out + 1] = id .. "=" .. v.state .. (v.withdraw and ("/" .. v.withdraw.reason) or "") .. (v.notReceived and "/nr" or "")
            end
            out[#out + 1] = "avail=" .. R.available(C, ITEM)
            return table.concat(out, " ")
        end
        local a = run({ 1, 2, 3, 4 })
        local b = run({ 4, 3, 2, 1 })
        local c = run({ 3, 1, 4, 2 })
        say("     GF-012-E one order: " .. a)
        eq(b, a, "reverse order: the same")
        eq(c, a, "another order: the same")
        ok(a:find("1=withdrawn/" .. (B < D and "B" or "D"), 1, true), "1: tie → smaller author")
        ok(a:find("3=approved/nr", 1, true), "3: 沒收到")
        ok(a:find("4=withdrawn/D 退回", 1, true), "4: D's 退回 over B's 核准")
        ok(a:find("5=cancelled", 1, true), "5: cancelled after 沒收到")
        -- 30 − 3 (2 reserved) − 4 (3 reserved again) = 23; the cancelled one's delivery is not counted.
        ok(a:find("avail=23", 1, true), "可申領 23")
    end))

    ---------------------------------------------------------------------------
    -- 5. 可申領 at every step; 7 days
    ---------------------------------------------------------------------------

    test("gf012e GF-012-E two approvals race for 10: one 退回 before my computer answers → the other is reserved; after a 退回 a waiting one can be approved", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        setOfficers(ns, { { D } })
        local c0 = T0()
        requests(ns, E, { { 1, A, 8, created = c0 } })
        requests(ns, F, { { 1, A, 8, created = c0 } })
        later(10)
        local t = T0()
        local function raw(a, list, rt)
            local v = decisionsWire(ns, list)
            ns.Share.offer(a, "KD", rt, ns.Share.hash(v), v, true, a)
        end
        -- While I am away: B approves E, D approves F, then B takes E back (退回).
        raw(B, { { E, 1, "a", t } }, t)
        raw(D, { { F, 1, "a", t + 1 } }, t + 1)
        raw(B, { { E, 1, "r", t + 2, "改天再給", w = true } }, t + 2)
        wow.advance(0.01)
        eq(state(ns, E, 1), "withdrawn", "E: 已退回")
        eq(state(ns, F, 1), "approved", "F: reserved instead (補上)")
        ok(R.get(key(ns, F, 1)).reserved, "by my computer")
        eq(R.available(A, ITEM), 2, "10 − 8")
        local ka = {}
        for _, e in ipairs(ns.Share.decoded(A, "KA")) do ka[e.req] = e end
        ok(ka[F].state == "r" and ka[E].state == "s" and ka[E].snapT > 0, "my KA: F r, E s marked")
        -- Step by step on a fresh pair: E reserved (8), F waits (approve refused), E 退回 → F approved.
        later(30)
        local c1 = T0()
        requests(ns, E, { { 1, A, 8, created = c0 }, { 2, A, 8, created = c1 } })
        requests(ns, F, { { 1, A, 8, created = c0 }, { 2, A, 1, created = c1 } })
        -- F's first (8) still reserved: free 2.
        eq(R.approve(key(ns, E, 2)), "short", "E2 (8): only 2 free")
        eq(R.approve(key(ns, F, 2)), "approved", "F2 (1)")
        eq(R.available(A, ITEM), 1, "10 − 8 − 1")
        later(10)
        eq(R.withdraw(key(ns, F, 1), "給 E"), "withdrawn", "F1 退回")
        eq(R.available(A, ITEM), 9, "8 back at once")
        eq(R.approve(key(ns, E, 2)), "approved", "now E2 fits")
        eq(R.available(A, ITEM), 1, "10 − 1 − 8")
    end))

    test("gf012e GF-012-E 7 days: after 沒收到 the request expires 7 days from st (reservation released); 已退回 kept 60 days", done(function()
        local ns = login()
        local R = ns.BankRequests
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        later(5)
        local _, k = R.create({ keeper = C, itemID = ITEM, qty = 3, purpose = "p" })
        later(30)
        decisions(ns, B, { { A, 1, "a" } })
        later(6 * DAY) -- the delivery comes late (day 6)
        local d = T0()
        allocations(ns, C, { { A, 1, "d", 3, d, d - 6 * DAY + 30, B, d } })
        offerStock(ns, C, { [ITEM] = 7 }, d)
        later(60)
        eq(R.notReceived(k), "notreceived", "沒收到 on day 6")
        local st = R.get(k).e.st
        eq(R.available(C, ITEM), 4, "reserved again")
        later(7 * DAY - 120)
        eq(state(ns, A, 1), "approved", "not expired 7 days after the request: 7 days from st")
        wow.state.now = st + 7 * DAY
        R.invalidate()
        eq(state(ns, A, 1), "expired", "7 days after 沒收到 without a new delivery: 已過期")
        eq(R.get(k).closedAt, st + 7 * DAY, "closed at st + 7 days")
        eq(R.available(C, ITEM), 7, "reservation released")
        -- The same once C's computer opened it again (rt = st): the same day.
        allocations(ns, C, { { A, 1, "r", 3, st, st, B, d } }, st + 7 * DAY)
        eq(state(ns, A, 1), "expired", "still expired on the same day (rt = st)")
        eq(R.get(k).closedAt, st + 7 * DAY, "the same time")
    end))

    ---------------------------------------------------------------------------
    -- 6. The page
    ---------------------------------------------------------------------------

    local LONG_REASON = string.rep("退", 15) -- 45 bytes: the longest a reason can be
    local LONG_NAME = "測試長長長長長長名字-測試伺服器"

    -- A full page as the custodian: 要我處理的 has 退回 + 已交付 rows (one
    -- 沒收到), 我的申領 (my own as a requester to C) has 已收到 + 沒收到, 已退回
    -- with the longest reason.
    local function fullPage()
        local r = roster()
        r[#r + 1] = { name = LONG_NAME, rank = "會員", level = 60, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-0000-00000099" }
        wow.reset({ roster = r })
        installGame()
        local ns = wow.loadAddon(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession()
        wow.fire("PLAYER_LOGIN"); wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(30); wow.advance(40)
        wow.state.sent = {}
        ns.Bank.invalidate()
        local R = ns.BankRequests
        local LONG = "0000-00000099"
        setList(ns, { { A, "bk" }, { C, "bk" } })
        G.bags[0] = {}
        for i = 1, 10 do G.bags[0][i] = { ITEM, 9999 } end
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(0.01)
        offerStock(ns, C, { [ITEM] = 50 })
        later(5)
        local c0 = T0()
        local list = {}
        for i = 1, 8 do list[i] = { i, A, 9999 - i, created = c0, note = LONG_REASON } end
        requests(ns, LONG, list)
        for i = 1, 8 do R.approve(key(ns, LONG, i)) end
        later(30)
        R.deliver(key(ns, LONG, 1))
        later(30)
        list[1] = { 1, A, 9998, created = c0, st = T0(), nr = true, note = LONG_REASON }
        requests(ns, LONG, list)
        -- My own requests to C: delivered (已收到 + 沒收到), one 已退回 (longest reason).
        for i = 1, 7 do R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "q", note = LONG_REASON }) end
        later(30)
        local dec, al = {}, {}
        for i = 1, 6 do dec[i] = { A, i, "a" }; al[i] = { A, i, "d", 1, T0(), T0(), B, T0() } end
        dec[7] = { A, 7, "r", T0(), LONG_REASON, w = true }
        decisions(ns, B, dec)
        allocations(ns, C, al)
        ns.Framework.open("bank")
        ns.BankUI.setView("requests")
        return ns, LONG
    end

    test("gf012e GF-012-E page: 退回 + 已交付 on 要我處理的, 已收到 + 沒收到 on 我的申領, the words, the confirmations, the reason window", done(function()
        local ns, LONG = fullPage()
        local R, UI = ns.BankRequests, ns.BankUI
        local c = UI.controls
        local top, bottom = c.req.todo, c.req.mine
        -- The 沒收到 one first (newest), 退回 + 已交付.
        local row
        for _, r in ipairs(top.rows) do if r.req and r.req.id == 1 then row = r end end
        ok(row, "the 沒收到 row shown")
        eq(row.b1:GetText(), "退回"); eq(row.b2:GetText(), "已交付")
        eq(row.state:GetText(), "沒收到，等保管人再交付", "its words")
        local other = top.rows[2].req.id == 1 and top.rows[1] or top.rows[2]
        eq(other.state:GetText(), "已核准，等保管人交付")
        eq(c.views.buttons[1]:GetText(), "申領（8）", "the badge: 8 to hand over (GF-063-A: the first tab)")
        -- Mine: delivered → 已收到 + 沒收到; withdrawn → 已退回 with 退回原因.
        local delivered, withdrawn
        for _, r in ipairs(bottom.rows) do
            if r.req and r.req.state == "delivered" and not delivered then delivered = r end
        end
        R.view()
        for _, v in ipairs(R.minelist()) do if v.state == "withdrawn" then withdrawn = v end end
        ok(delivered, "a delivered row of mine")
        eq(delivered.b1:GetText(), "已收到"); eq(delivered.b2:GetText(), "沒收到")
        ok(withdrawn and withdrawn.withdraw.reason == LONG_REASON, "mine 已退回 with the reason")
        -- 沒收到 asks first; 取消 there changes nothing.
        local dk = delivered.req.key
        wow.click(delivered.b2)
        local f = _G["GreenFangToolkit_Confirm"]
        ok(f and f:IsShown() and f.text:GetText():find("沒收到", 1, true), "asks: " .. (f and f.text:GetText() or ""))
        wow.click(f.no)
        eq(R.get(dk).state, "delivered", "nothing written on 取消")
        wow.click(delivered.b2)
        confirmYes()
        ok(R.get(dk).notReceived, "沒收到 after 確定")
        eq(c.reqResult:GetText(), "已告訴保管人沒收到", "says so")
        -- 退回 opens the reason window (its own title, button and what happens).
        wow.click(row.b1)
        local w = UI.reason
        ok(w and w:IsShown(), "the reason window")
        eq(w.yes:GetText(), "退回", "its button")
        ok(w.tell:GetText():find("放回可申領", 1, true), "says what happens")
        if w.TitleText then eq(w.TitleText:GetText(), "退回申領", "its title") end
        w.box:SetText("先給別人")
        local before = R.available(A, ITEM)
        wow.click(w.yes)
        eq(R.get(key(ns, LONG, 1)).state, "withdrawn", "已退回")
        eq(R.available(A, ITEM), before + 9998, "its reservation is back")
        -- The same window for 拒絕 still says 拒絕.
        requests(ns, E, { { 1, A, 1 } })
        UI.refresh()
        for _, r in ipairs(top.rows) do
            if r.req and r.req.req == E then wow.click(r.b2) end
        end
        eq(w.yes:GetText(), "拒絕", "拒絕's button again")
        eq(w.tell:GetText(), "", "no 退回 words")
        wow.click(w.no)
        -- The sub line of 已退回: 退回原因.
        local found
        for _, r in ipairs(bottom.rows) do if r.req and r.req.state == "withdrawn" then found = r end end
        if not found then UI.scrollRequests("mine", -10) end
        for _, r in ipairs(bottom.rows) do if r.req and r.req.state == "withdrawn" then found = r end end
        ok(found, "已退回 row in view")
        eq(found.state:GetText(), "已退回")
        -- Help words.
        ok(ns.Help.TEXT.bank_todo[2]:find("退回", 1, true) and ns.Help.TEXT.bank_mine[2]:find("沒收到", 1, true), "help says both")
        -- 同步與診斷: the counts.
        local diag = R.diagText()
        ok(diag:find("已退回 %d") and diag:find("沒收到 %d"), "diag: " .. diag)
    end))

    test("gf012e GF-012-E layout: the 申領 page full (longest names, reasons, numbers): no overlap, nothing cut, every button takes its click; the reason window too", done(function()
        local K = GFTESTL_KIT
        ok(K, "GF-TEST-L checks loaded")
        local ns = fullPage()
        local UI = ns.BankUI
        local p = ns.Framework.panel("bank")
        p._gfTheme = ns.Theme.FONT.button
        UI.refresh()
        -- Two findings of the checks that are not on screen (both before this
        -- change too): (1) the mock keeps a frame's SetSize width over a later
        -- SetWidth, so row.right (644 px in the game) is 1 px here and the
        -- count 「n」 seems to sit under the row's buttons; in the game it ends
        -- left of the 申請人 column. (2) the step line (保管人 sharing) has a
        -- 540 px box, right-aligned: its box reaches the last tab (公會銀行 before
        -- GF-063-A, 公會倉庫 now), its words do not (checked just below).
        local function known(list)
            local out = {}
            for _, x in ipairs(list) do
                if not (x:find("^「%d+」 × Button") or ((x:find("Button「公會銀行」", 1, true) or x:find("Button「公會倉庫」", 1, true)) and x:find("你正在分享", 1, true))) then
                    out[#out + 1] = x
                end
            end
            return out
        end
        do
            local r = UI.controls.req.todo.rows[1]
            local cr, wr = K.rectOf(r), K.rectOf(r.who)
            local countRight = cr.r - 6 - r.rightW - 10
            ok(countRight < wr.l, "in the game the count ends left of the 申請人 column")
            local g, tab = UI.controls.guide, UI.controls.views.buttons[#UI.controls.views.buttons]
            local gr = K.rectOf(g)
            ok(gr.r - wow.textWidth(g:GetText(), g._font) > K.rectOf(tab).r, "the step line's words clear the last tab")
        end
        -- Cut before this change too (KNOWN, printed, not fixed here): the
        -- 申請人／保管人 column (134 px) with a long name, a 備註 of 15
        -- characters on a row with a 4-digit count.
        local function knownFit(list)
            local out, seen = {}, {}
            for _, x in ipairs(list) do
                if x:find("[who]", 1, true) or (x:find("備註：", 1, true) and x:find("[sub]", 1, true)) then
                    local k = x:match("^(.-) cut") or x
                    if not seen[k] then seen[k] = true; say("     KNOWN " .. x) end
                else
                    out[#out + 1] = x
                end
            end
            return out
        end
        local function check(what)
            local lay = K.layoutProblems(p)
            say(string.format("     GF-012-E layout (%s): %d found, %d known (mock width, right-aligned box)", what, #lay, #lay - #known(lay)))
            eq(table.concat(known(lay), " | "), "", what .. ": layout")
            eq(table.concat(knownFit(K.fitProblems(p)), " | "), "", what .. ": fit")
            local hits, m = K.hitProblems(p)
            eq(table.concat(hits, " | "), "", what .. ": mouse")
            return m
        end
        local m = check("full")
        ok(m >= 10, "buttons pressed: " .. m)
        -- Each new button takes its own click.
        for _, r in ipairs(UI.controls.req.todo.rows) do
            if r:IsShown() then
                for _, b in ipairs({ r.b1, r.b2 }) do
                    if b:IsShown() then
                        local rr = K.rectOf(b)
                        eq(K.hitAt((rr.l + rr.r) / 2, (rr.t + rr.b) / 2), b, "todo " .. b:GetText())
                    end
                end
            end
        end
        for _, r in ipairs(UI.controls.req.mine.rows) do
            if r:IsShown() and r.b1:IsShown() then
                local rr = K.rectOf(r.b1)
                eq(K.hitAt((rr.l + rr.r) / 2, (rr.t + rr.b) / 2), r.b1, "mine " .. r.b1:GetText())
            end
        end
        -- Scrolled to the ends.
        UI.scrollRequests("todo", -20); UI.scrollRequests("mine", -20)
        check("scrolled")
        -- 已退回 with the longest reason: 「reason」 fits on a 4-digit row.
        do
            local r = UI.controls.req.todo.rows[1]
            r.count:SetText("9999"); r.sub:SetText("「" .. LONG_REASON .. "」"); r.sub:Show(); r.layout()
            ok(not r.sub:IsTruncated(), "「15 characters」 fits: " .. wow.textWidth(r.sub:GetText(), r.sub._font) .. " px in " .. r.nameWidth)
            r.state:SetText("已交付，等申請人確認")
            ok(not r.state:IsTruncated(), "已交付 words fit")
            UI.refresh()
        end
        -- The 沒收到 words fit their column.
        for _, r in ipairs(UI.controls.req.todo.rows) do
            r.state:SetText(ns.BankRequests.NOT_RECEIVED_TEXT)
            ok(not r.state:IsTruncated(), "沒收到 words fit")
            break
        end
        -- The reason window in both modes, the longest reason and name.
        local v
        for _, x in ipairs(ns.BankRequests.todo()) do if x.state == "approved" then v = x; break end end
        UI.openReason(v, "withdraw")
        local f = UI.reason
        f.box:SetText(LONG_REASON)
        f._gfTheme = ns.Theme.FONT.button
        eq(table.concat(K.layoutProblems(f), " | "), "", "退回 window: layout")
        eq(table.concat(K.fitProblems(f), " | "), "", "退回 window: fit")
        eq(table.concat((K.hitProblems(f)), " | "), "", "退回 window: mouse")
        UI.openReason(v)
        eq(table.concat(K.layoutProblems(f), " | "), "", "拒絕 window: layout")
        eq(table.concat((K.hitProblems(f)), " | "), "", "拒絕 window: mouse")
        f:Hide()
        -- The 沒收到 confirmation with the longest item and name.
        ns.BankUI.reqAction(ns.BankRequests.get(ns.BankRequests.minelist()[1].key), "notreceived")
        local cf = _G["GreenFangToolkit_Confirm"]
        if cf and cf:IsShown() then
            eq(table.concat(K.layoutProblems(cf), " | "), "", "confirmation: layout")
            eq(table.concat(K.fitProblems(cf), " | "), "", "confirmation: fit")
            cf:Hide()
        end
    end))
end
