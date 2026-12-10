-- GF-037-A: a guild listing changed (續期／修改／天數) more than an hour after
-- it was made used to end past createdAt + 30 days + 1 hour, and every
-- receiver threw away the author's whole L snapshot. The sender now puts
-- max(createdAt, end - 30 days) in the createdAt field (same 9 fields); the
-- receiving rule is unchanged.
-- Offline only (made-up names and items); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareLogin, shareFrom, PEER, A_PEER = T.shareLogin, T.shareFrom, T.PEER, T.A_PEER

    local DAY = 86400
    local ITEM, ITEM2, ITEM3 = 2589, 2592, 2770

    local function installItems()
        local known = { [ITEM] = "測試礦", [ITEM2] = "測試皮", [ITEM3] = "測試布" }
        GetItemInfo = function(id)
            if not known[id] then return nil end
            return known[id], "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. known[id] .. "]|h|r", 1, 1, 1, "商品", "", 20, "",
                134939, 0, 7, 7, 0
        end
        C_Item = {
            GetItemIconByID = function(id) return known[id] and 134939 or nil end,
            GetItemNameByID = function(id) return known[id] end,
            RequestLoadItemDataByID = function() end,
            IsItemDataCachedByID = function(id) return known[id] ~= nil end,
            DoesItemExistByID = function() return true end,
        }
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            GetItemInfo, C_Item = nil, nil
            if not okRun then error(err, 0) end
        end
    end
    local function login()
        local ns = shareLogin()
        installItems()
        wow.advance(70) -- Supply.start (L.start)
        return ns
    end
    local function post(ns, o)
        o = o or {}
        local l, why = ns.SupplyListings.create({ itemID = o.itemID or ITEM, direction = o.direction or "need",
            category = "material", quantity = o.quantity or 5, days = o.days or 30, note = o.note })
        ok(l, "posted: " .. tostring(why))
        return l
    end

    -- The receiving rule of 0.16.55 and earlier, copied from L.decode as it
    -- was (f3c89a0): any listing out of range rejects the whole value.
    local function oldDecode(ns, v)
        local Share = ns.Share
        local unb36 = Share.unb36
        local function unesc(x) return (x:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
        local byCode = {}
        for _, c in ipairs(ns.SupplyListings.CATEGORIES) do byCode[c.code] = c end
        if type(v) ~= "string" or #v > 2400 then return nil end
        local list, ids, pairsSeen = {}, {}, {}
        if v == "" then return list end
        local function bad() return nil end
        for item in (v .. ","):gmatch("([^,]*),") do
            local f = {}
            for x in (item .. "."):gmatch("([^.]*)%.") do f[#f + 1] = x end
            if #f ~= 9 then return bad() end
            local id, dir, cat = unb36(f[1]), f[2], byCode[f[3]]
            local itemID, qty, created, expires, rev = unb36(f[4]), unb36(f[5]), unb36(f[6]), unb36(f[7]), unb36(f[8])
            if not (id and cat and itemID and qty and created and expires and rev) then return bad() end
            if dir ~= "n" and dir ~= "o" then return bad() end
            if itemID <= 0 or itemID > 10000000 or qty < 1 or qty > 999 or id < 1 or ids[id] then return bad() end
            if created < Share.EPOCH or expires <= created or expires > created + 30 * 86400 + 3600 then return bad() end
            local note = unesc(f[9])
            if note:find("[%z\1-\31\127|]") or ns.SupplyListings.chars(note) > 40 then return bad() end
            local direction = dir == "n" and "need" or "offer"
            local pairKey = itemID .. direction
            if pairsSeen[pairKey] then return bad() end
            ids[id], pairsSeen[pairKey] = true, true
            list[#list + 1] = { id = id, direction = direction, category = cat.key, itemID = itemID, quantity = qty,
                createdAt = created, expiresAt = expires, rev = rev, note = note }
            if #list > 10 then return bad() end
        end
        return list
    end
    local function ownL(ns)
        wow.advance(5)
        local rec = ns.Share.get(ns.Share.selfAuthor(), "L")
        ok(rec, "own L record")
        return rec and rec.v
    end
    local function byID(list, id)
        for _, l in ipairs(list or {}) do if l.id == id then return l end end
    end
    -- One listing in the old (0.16.55) wire form, createdAt as stored.
    local function oldItem(ns, l)
        local b36 = ns.Share.b36
        return table.concat({ b36(l.id), l.direction == "need" and "n" or "o", "m", b36(l.itemID), b36(l.quantity),
            b36(l.createdAt), b36(l.expiresAt), b36(l.rev or 1), "" }, ".")
    end
    local function vFrom(ns, a, t, v)
        return "S1~V~" .. a .. "~L~" .. ns.Share.b36(t) .. "~" .. ns.Share.hash(v) .. "~" .. v
    end

    ---------------------------------------------------------------------------
    -- Sender: the old receiving rule always holds
    ---------------------------------------------------------------------------

    test("GF-037-A 續期 16 days in: a 0.16.55 receiver keeps the whole snapshot", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local l1 = post(ns, { days = 30 })
        local l2 = post(ns, { itemID = ITEM2, days = 30 }) -- still running on day 16
        local created = l1.createdAt
        wow.state.now = wow.state.now + 16 * DAY
        local r = L.renew(l1.id, 30)
        ok(r, "renewed")
        eq(l1.createdAt, created, "own createdAt kept (我的刊登 unchanged)")
        ok(l1.expiresAt > created + 30 * DAY + 3600, "the case: end past createdAt + 30 days + 1 hour")
        local v = ownL(ns)
        local old = oldDecode(ns, v)
        ok(old, "0.16.55 rule accepts the snapshot")
        eq(#old, 2, "both listings")
        local o1 = byID(old, l1.id)
        eq(o1.expiresAt, l1.expiresAt, "end as renewed")
        eq(o1.createdAt, l1.expiresAt - 30 * DAY, "start moved up just enough")
        eq(byID(old, l2.id).createdAt, l2.createdAt, "the other listing untouched")
        eq(#L.decode(nil, v), 2, "the new rule agrees")
    end))

    test("GF-037-A 修改 two hours in, and 7→30 天 on day 2: still accepted by the old rule", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local l1 = post(ns, { days = 30 })
        local l2 = post(ns, { itemID = ITEM2, days = 7 })
        wow.state.now = wow.state.now + 2 * 3600
        ok(L.update(l1.id, { quantity = 7, note = "改數量" }), "修改")
        local v = ownL(ns)
        ok(oldDecode(ns, v), "修改: accepted")
        eq(byID(oldDecode(ns, v), l1.id).quantity, 7, "the change reaches the old client")
        wow.state.now = wow.state.now + 2 * DAY
        ok(L.update(l2.id, { quantity = 5, days = 30 }), "天數 7→30")
        v = ownL(ns)
        local old = oldDecode(ns, v)
        ok(old, "天數變更: accepted")
        eq(#old, 2, "both listings")
        -- renewing again and again never breaks it
        for _ = 1, 3 do
            wow.state.now = wow.state.now + 20 * DAY
            ok(L.renew(l1.id, 30), "renew again")
            ok(L.renew(l2.id, 30), "renew again")
            ok(oldDecode(ns, ownL(ns)), "accepted after another renewal")
        end
    end))

    test("GF-037-A an unchanged listing goes out byte for byte as before", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local l1 = post(ns, { days = 30 })
        local l2 = post(ns, { itemID = ITEM2, days = 3, note = "a.b,c" })
        local list = { l1, l2 }
        table.sort(list, function(x, y) return x.id < y.id end)
        local v = L.encode({ l1, l2 })
        local b36 = ns.Share.b36
        local want = {}
        for _, l in ipairs(list) do
            want[#want + 1] = table.concat({ b36(l.id), "n", "m", b36(l.itemID), b36(l.quantity), b36(l.createdAt),
                b36(l.expiresAt), b36(l.rev or 1), ((l.note or ""):gsub("[%%.,]", function(c) return string.format("%%%02X", c:byte()) end)) }, ".")
        end
        eq(v, table.concat(want, ","), "same 9 fields, createdAt as stored")
        eq(L.wireStart(l1), l1.createdAt, "wireStart = createdAt when nothing was renewed")
        eq(L.wireStart({ createdAt = 100, expiresAt = 100 + 40 * DAY }), 100 + 10 * DAY, "moved up only when needed")
        eq(L.wireStart({ createdAt = 100 }), 100, "missing end: createdAt")
    end))

    test("GF-037-A a listing stuck by 0.16.55 is fixed by the author's next publish (login)", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local l1 = post(ns, { days = 30 })
        post(ns, { itemID = ITEM2 })
        -- what 0.16.55 stored after a 續期 on day 16
        l1.expiresAt = l1.createdAt + 46 * DAY
        L.publish()
        local v = ownL(ns)
        local old = oldDecode(ns, v)
        ok(old, "accepted by the old rule")
        eq(#old, 2, "both listings")
    end))

    ---------------------------------------------------------------------------
    -- Receiver: unchanged (same as the 0.16.55 rule)
    ---------------------------------------------------------------------------

    test("GF-037-A receiver unchanged: decodes exactly as the 0.16.55 rule", done(function()
        local ns = login()
        local L, Share = ns.SupplyListings, ns.Share
        local t = math.floor(Share.serverNow())
        local b36 = Share.b36
        local good = oldItem(ns, { id = 1, direction = "offer", itemID = ITEM, quantity = 3, createdAt = t - DAY, expiresAt = t + 6 * DAY })
        local function with(item) return good .. "," .. item end
        -- what a 0.16.55 author sends after a 續期 on day 16: still refused whole
        -- (fixed once that author updates; see the notes)
        local renewed = oldItem(ns, { id = 2, direction = "need", itemID = ITEM2, quantity = 4, createdAt = t - 16 * DAY, expiresAt = t + 30 * DAY, rev = 2 })
        eq(L.decode(nil, with(renewed)), nil, "0.16.55 author's renewed snapshot: refused whole, as before")
        local bads = {
            with(table.concat({ "2", "o", "m", b36(ITEM2), "0", b36(t), b36(t + DAY), "1", "" }, ".")), -- qty 0
            with(table.concat({ "1", "n", "m", b36(ITEM2), "1", b36(t), b36(t + DAY), "1", "" }, ".")), -- same id
            with(table.concat({ "2", "o", "m", b36(ITEM), "1", b36(t), b36(t + DAY), "1", "" }, ".")), -- same item, same side
            with(table.concat({ "2", "o", "m", b36(ITEM2), "1", b36(t), b36(t + DAY), "1" }, ".")), -- 8 fields
            with(table.concat({ "2", "o", "z", b36(ITEM2), "1", b36(t), b36(t + DAY), "1", "" }, ".")), -- category
            with(table.concat({ "2", "o", "m", b36(ITEM2), "1", b36(t), b36(t + 40 * DAY), "1", "" }, ".")), -- 40 days
        }
        for i, v in ipairs(bads) do
            eq(oldDecode(ns, v), nil, "bad " .. i .. ": old rule rejects")
            eq(L.decode(nil, v), nil, "bad " .. i .. ": new rule rejects too")
        end
        local fine = { good, with(table.concat({ "2", "n", "q", b36(ITEM3), "9", b36(t - 60), b36(t + 30 * DAY), "3", "%2Ex" }, ".")), "" }
        for i, v in ipairs(fine) do
            local o, n = oldDecode(ns, v), L.decode(nil, v)
            ok(o and n, "fine " .. i .. " accepted by both")
            eq(#n, #o, "fine " .. i .. " same count")
            for k, x in ipairs(o) do
                for key, val in pairs(x) do eq(n[k][key], val, "fine " .. i .. " " .. key) end
            end
        end
    end))

    test("GF-037-A end to end: a renewed author's snapshot reaches a mate (stored, both listings on the board)", done(function()
        local ns = login()
        local L, Share = ns.SupplyListings, ns.Share
        local l1 = post(ns, { days = 30 })
        post(ns, { itemID = ITEM2, days = 30 })
        wow.state.now = wow.state.now + 16 * DAY
        ok(L.renew(l1.id, 30), "renewed")
        local v = ownL(ns)
        -- the same value, as the mate receives it from me (another author id)
        local t = math.floor(Share.serverNow())
        shareFrom(ns, PEER, vFrom(ns, A_PEER, t, v))
        ok(Share.get(A_PEER, "L"), "stored by the mate (not invalid)")
        local n = 0
        for _, e in ipairs(L.activeAll()) do if not e.own then n = n + 1 end end
        eq(n, 2, "both listings on the mate's board")
    end))

    ---------------------------------------------------------------------------
    -- Cross-guild L: unchanged
    ---------------------------------------------------------------------------

    test("GF-037-A cross-guild L items still carry the period start (unchanged)", done(function()
        local ns = login()
        local L = ns.SupplyListings
        local l1 = post(ns, { days = 14 })
        wow.state.now = wow.state.now + 10 * DAY
        ok(L.renew(l1.id, 30), "renewed")
        eq(L.periodStart(l1), l1.expiresAt - 30 * DAY, "period start = the renewal time")
        local f = {}
        for x in (L.xgItem(l1, "") .. ";"):gmatch("([^;]*);") do f[#f + 1] = x end
        eq(ns.Share.unb36(f[6]), L.periodStart(l1), "GFTKX start field")
        eq(ns.Share.unb36(f[7]), l1.expiresAt, "GFTKX end field")
        eq(#f, 10, "10 fields as before")
    end))
end
