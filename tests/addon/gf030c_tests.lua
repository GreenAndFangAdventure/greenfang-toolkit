-- GF-030-C (GF-REVIEW-13 第 3 批, DECISIONS D-029): 臨時黑箱 申領 fixes.
--   R13-2  the custodian's KA keeps within 60 entries (it used to grow past
--          the limit and every later KA was refused); 失效 keeps a fixed time
--   R13-3  at login my own older saved copy no longer goes out over a newer
--          one already in the guild (two computers, a crash before saving):
--          the newer one is taken (custodian KA, requester KR, master K / KO)
--   R13-4  a request number used again does not take over an old KA
--   R13-14 the guild master changing a custodian's kinds keeps the requests;
--          revoking keeps 已交付 as 已交付
--   R13-20 KD keeps within 60 entries without dropping a decision that still
--          matters (refused instead)
--   R13-26 a forged list with an epoch at the time limit is healed (not
--          refused by everyone, mine included)
--   R13-30 the stock consent and scope belong to one guild
--   R13-31 a custodian who left the guild: open requests to them are 失效
--   R13-32 a delivered request stays counted until the bags part (where it
--          was handed over from) is newer than the delivery
-- Offline only (made-up names, GUIDs and item IDs); nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local A, B, C, D, E, F = "0000-0000000A", "0000-0000000B", "0000-0000000C", "0000-0000000D", "0000-0000000E", "0000-0000000F"
    local PEER_B = "測試乙-測試伺服器"
    local ITEM = 5001
    local DAY = 86400

    local function roster(ranks, without)
        local r = wow.defaultRoster()
        r[#r + 1] = { name = "測試戊-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. E }
        r[#r + 1] = { name = "測試己-測試伺服器", rank = "會員", level = 30, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-" .. F }
        local key = { A = 1, B = 2, C = 3, D = 4 }
        for who, rank in pairs(ranks or {}) do r[key[who]].rank = rank end
        if without then
            for i = #r, 1, -1 do if r[i].guid == "Player-" .. without then table.remove(r, i) end end
        end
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

    local function copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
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
    local function setList(ns, entries, t, epoch)
        t = t or T0()
        local d = { epoch = epoch or t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], kinds = e[2], enabled = e[3] ~= false, epoch = e[4] or epoch or t } end
        from(ns, PEER_B, vMsg(ns, B, "K", t, assert(ns.Bank.encode(d))))
        wow.advance(0.01)
        return t
    end
    local function setOfficers(ns, entries, t)
        t = t or T0()
        local d = { epoch = t, leader = B, entries = {} }
        for _, e in ipairs(entries) do d.entries[#d.entries + 1] = { a = e[1], enabled = e[2] ~= false, epoch = e[3] or t } end
        from(ns, PEER_B, vMsg(ns, B, "KO", t, assert(ns.Bank.encodeOfficers(d))))
        wow.advance(0.01)
        return t
    end
    local function offerStock(ns, a, bags, t)
        return offer(ns, a, "KSB", (ns.BankStock.encodePart(bags)), t) and
            offer(ns, a, "KS", ns.BankStock.encodeHead({ bags = "1", tabs = {} }), t)
    end
    local function requestsWire(ns, list)
        local m = {}
        for _, x in ipairs(list) do
            m[x[1]] = { keeper = x[2], itemID = x.item or ITEM, qty = x[3], purpose = x.purpose or "d", created = x.created or T0(),
                state = x.state or "o", st = x.st or x.created or T0(), note = x.note or "", nr = x.nr }
        end
        return ns.BankRequests.encode("KR", m)
    end
    local function requests(ns, a, list, t) return offer(ns, a, "KR", requestsWire(ns, list), t) end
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
        wow.reset({ roster = roster(opts.ranks), now = opts.now, player = opts.player })
        if opts.guild then wow.state.player.guild = opts.guild end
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
    -- I (A) am a custodian with ITEM x qty in my bag 0 (shared).
    local function custodian(qty, opts)
        local ns = login(opts)
        setList(ns, { { A, "bk" }, { C, "bk" } })
        G.bags[0] = { { ITEM, qty or 10 } }
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(0.01)
        return ns
    end
    local function key(ns, a, id) return a .. ":" .. ns.Share.b36(id) end
    -- GF-030-C (owner 2026-12-07): the guild master's notice after a list was taken.
    local function adoptNotices(ns, kind)
        local out = {}
        for _, e in ipairs(ns.Notify.list()) do
            if e.module == "bank_list" and (not kind or e.key:find("^adopt|" .. kind .. "|")) then out[#out + 1] = e end
        end
        return out
    end
    -- Another member (E) watching: A is the guild master on that roster.
    local function viewerE(now)
        local p = wow.defaultPlayer()
        p.guid, p.name = "Player-" .. E, "測試戊"
        return login({ ranks = { A = "會長", B = "會員" }, player = p, now = now })
    end
    -- Two computers of the guild master A: the first one appointed C, then
    -- (not saved on the second) D. Returns the second one after D's list came in.
    local function secondComputer()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        later(10)
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        later(10)
        eq(ns.Bank.appoint({ guid = "Player-" .. D }, "b"), "ok", "D (not saved there)")
        local rec = ns.Share.get(A, "K")
        local ns2 = login({ ranks = { A = "會長", B = "會員" }, leader = true, saved = saved, now = rec.t + 3600 })
        from(ns2, PEER_B, vMsg(ns2, A, "K", rec.t, rec.v))
        wow.advance(1)
        return ns2, rec.v, rec.t
    end
    local function state(ns, a, id) local v = ns.BankRequests.get(key(ns, a, id)); return v and v.state end
    local function mine(ns) return ns.Bank.guildData().req[A] end

    ---------------------------------------------------------------------------
    -- R13-2: KA within 60 entries
    ---------------------------------------------------------------------------

    test("gf030c R13-2 the custodian's 61st KA entry: the oldest finished one goes, the KA still goes out", done(function()
        local ns = custodian(100)
        local R = ns.BankRequests
        local t0 = T0()
        -- 60 requests (E and F, 30 each) delivered and received 20 days ago.
        local old = t0 - 20 * DAY
        for _, who in ipairs({ E, F }) do
            local list = {}
            for i = 1, 30 do list[i] = { i, A, 1, created = old, state = "g", st = old + 100 + i } end
            requests(ns, who, list)
        end
        local m = R.mine()
        for _, who in ipairs({ E, F }) do
            for i = 1, 30 do
                m.KA[key(ns, who, i)] = { req = who, id = i, state = "d", itemID = ITEM, qty = 1, t = old + 50, rt = old + 10,
                    by = A, snapT = old }
            end
        end
        R.publish("KA")
        eq(#ns.Share.decoded(A, "KA"), 60, "60 entries out")
        -- A new request from D; I approve (I reserve at once).
        later(60)
        requests(ns, D, { { 1, A, 2 } })
        eq(R.approve(key(ns, D, 1)), "approved", "approved")
        local ka = ns.Share.decoded(A, "KA")
        ok(ka, "my KA still decodes")
        eq(#ka, 60, "still 60 entries")
        local found
        for _, e in ipairs(ka) do if e.req == D then found = e end end
        ok(found and found.state == "r", "the new reservation went out")
        eq(state(ns, D, 1), "approved", "everyone sees 已核准")
        -- and 已交付 goes out too
        eq(R.deliver(key(ns, D, 1)), "delivered", "已交付")
        for _, e in ipairs(ns.Share.decoded(A, "KA")) do if e.req == D then found = e end end
        eq(found.state, "d", "the delivery went out")
    end))

    test("gf030c R13-2 60 KA entries all still open: a new one is refused, nothing open is dropped", done(function()
        local ns = custodian(1000)
        local R = ns.BankRequests
        local t0 = T0()
        for _, who in ipairs({ E, F }) do
            local list = {}
            for i = 1, 30 do list[i] = { i, A, 1, created = t0 } end
            requests(ns, who, list)
        end
        local m = R.mine()
        for _, who in ipairs({ E, F }) do
            for i = 1, 30 do
                m.KA[key(ns, who, i)] = { req = who, id = i, state = "r", itemID = ITEM, qty = 1, t = t0, rt = t0, by = A, snapT = 0 }
            end
        end
        R.publish("KA"); R.version = R.version + 1
        later(10)
        requests(ns, D, { { 1, A, 2 } })
        eq(R.approve(key(ns, D, 1)), "records", "refused: too many open records")
        eq(#ns.Share.decoded(A, "KA"), 60, "60 entries, all still out")
        eq(state(ns, E, 1), "approved", "an open one kept")
        eq(state(ns, D, 1), "pending", "the new one still waits")
        ok(R.RESULT.records and R.RESULT.records ~= "", "a reason on the page")
    end))

    test("gf030c R13-2 失效 keeps one time (closedAt does not follow the clock), so it is cleaned up", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        later(10)
        requests(ns, E, { { 1, C, 2 } })
        later(10)
        setList(ns, { { C, "bk", false } }) -- revoked
        local R = ns.BankRequests
        local v1 = R.get(key(ns, E, 1))
        eq(v1.state, "void", "失效")
        local c1 = v1.closedAt
        later(3600)
        R.invalidate(); R.version = R.version + 1
        eq(R.get(key(ns, E, 1)).closedAt, c1, "the same time an hour later")
    end))

    ---------------------------------------------------------------------------
    -- R13-3: my newer copy in the guild wins over my older saved one at login
    ---------------------------------------------------------------------------

    test("gf030c R13-3 custodian: 已交付 then the game crashed (not saved): the newer KA in the guild is taken at login", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        later(10)
        requests(ns, E, { { 1, A, 2 } })
        eq(R.approve(key(ns, E, 1)), "approved", "I reserve")
        later(10)
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) } -- the last save
        later(10)
        eq(R.deliver(key(ns, E, 1)), "delivered", "已交付")
        local rec = ns.Share.get(A, "KA")
        local v1, t1 = rec.v, rec.t
        -- An hour later on the old save; a guild mate still holds the delivery.
        local ns2 = login({ saved = saved, now = t1 + 3600 })
        local R2 = ns2.BankRequests
        eq(R2.mine().KA[key(ns2, E, 1)].state, "r", "the old save says reserved")
        from(ns2, PEER_B, vMsg(ns2, A, "KA", t1, v1))
        wow.advance(1)
        eq(R2.mine().KA[key(ns2, E, 1)].state, "d", "my own copy now says 已交付")
        eq(ns2.Share.get(A, "KA").h, ns2.Share.hash(v1), "the newer copy stays (not sent over)")
        R2.invalidate(); R2.version = R2.version + 1
        eq(R2.get(key(ns2, E, 1)).state, "delivered", "已交付, not back to 已核准")
        eq(R2.todoCount(), 0, "nothing waits for me to hand over")
        -- After the window my value is the same as the guild's: nothing goes out.
        wow.state.sent = {}
        wow.advance(400)
        eq(ns2.Share.get(A, "KA").h, ns2.Share.hash(v1), "still the same record")
    end))

    test("gf030c R13-3 requester on a second computer: newer KR taken, the next number goes on", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        local R = ns.BankRequests
        eq(R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" }), "ok", "request 1")
        later(10)
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        later(10)
        eq(R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" }), "ok", "request 2 (not saved there)")
        eq(R.cancel(key(ns, A, 1)), "cancelled", "request 1 cancelled")
        local rec = ns.Share.get(A, "KR")
        local v1, t1 = rec.v, rec.t
        local ns2 = login({ saved = saved, now = t1 + 3600 })
        local R2 = ns2.BankRequests
        setList(ns2, { { C, "bk" } }, t1 - 100, t1 - 200)
        offerStock(ns2, C, { [ITEM] = 10 })
        from(ns2, PEER_B, vMsg(ns2, A, "KR", t1, v1))
        wow.advance(1)
        R2.invalidate(); R2.version = R2.version + 1
        eq(R2.mine().KR[1].state, "c", "the cancel is kept")
        ok(R2.mine().KR[2], "request 2 is mine again")
        local r, k = R2.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" })
        eq(r, "ok", "a new request")
        eq(k, key(ns2, A, 3), "number 3, not 2 again")
    end))

    test("gf030c R13-3 guild master on a second computer: the newer list in the guild is taken, not sent over", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        later(10)
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        later(10)
        eq(ns.Bank.appoint({ guid = "Player-" .. D }, "b"), "ok", "D (not saved there)")
        local rec = ns.Share.get(A, "K")
        local v1, t1 = rec.v, rec.t
        local e1 = ns.Bank.decode(nil, v1).epoch
        local ns2 = login({ ranks = { A = "會長", B = "會員" }, leader = true, saved = saved, now = t1 + 3600 })
        ok(not ns2.Bank.guildData().own.entries[D], "the old save has no D")
        from(ns2, PEER_B, vMsg(ns2, A, "K", t1, v1))
        wow.advance(1)
        local own = ns2.Bank.guildData().own
        ok(own.entries[D] and own.entries[D].enabled, "D is on my list again")
        eq(own.epoch, e1, "the newer epoch")
        eq(ns2.Share.get(A, "K").h, ns2.Share.hash(v1), "the newer list stays (not sent over)")
        ns2.Bank.invalidate()
        eq(ns2.Bank.current().state, "ok", "the list is in force")
        -- The guild master is asked (owner 2026-12-07); 「是，保留」 changes nothing.
        local list = adoptNotices(ns2, "K")
        eq(#list, 1, "one notice")
        ok(list[1].text:find("多了", 1, true) and list[1].text:find("測試丁", 1, true), "names who was added: " .. list[1].text)
        ok(list[1].text:find("是你自己改的嗎", 1, true), "asks")
        eq(#list[1].actions, 2, "two buttons")
        eq(list[1].actions[1].text, "是，保留", "keep")
        eq(list[1].actions[2].text, "不是，還原", "revert")
        local hBefore = ns2.Share.get(A, "K").h
        ns2.Notify.action(list[1], "keep")
        eq(#adoptNotices(ns2, "K"), 0, "the notice goes")
        eq(ns2.Share.get(A, "K").h, hBefore, "nothing sent")
        ok(ns2.Bank.guildData().own.entries[D], "D stays")
        -- A change now starts from the newer list.
        eq(ns2.Bank.appoint({ guid = "Player-" .. E }, "bk"), "ok", "E")
        local d = ns2.Bank.decode(nil, ns2.Share.get(A, "K").v)
        local has = {}
        for _, e in ipairs(d.entries) do has[e.a] = e.enabled end
        ok(has[C] and has[D] and has[E], "C, D and E all on it")
    end))

    test("gf030c R13-3 the guild master says 不是，還原: the earlier list goes out again and others take it", done(function()
        local ns2, v1, t1 = secondComputer()
        local e1 = ns2.Bank.decode(nil, v1).epoch
        local list = adoptNotices(ns2, "K")
        eq(#list, 1, "asked")
        later(5)
        ns2.Notify.action(list[1], "revert")
        eq(#adoptNotices(ns2, "K"), 0, "the notice goes")
        local own = ns2.Bank.guildData().own
        ok(own.entries[C] and not own.entries[D], "C only, as before")
        local rec = ns2.Share.get(A, "K")
        local d = ns2.Bank.decode(nil, rec.v)
        ok(d and d.epoch > e1, "a newer epoch than the list taken")
        local has = {}
        for _, e in ipairs(d.entries) do has[e.a] = e.enabled end
        ok(has[C] and not has[D], "the earlier list went out")
        local v2, t2 = rec.v, rec.t
        -- Another member who saw the D list takes the reverted one.
        local nsE = viewerE(t2)
        from(nsE, "測試甲-測試伺服器", vMsg(nsE, A, "K", t1, v1))
        nsE.Bank.invalidate()
        ok((nsE.Bank.isCustodian(D)), "E saw D first")
        from(nsE, "測試甲-測試伺服器", vMsg(nsE, A, "K", t2, v2))
        nsE.Bank.invalidate()
        eq(nsE.Bank.current().state, "ok", "in force for E (not an old list)")
        ok((nsE.Bank.isCustodian(C)) and not (nsE.Bank.isCustodian(D)), "E: C, not D")
    end))

    test("gf030c R13-3 after 還原 the page can change the list again", done(function()
        local ns2 = secondComputer()
        later(5)
        ns2.Notify.action(adoptNotices(ns2, "K")[1], "revert")
        later(5)
        eq(ns2.Bank.appoint({ guid = "Player-" .. D }, "b"), "ok", "D appointed again by hand")
        ok(ns2.Bank.guildData().own.entries[D].enabled, "D on the list")
        eq(#adoptNotices(ns2), 0, "no new question for my own change")
    end))

    test("gf030c R13-3 a new computer with no list: the guild's list is taken and the guild master asked", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        local rec = ns.Share.get(A, "K")
        local ns2 = login({ ranks = { A = "會長", B = "會員" }, leader = true, now = rec.t + 3600 })
        eq(ns2.Bank.guildData().own, nil, "nothing on this computer")
        from(ns2, PEER_B, vMsg(ns2, A, "K", rec.t, rec.v))
        wow.advance(1)
        ok(ns2.Bank.guildData().own and ns2.Bank.guildData().own.entries[C], "taken")
        local list = adoptNotices(ns2, "K")
        eq(#list, 1, "asked")
        ok(list[1].text:find("這台電腦沒有", 1, true) and list[1].text:find("測試丙", 1, true), "everything listed: " .. list[1].text)
        later(5)
        ns2.Notify.action(list[1], "revert")
        local d = ns2.Bank.decode(nil, ns2.Share.get(A, "K").v)
        eq(#d.entries, 0, "還原 = the list from before: empty")
    end))

    test("gf030c R13-3 the reviewer list taken from the guild: asked the same way", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appointOfficer({ guid = "Player-" .. D }), "ok", "D reviews")
        later(10)
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        later(10)
        eq(ns.Bank.revokeOfficer(D), "ok", "D revoked (not saved there)")
        eq(ns.Bank.appointOfficer({ guid = "Player-" .. E }), "ok", "E reviews")
        local rec = ns.Share.get(A, "KO")
        local ns2 = login({ ranks = { A = "會長", B = "會員" }, leader = true, saved = saved, now = rec.t + 3600 })
        from(ns2, PEER_B, vMsg(ns2, A, "KO", rec.t, rec.v))
        wow.advance(1)
        local g = ns2.Bank.guildData()
        ok(g.ownO.entries[E] and g.ownO.entries[E].enabled and not g.ownO.entries[D].enabled, "taken")
        local list = adoptNotices(ns2, "KO")
        eq(#list, 1, "asked")
        local t = list[1].text
        ok(t:find("審核幹部名單", 1, true) and t:find("測試戊", 1, true) and t:find("少了", 1, true), "who: " .. t)
        later(5)
        ns2.Notify.action(list[1], "revert")
        local o = ns2.Bank.decodeOfficers(nil, ns2.Share.get(A, "KO").v)
        local on = {}
        for _, e in ipairs(o.entries) do on[e.a] = e.enabled end
        ok(on[D] and not on[E], "the earlier reviewers went out")
        ok(o.epoch > rec.t - 100, "a new epoch")
    end))

    test("gf030c R13-3 requests (KR / KD / KA) taken from the guild ask nothing", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        eq(ns.BankRequests.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" }), "ok", "request")
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        later(10)
        eq(ns.BankRequests.cancel(key(ns, A, 1)), "cancelled", "cancelled")
        local rec = ns.Share.get(A, "KR")
        local ns2 = login({ saved = saved, now = rec.t + 3600 })
        from(ns2, PEER_B, vMsg(ns2, A, "KR", rec.t, rec.v))
        wow.advance(1)
        eq(ns2.BankRequests.mine().KR[1].state, "c", "taken")
        eq(#adoptNotices(ns2), 0, "no notice")
    end))

    test("gf030c R13-3 after the login window a forged list under my id is healed as before", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        wow.advance(400)
        local own = ns.Bank.guildData().own
        local t = T0() + 5
        local fake = assert(ns.Bank.encode({ epoch = t, leader = A, entries = { { a = E, kinds = "bk", enabled = true, epoch = t } } }))
        from(ns, PEER_B, vMsg(ns, A, "K", t, fake))
        wow.advance(3)
        ok(own.entries[C] and not own.entries[E], "my list is unchanged")
        ok(ns.Share.get(A, "K").h ~= ns.Share.hash(fake), "mine went out again")
    end))

    test("gf030c R13-3 right after login a KA under my id stamped in this session is not taken (healed)", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        ok(ns.Bank.adopting(), "still in the login window")
        requests(ns, E, { { 1, A, 2 } })
        eq(R.approve(key(ns, E, 1)), "approved", "I reserve")
        local mineV = ns.Share.get(A, "KA").v
        local t = T0() + 5
        local fake = allocationsWire(ns, { { E, 1, "d", 2, t, T0(), A, t } })
        from(ns, PEER_B, vMsg(ns, A, "KA", t, fake))
        wow.advance(1)
        eq(R.mine().KA[key(ns, E, 1)].state, "r", "my reservation is kept")
        eq(ns.Share.decoded(A, "KA")[1].state, "r", "mine went out again")
        ok(ns.Share.get(A, "KA").v == mineV or ns.Share.get(A, "KA").h ~= ns.Share.hash(fake), "not the forged one")
    end))

    ---------------------------------------------------------------------------
    -- R13-4: a request number used again
    ---------------------------------------------------------------------------

    test("gf030c R13-4 an old KA for the same number does not make a new request 已交付", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } }, T0() - 30 * DAY)
        offerStock(ns, C, { [ITEM] = 10 })
        local t0 = T0()
        -- C's old delivery for E's request 1 (20 days ago); E's new request 1 now.
        allocations(ns, C, { { E, 1, "d", 2, t0 - 20 * DAY, t0 - 20 * DAY - 100, C, t0 - 20 * DAY } })
        requests(ns, E, { { 1, C, 2 } })
        eq(state(ns, E, 1), "pending", "waits (the old delivery is not this request's)")
        -- Same number, more than before: the old reservation is not taken either.
        allocations(ns, C, { { E, 1, "r", 1, t0, t0, C } }, t0 + 1)
        eq(state(ns, E, 1), "pending", "a reservation for another quantity does not count")
    end))

    test("gf030c R13-4 my numbers go on after the ones the guild still holds for me", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        offerStock(ns, C, { [ITEM] = 10 })
        local t0 = T0()
        allocations(ns, C, { { A, 4, "d", 1, t0 - 10 * DAY, t0 - 10 * DAY - 100, C, t0 - 10 * DAY } })
        local R = ns.BankRequests
        eq(R.mine().seq, 0, "nothing saved here")
        local r, k = R.create({ keeper = C, itemID = ITEM, qty = 1, purpose = "d" })
        eq(r, "ok", "a request")
        eq(k, key(ns, A, 5), "number 5 (C still holds number 4)")
    end))

    test("gf030c R13-4 the custodian's settle writes over a stale KA of the same number", done(function()
        local ns = custodian(10)
        local R = ns.BankRequests
        local t0 = T0()
        R.mine().KA[key(ns, E, 1)] = { req = E, id = 1, state = "d", itemID = ITEM + 1, qty = 3, t = t0 - 20 * DAY,
            rt = t0 - 20 * DAY - 10, by = A, snapT = t0 - 20 * DAY }
        R.publish("KA")
        later(10)
        requests(ns, E, { { 1, A, 2 } })
        setOfficers(ns, { { D } })
        later(5)
        -- D (a reviewer) approves; my computer reserves.
        local kd = { [key(ns, E, 1)] = { req = E, id = 1, d = "a", t = T0(), reason = "" } }
        offer(ns, D, "KD", R.encode("KD", kd))
        R.settle()
        local e = R.mine().KA[key(ns, E, 1)]
        eq(e.state, "r", "reserved")
        eq(e.itemID, ITEM, "this request's item")
        ok(e.rt >= R.get(key(ns, E, 1)).created, "not older than the request")
        eq(state(ns, E, 1), "approved", "已核准")
    end))

    ---------------------------------------------------------------------------
    -- R13-14: kinds changed / revoked
    ---------------------------------------------------------------------------

    test("gf030c R13-14 the guild master changes a custodian's kinds: the entry keeps its time, requests stay", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        local e0 = ns.Bank.guildData().own.entries[C].epoch
        later(60)
        offerStock(ns, C, { [ITEM] = 10 })
        requests(ns, E, { { 1, C, 2 } })
        later(60)
        eq(ns.Bank.setKind(C, "bank", false), "ok", "bags only")
        eq(ns.Bank.guildData().own.entries[C].epoch, e0, "the entry's time is kept")
        later(60)
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "both again")
        eq(ns.Bank.guildData().own.entries[C].epoch, e0, "still kept")
        ns.BankRequests.invalidate(); ns.BankRequests.version = ns.BankRequests.version + 1
        eq(state(ns, E, 1), "pending", "the request still waits (not 失效)")
    end))

    test("gf030c R13-14 revoked after 已交付: still 已交付 (only open ones are 失效)", done(function()
        local ns = login()
        local t0 = T0()
        setList(ns, { { C, "bk" } }, t0 - 100)
        requests(ns, E, { { 1, C, 2, created = t0 - 50 }, { 2, C, 1, created = t0 - 50 } })
        allocations(ns, C, { { E, 1, "d", 2, t0 - 10, t0 - 40, C, t0 - 20 } })
        eq(state(ns, E, 1), "delivered", "已交付")
        later(10)
        setList(ns, { { C, "bk", false } })
        eq(state(ns, E, 1), "delivered", "still 已交付 after the revoke")
        eq(state(ns, E, 2), "void", "the open one is 失效")
    end))

    ---------------------------------------------------------------------------
    -- R13-20: KD within 60 entries
    ---------------------------------------------------------------------------

    test("gf030c R13-20 a reviewer with 60 open decisions: the 61st is refused, nothing goes back to 等待核准", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        setOfficers(ns, { { A } })
        later(5)
        offerStock(ns, C, { [ITEM] = 1000 })
        local R = ns.BankRequests
        for _, who in ipairs({ E, F }) do
            local list = {}
            for i = 1, 30 do list[i] = { i, C, 1 } end
            requests(ns, who, list)
        end
        later(5)
        for _, who in ipairs({ E, F }) do
            for i = 1, 30 do eq(R.approve(key(ns, who, i)), "approved", "approve " .. i) end
        end
        requests(ns, D, { { 1, C, 1 } })
        eq(R.approve(key(ns, D, 1)), "records", "the 61st is refused")
        eq(#ns.Share.decoded(A, "KD"), 60, "60 entries out")
        eq(state(ns, E, 1), "approved", "the first one still 已核准")
    end))

    test("gf030c R13-20 a recent 退回 is not dropped to make room; old finished ones are", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } }, T0() - 30 * DAY)
        setOfficers(ns, { { A, true, T0() - 30 * DAY } }, T0() - 30 * DAY)
        offerStock(ns, C, { [ITEM] = 1000 })
        local R = ns.BankRequests
        local t0 = T0()
        local old = t0 - 20 * DAY
        -- 59 old rejections (20 days) and one 退回 yesterday.
        local m = R.mine()
        local le = {}
        for i = 1, 30 do le[i] = { i, C, 1, created = old } end
        requests(ns, E, le)
        local lf = {}
        for i = 1, 29 do lf[i] = { i, C, 1, created = old } end
        lf[30] = { 30, C, 1, created = t0 - 2 * DAY }
        requests(ns, F, lf)
        for i = 1, 30 do m.KD[key(ns, E, i)] = { req = E, id = i, d = "r", t = old + 10, reason = "" } end
        for i = 1, 29 do m.KD[key(ns, F, i)] = { req = F, id = i, d = "r", t = old + 10, reason = "" } end
        m.KD[key(ns, F, 30)] = { req = F, id = 30, d = "r", w = true, t = t0 - DAY, reason = "先暫停" }
        R.publish("KD"); R.version = R.version + 1
        eq(state(ns, F, 30), "withdrawn", "已退回")
        requests(ns, D, { { 1, C, 1 } })
        eq(R.approve(key(ns, D, 1)), "approved", "room was made")
        eq(#ns.Share.decoded(A, "KD"), 60, "60 entries")
        eq(state(ns, F, 30), "withdrawn", "the 退回 is kept")
    end))

    ---------------------------------------------------------------------------
    -- R13-26: a forged list at the time limit
    ---------------------------------------------------------------------------

    test("gf030c R13-26 a forged list with the epoch at the time limit: mine goes out after it, everyone takes it", done(function()
        local ns = login({ ranks = { A = "會長", B = "會員" }, leader = true })
        eq(ns.Bank.appoint({ guid = "Player-" .. C }, "bk"), "ok", "C")
        wow.advance(400)
        local t = T0() + ns.Share.FUTURE
        local fake = assert(ns.Bank.encode({ epoch = t, leader = A, entries = {} }))
        from(ns, PEER_B, vMsg(ns, A, "K", T0(), fake))
        wow.advance(3)
        wow.advance(62)
        local rec = ns.Share.get(A, "K")
        local d = ns.Bank.decode(nil, rec.v)
        ok(d, "my record decodes")
        ok(d.epoch > t, "my epoch is after the forged one")
        ok(rec.h ~= ns.Share.hash(fake), "mine, not the forged one")
        ns.Bank.invalidate()
        eq(ns.Bank.current().state, "ok", "in force")
        -- The same for the reviewer list.
        eq(ns.Bank.appointOfficer({ guid = "Player-" .. D }), "ok", "D reviews")
        wow.advance(400)
        t = T0() + ns.Share.FUTURE
        local fakeO = assert(ns.Bank.encodeOfficers({ epoch = t, leader = A, entries = {} }))
        from(ns, PEER_B, vMsg(ns, A, "KO", T0(), fakeO))
        wow.advance(3)
        wow.advance(62)
        local o = ns.Bank.decodeOfficers(nil, ns.Share.get(A, "KO").v)
        ok(o and o.epoch > t, "my reviewer list is after the forged one")
    end))

    ---------------------------------------------------------------------------
    -- R13-30: consent and scope belong to one guild
    ---------------------------------------------------------------------------

    test("gf030c R13-30 consent and scope given in one guild are not used in another", done(function()
        local ns = custodian(10)
        eq(ns.BankStock.myState(), "on", "sharing here")
        local saved = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        -- The same character in another guild, named a custodian there.
        local ns2 = login({ saved = saved, guild = "別的公會" })
        setList(ns2, { { A, "bk" } })
        G.bags[0] = { { ITEM, 10 } }
        local st = ns2.BankStock.myState()
        ok(st ~= "on", "not shared in the other guild without asking (" .. tostring(st) .. ")")
        eq(#ns2.Bank.scopeInForce().bags, 0, "the scope starts empty there")
        ok(not ns2.Share.get(A, "KSB"), "no bags part sent there")
        -- Back in the first guild: asked again too (privacy first; the
        -- consent and scope follow the guild they were last given in).
        local saved2 = { GreenFangToolkitDB = copy(GreenFangToolkitDB) }
        local ns3 = login({ saved = saved2 })
        setList(ns3, { { A, "bk" }, { C, "bk" } })
        ok(ns3.BankStock.myState() ~= "on", "asked again in the first guild")
    end))

    ---------------------------------------------------------------------------
    -- R13-31: the custodian left the guild
    ---------------------------------------------------------------------------

    test("gf030c R13-31 the custodian left the guild: open requests to them are 失效", done(function()
        local ns = login()
        setList(ns, { { C, "bk" } })
        requests(ns, E, { { 1, C, 2 } })
        eq(state(ns, E, 1), "pending", "waits")
        wow.state.roster = roster(nil, C)
        wow.fire("GUILD_ROSTER_UPDATE"); wow.advance(5)
        ns.BankRequests.invalidate(); ns.BankRequests.version = ns.BankRequests.version + 1
        eq(state(ns, E, 1), "void", "失效")
    end))

    ---------------------------------------------------------------------------
    -- R13-32: the delivered snapshot is the bags part
    ---------------------------------------------------------------------------

    test("gf030c R13-32 a bank tab newer than the delivery does not end the count while the bags are older", done(function()
        local ns = login()
        local t0 = T0()
        setList(ns, { { C, "bk" } }, t0 - 1000)
        offer(ns, C, "KSB", (ns.BankStock.encodePart({ [ITEM] = 10 })), t0 - 500)
        offer(ns, C, "KS6", (ns.BankStock.encodePart({ [ITEM + 1] = 3 }, t0 - 400)), t0 - 400)
        offer(ns, C, "KS", ns.BankStock.encodeHead({ bags = "1", tabs = { { tab = 6, seen = true } } }), t0 - 400)
        requests(ns, E, { { 1, C, 2, created = t0 - 300 } })
        allocations(ns, C, { { E, 1, "d", 2, t0 - 200, t0 - 250, C, t0 - 400 } })
        eq(ns.BankRequests.available(C, ITEM), 8, "the bags still show 10: 2 counted")
        -- The tab is seen again (newer than the delivery); the bags are not.
        offer(ns, C, "KS6", (ns.BankStock.encodePart({ [ITEM + 1] = 3 }, t0 - 100)), t0 - 100)
        ns.BankRequests.invalidate(); ns.BankRequests.version = ns.BankRequests.version + 1
        eq(ns.BankRequests.available(C, ITEM), 8, "still counted (bags older than the delivery)")
        offer(ns, C, "KSB", (ns.BankStock.encodePart({ [ITEM] = 8 })), t0 - 50)
        ns.BankRequests.invalidate(); ns.BankRequests.version = ns.BankRequests.version + 1
        eq(ns.BankRequests.available(C, ITEM), 8, "the bags show 8 now: not counted twice")
    end))
end
