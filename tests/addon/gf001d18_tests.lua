-- GF-001-D18 (owner: 「臨時黑箱的物品需要可以備註。比如我們公會致命短槍一把收費35S
-- 其中一部分會入公會基金」): one note per item, written by the custodian who
-- holds it, shared with the stock (record KSN), shown on the stock row.
-- Two or three simulated clients (GUILD to everyone, WHISPER to the name the
-- server knows), names 「名字 姓氏」 or bare, senders written in full or with
-- the first part only. An "old" client (0.16.25 - 0.16.27) is simulated by
-- taking the note group out of its Share; with GF_OLD_ADDON_DIR set (an
-- export of 0.16.27's addon folder) the real old code is loaded instead.
-- Made-up names, GUIDs and item IDs; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local realPrint = T.realPrint or print
    local OLD_DIR = os.getenv and os.getenv("GF_OLD_ADDON_DIR") or nil
    if OLD_DIR == "" then OLD_DIR = nil end

    local NOW = 1763370000
    local GUID = { A = "Player-0000-0000000A", B = "Player-0000-0000000B", C = "Player-0000-0000000C", D = "Player-0000-0000000D" }
    local AID, BID, DID = "0000-0000000A", "0000-0000000B", "0000-0000000D"
    local ITEM, ITEM2 = 2589, 2592
    local NOTE = "致命短槍一把收費35S，其中一部分會入公會基金"

    local SUFFIX = wow.BARE and "" or ("-" .. "測試伺服器")
    local SHORT = { A = "測試甲", B = "測試乙", C = "測試丙", D = "測試丁" }
    local SURNAME = { A = "姓甲", B = "姓乙", C = "姓丙", D = "姓丁" }
    local function rosterName(k, names)
        if names == "two" then return SHORT[k] .. " " .. SURNAME[k] end
        return SHORT[k] .. SUFFIX
    end
    local function roster(names)
        return {
            { name = rosterName("A", names), rank = "會員", level = 32, class = "德魯伊", classToken = "DRUID",
              zone = "雷霆崖", online = true, guid = GUID.A },
            { name = rosterName("B", names), rank = "會長", level = 60, class = "戰士", classToken = "WARRIOR",
              zone = "奧格瑪", online = true, guid = GUID.B },
            { name = rosterName("C", names), rank = "會員", level = 25, class = "法師", classToken = "MAGE",
              zone = "幽暗城", online = true, guid = GUID.C },
            { name = rosterName("D", names), rank = "新進", level = 12, class = "獵人", classToken = "HUNTER",
              zone = "杜洛塔", online = true, guid = GUID.D },
        }
    end
    local function player(k)
        local p = wow.defaultPlayer()
        p.name = SHORT[k]
        p.guid = GUID[k]
        if k == "B" then p.level, p.class, p.classToken, p.guildRank = 60, "戰士", "WARRIOR", "會長" end
        return p
    end

    -- opts.names "one" | "two"; opts.sender "full" (the roster's name, default)
    -- | "short" (only the first part: what this realm's server may write).
    local function newWorld(opts) return { clients = {}, order = {}, opts = opts or {} } end
    local function chatName(w, k)
        if w.opts.sender == "short" then return SHORT[k] end
        return rosterName(k, w.opts.names)
    end
    local function addClient(w, k, o)
        o = o or {}
        local c = { key = k, seen = 0, old = o.old }
        wow.reset({ player = player(k), roster = roster(w.opts.names), now = o.at or NOW, myRankIndex = k == "B" and 0 or 2 })
        c.ns = wow.login(o.old and OLD_DIR or ADDON_DIR, o.saved)
        c.ns.Share.rand = function(a, b) return (a + b) / 2 end
        if o.old and not OLD_DIR then
            -- 0.16.27 has no note group: Share does not know KSN, nothing writes it.
            for i = #c.ns.Share.codecs, 1, -1 do
                if c.ns.Share.codecs[i].name == "CUSTODY_NOTES" then table.remove(c.ns.Share.codecs, i) end
            end
            c.ns.BankStock.publishNotes = function() return "none" end
        end
        c.client = wow.captureClient()
        w.clients[k] = c
        local found = false
        for _, x in ipairs(w.order) do if x == k then found = true end end
        if not found then w.order[#w.order + 1] = k end
        return c
    end
    local function use(c) wow.useClient(c.client); return c.ns end

    local pending = {}
    local function collect(w, c)
        local sent = c.client.state.sent
        for i = c.seen + 1, #sent do pending[#pending + 1] = { from = c, m = sent[i] } end
        c.seen = #sent
    end
    local function deliver(w)
        local rounds = 0
        while #pending > 0 and rounds < 50 do
            rounds = rounds + 1
            local batch = pending
            pending = {}
            for _, p in ipairs(batch) do
                local m, from = p.m, chatName(w, p.from.key)
                if m.chatType == "GUILD" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        if d ~= p.from then
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "GUILD", from)
                            collect(w, d)
                        end
                    end
                elseif m.chatType == "WHISPER" then
                    for _, k in ipairs(w.order) do
                        local d = w.clients[k]
                        local full = rosterName(k, w.opts.names)
                        if m.target == full or m.target == SHORT[k] then
                            use(d)
                            wow.fireRaw("CHAT_MSG_ADDON", m.prefix, m.msg, "WHISPER", from)
                            collect(w, d)
                        end
                    end
                end
            end
        end
    end
    local function run(w, seconds, untilFn)
        local t = 0
        while t < seconds do
            for _, k in ipairs(w.order) do
                local c = w.clients[k]
                use(c)
                wow.advance(0.5)
                collect(w, c)
            end
            deliver(w)
            t = t + 0.5
            if untilFn and untilFn() then return t end
        end
        return nil
    end
    local function done(fn)
        return function()
            local okRun, err = pcall(fn)
            pending = {}
            wow.current = nil
            if not okRun then error(err, 0) end
        end
    end

    -- 乙's bags (bag 0): BAG[slot] = { itemID, count }; change it and fire the event.
    local BAG
    local function installBags()
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
            GetContainerItemInfo = function(bag, slot)
                local e = bag == 0 and BAG[slot]
                if e then
                    return { itemID = e[1], stackCount = e[2], isBound = false, isLocked = false, iconFileID = 134939,
                        hyperlink = "|cffffffff|Hitem:" .. e[1] .. "::::::::|h[物品]|h|r" }
                end
            end,
        }
        local e = {}
        for k, v in pairs(Enum or {}) do e[k] = v end
        e.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5 }
        for i = 1, 9 do e.BagIndex["CharacterBankTab_" .. i] = 5 + i end
        Enum = e
    end
    local function bagsChanged() wow.fire("BAG_UPDATE_DELAYED"); wow.advance(1) end

    -- 乙 (會長) appoints himself, ticks the backpack and says yes.
    local function custodian(ns)
        BAG = { [1] = { ITEM, 20 }, [2] = { ITEM2, 3 } }
        installBags()
        eq(ns.Bank.appoint({ guid = GUID.B }, "b"), "ok", "乙 appoints himself")
        ns.Bank.setScope("bags", 0, true)
        ns.BankStock.setConsent(true)
        wow.advance(1)
        ok(ns.Share.get(BID, "KSB"), "乙 shares his bags")
    end
    local function rowOf(ns, id)
        for _, r in ipairs(ns.BankStock.rows()) do if r.itemID == (id or ITEM) then return r end end
        return nil
    end
    local function noteOn(ns, id)
        local r = rowOf(ns, id)
        return r and r.note or nil
    end
    -- GF-063-A (D-038): the 庫存 list of 臨時黑箱 is gone; notes are written
    -- and read on 調貨看板 (種類＝黑箱): the 細項 line of the item.
    local function boardLine(ns, id, own)
        ns.BankStock.invalidate()
        ns.Framework.open("supply")
        local UI = ns.SupplyUI
        UI.setTab("guild"); UI.setKind("stock")
        for i, d in ipairs(UI.state.items) do
            if d.itemID == (id or ITEM) then
                UI.select(i)
                local want = own and UI.STOCK_OWN_NAME or UI.STOCK_NAME
                for _, r in ipairs(UI.detailRowList()) do
                    if r:IsShown() and r.name:GetText() == want then return r, d, UI end
                end
            end
        end
        return nil, nil, UI
    end
    local function wire(ns, a)
        local rec = ns.Share.get(a or BID, "KSN")
        return rec and rec.v or nil
    end

    ---------------------------------------------------------------------------
    -- 1. Write, change, clear; the length and the characters.
    ---------------------------------------------------------------------------

    test("GF-001-D18 1 write, change, clear; 60 characters; plain text only", done(function()
        local w = newWorld({ names = "two" })
        local ns = use(addClient(w, "B"))
        local K = ns.BankStock
        -- Cleaning.
        eq(K.cleanNote("  一把\n35S\r\n入基金  "), "一把 35S 入基金", "new lines become one space, trimmed")
        eq(K.cleanNote("|cffff0000紅字|r 正常"), "紅字 正常", "colour codes go")
        eq(K.cleanNote("|cffffffff|Hitem:2589::::::::|h[致命短槍]|h|r 35S"), "[致命短槍] 35S", "a link keeps only its text")
        eq(K.cleanNote("|cnIQ1:|Hitem:2589|h[物品]|h|r"), "[物品]", "Forever's colour form goes too")
        eq(K.cleanNote("a|Tinterface\\icons\\x:0|tb|c|"), "abc", "textures and every | left go")
        eq(K.cleanNote("   "), "", "only spaces = none")
        local sixty = string.rep("短", 60)
        eq(K.cleanNote(sixty), sixty, "60 Chinese characters are fine")
        local v, why = K.cleanNote(sixty .. "槍")
        ok(v == nil and why == "too-long", "61 are refused")
        eq(K.chars("a短b"), 3, "a Chinese character counts as one")
        -- Not a custodian yet: nothing is written.
        eq(K.setNote(ITEM, NOTE), "no-authority", "not a custodian: refused")
        eq(wire(ns), nil, "no KSN")
        custodian(ns)
        eq(K.setNote(ITEM, NOTE), "saved", "written")
        eq(K.myNote(ITEM), NOTE, "kept")
        local d = K.decodeNotes("KSN", wire(ns))
        eq(d and d.notes[ITEM], NOTE, "in my KSN record")
        eq(noteOn(ns), NOTE, "on my own row")
        eq(K.setNote(ITEM, NOTE), "same", "the same text again")
        eq(K.setNote(ITEM, "收費 40S"), "saved", "changed")
        eq(K.decodeNotes("KSN", wire(ns)).notes[ITEM], "收費 40S", "the record has the new text")
        eq(K.setNote(ITEM, sixty .. "x"), "too-long", "too long: refused")
        eq(K.myNote(ITEM), "收費 40S", "the old one stays")
        -- Separators survive the trip.
        local odd = "a,b;c=d~e%f 100%"
        eq(K.setNote(ITEM2, odd), "saved", "separators")
        local v2 = wire(ns)
        ok(not v2:find("~", 1, true) and not v2:find("|", 1, true), "nothing that breaks a message: " .. v2)
        eq(K.decodeNotes("KSN", v2).notes[ITEM2], odd, "read back as written")
        eq(K.setNote(ITEM, ""), "cleared", "cleared")
        eq(K.setNote(ITEM, ""), "same", "nothing to clear")
        eq(noteOn(ns), nil, "gone from the row")
        eq(K.setNote(ITEM2, "  "), "cleared", "only spaces clear it too")
        eq(wire(ns), K.NOTE_EMPTY, "no notes: 「1;」")
        eq(K.setNote(0, "x"), "invalid", "no item")
        eq(K.setNote(1.5, "x"), "invalid", "not an item ID")
        -- 調貨看板 (GF-063-A): 備註 on my own 黑箱 line, a small window, the text under the line.
        local r, d, UI = boardLine(ns, ITEM, true)
        ok(r and r.noteBtn:IsShown(), "備註 on my own line")
        eq(r.noteBtn.gfLabel or r.noteBtn:GetText(), "備註", "its name")
        wow.click(r.noteBtn)
        local f = UI.stockNote
        ok(f and f:IsShown(), "the small window opens")
        f.box:SetText(NOTE)
        ok(f.hint:GetText():find("/60", 1, true), "the count: " .. f.hint:GetText())
        wow.click(f.save)
        ok(not f:IsShown(), "closed after 儲存")
        local mine = d.itemID
        eq(K.myNote(mine), NOTE, "saved through the window")
        r, d = boardLine(ns, mine, true)
        ok(r.note:IsShown() and r.note:GetText():find(NOTE, 1, true), "under my line: " .. tostring(r.note:GetText()))
        local tip = table.concat(ns.BankUI.tipLines(d.item.stockOwn.stock), "\n")
        ok(tip:find(NOTE, 1, true), "the whole text in the tooltip")
        wow.click(r.noteBtn)
        eq(f.box:GetText(), NOTE, "the window shows my note")
        f.box:SetText(sixty .. "多")
        eq(UI.saveStockNote(), "too-long", "too long")
        ok(f:IsShown(), "the window stays")
        ok(f.hint:GetText():find("60", 1, true), "and says the limit: " .. f.hint:GetText())
        wow.click(f.clear)
        ok(not f:IsShown(), "closed after 清除")
        eq(K.myNote(mine), "", "cleared through the window")
        r = boardLine(ns, mine, true)
        ok(not (r.note:IsShown() and (r.note:GetText() or ""):find("備註", 1, true)), "gone from the line")
        ok(K.diagText():find("備註：我寫了", 1, true), "同步與診斷: " .. K.noteDiagText())
    end))

    ---------------------------------------------------------------------------
    -- 2. Between two clients: names 「名字 姓氏」 or not, senders in full or
    --    with the first part only.
    ---------------------------------------------------------------------------

    -- 「名字 姓氏」 senders come as the whole name without the realm; one-part
    -- names may come bare (this realm) or with the realm (the usual form).
    local WORLDS = { { names = "two", sender = "full" }, { names = "one", sender = "short" }, { names = "one", sender = "full" } }
    for _, o in ipairs(WORLDS) do
        local label = (o.names == "two" and "「名字 姓氏」" or "一段名字") .. (o.sender == "short" and "、寄件人只有名字" or (o.names == "two" and "、寄件人兩段名字" or "、寄件人帶伺服器"))
        test("GF-001-D18 2 sync (" .. label .. "): written, changed, cleared, the item leaves and comes back", done(function()
            local w = newWorld(o)
            addClient(w, "A")
            local b = use(addClient(w, "B"))
            run(w, 5)
            b = use(w.clients.B)
            custodian(b)
            ok(run(w, 90, function() return rowOf(use(w.clients.A)) ~= nil end), "甲 sees the stock")
            b = use(w.clients.B)
            eq(b.BankStock.setNote(ITEM, NOTE), "saved", "乙 writes")
            local t = run(w, 90, function() return noteOn(use(w.clients.A)) == NOTE end)
            ok(t, "甲 sees the note")
            realPrint(string.format("     D18 %s: a note reaches the others after %.0f s", label, t or -1))
            local a = use(w.clients.A)
            local row, item = boardLine(a, ITEM)
            ok(row and row.note:GetText():find(NOTE, 1, true), "on 甲's 調貨看板 (GF-063-A)")
            ok(row and not row.noteBtn:IsShown(), "甲 (not a custodian) has no 備註 button")
            ok(table.concat(a.BankUI.tipLines(item.item.stock.stock), "\n"):find(NOTE, 1, true), "in 甲's tooltip")
            eq(a.BankStock.setNote(ITEM, "我也要寫"), "no-authority", "甲 cannot write")
            -- Changed.
            b = use(w.clients.B)
            b.BankStock.setNote(ITEM, "收費 40S")
            ok(run(w, 90, function() return noteOn(use(w.clients.A)) == "收費 40S" end), "the change comes")
            -- The item leaves 乙's bags: row and note gone; the note stays in 乙's save.
            b = use(w.clients.B)
            BAG[1] = nil
            bagsChanged()
            local d = b.BankStock.decodeNotes("KSN", wire(b))
            eq(d.notes[ITEM], nil, "not sent while the item is not in the stock")
            eq(b.BankStock.myNote(ITEM), "收費 40S", "still in 乙's save")
            ok(run(w, 90, function() return rowOf(use(w.clients.A)) == nil end), "甲: the row is gone")
            -- It comes back: the note too.
            b = use(w.clients.B)
            BAG[1] = { ITEM, 5 }
            bagsChanged()
            ok(run(w, 90, function() return noteOn(use(w.clients.A)) == "收費 40S" end), "back with its note")
            -- Cleared.
            b = use(w.clients.B)
            b.BankStock.setNote(ITEM, "")
            ok(run(w, 90, function() local r = rowOf(use(w.clients.A)); return r ~= nil and r.note == nil end), "cleared for 甲 too")
            -- 丙 logs in later: gets stock and notes (index / catch-up).
            b = use(w.clients.B)
            b.BankStock.setNote(ITEM2, "一組 10G")
            run(w, 40)
            local c = addClient(w, "C", { at = math.floor(w.clients.A.client.state.now) - 10 })
            collect(w, c)
            ok(run(w, 300, function() return noteOn(use(c), ITEM2) == "一組 10G" end), "丙 (logged in later) has the note")
        end))
    end

    ---------------------------------------------------------------------------
    -- 3. Old clients (0.16.25 - 0.16.27) and new ones together.
    ---------------------------------------------------------------------------

    test("GF-001-D18 3 an old client gets the notes and drops them; the stock still works", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A", { old = true })
        local b = use(addClient(w, "B"))
        run(w, 5)
        b = use(w.clients.B)
        custodian(b)
        b.BankStock.setNote(ITEM, NOTE)
        -- A long value too (several messages: B + D parts).
        local long = string.rep("長", 60)
        b.BankStock.setNote(ITEM2, long)
        ok(#wire(b) > 250, "the notes take more than one message: " .. #wire(b))
        ok(run(w, 120, function() local r = rowOf(use(w.clients.A)); return r ~= nil and r.total == 20 end), "the old client has the stock")
        run(w, 40)
        local a = use(w.clients.A)
        eq(a.Share.get(BID, "KSN"), nil, "and dropped the notes (group unknown)")
        eq(noteOn(a), nil, "no note shown, no error")
        -- An old client logging in later: catch-up lists KSN; it is skipped.
        local c = addClient(w, "C", { old = true, at = math.floor(w.clients.A.client.state.now) - 10 })
        collect(w, c)
        ok(run(w, 300, function() local r = rowOf(use(c)); return r ~= nil end), "a later old client gets the stock")
        eq(use(c).Share.get(BID, "KSN"), nil, "never the notes")
        if OLD_DIR then realPrint("     D18: the old client was the real code from " .. "GF_OLD_ADDON_DIR") end
    end))

    test("GF-001-D18 4 a new client with an old custodian: stock without notes; bad KSN values refused", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        local b = use(addClient(w, "B", { old = true }))
        run(w, 5)
        b = use(w.clients.B)
        BAG = { [1] = { ITEM, 20 } }
        installBags()
        eq(b.Bank.appoint({ guid = GUID.B }, "b"), "ok", "old 乙 appoints himself")
        b.Bank.setScope("bags", 0, true)
        b.BankStock.setConsent(true)
        ok(run(w, 120, function() return rowOf(use(w.clients.A)) ~= nil end), "the new client has the stock")
        local a = use(w.clients.A)
        eq(noteOn(a), nil, "no note")
        ok(a.BankStock.noteDiagText():find("別人的 0 則", 1, true), a.BankStock.noteDiagText())
        ok(boardLine(a, ITEM), "調貨看板 draws it (GF-063-A)")
        -- Values a later version or a broken client might send: refused whole.
        local K = a.BankStock
        local function refused(v) return K.decodeNotes("KSN", v) == nil end
        ok(refused("2;" .. a.Share.b36(ITEM) .. "=x"), "another format")
        ok(refused("1;" .. a.Share.b36(ITEM) .. "=" .. string.rep("長", 61)), "61 characters")
        ok(refused("1;" .. a.Share.b36(ITEM) .. "=%7Cc"), "an escaped |")
        ok(refused("1;" .. a.Share.b36(ITEM) .. "=a%0Ab"), "an escaped new line")
        ok(refused("1;zz=a,zz=b"), "the same item twice")
        ok(refused("1;0=a"), "item 0")
        ok(refused("1;a=b;c"), "a stray ;")
        ok(refused("1;" .. string.rep("a=b,", 1600)), "too long")
        ok(not refused("1;"), "no notes is fine")
        -- Such a record under 乙's id is not stored by the new client.
        local v = "2;" .. a.Share.b36(ITEM) .. "=x"
        local t = a.Share.serverNow()
        eq(a.Share.offer(BID, "KSN", t, a.Share.hash(v), v, true, BID), "invalid", "not stored")
        eq(noteOn(a), nil, "nothing shown")
    end))

    ---------------------------------------------------------------------------
    -- 5. Kept over a logout; kept while sharing is off; old ones pruned.
    ---------------------------------------------------------------------------

    test("GF-001-D18 5 notes stay after a relog and while sharing is off; unused ones go after 30 days", done(function()
        local w = newWorld({ names = "two" })
        local b = use(addClient(w, "B"))
        local K = b.BankStock
        custodian(b)
        eq(K.setNote(ITEM, NOTE), "saved", "written")
        local saved = wow.logout()
        local b2 = use(addClient(w, "B", { saved = saved, at = NOW + 3600 }))
        BAG = { [1] = { ITEM, 20 }, [2] = { ITEM2, 3 } }
        installBags()
        bagsChanged()
        K = b2.BankStock
        eq(K.myNote(ITEM), NOTE, "still there after logging in again")
        eq(noteOn(b2), NOTE, "and on the row")
        eq(K.decodeNotes("KSN", wire(b2)).notes[ITEM], NOTE, "and shared")
        -- Sharing off: 「1;」 goes out, the note stays.
        K.setConsent(false)
        eq(wire(b2), K.NOTE_EMPTY, "sharing off: no notes out")
        K.setConsent(true)
        wow.advance(1)
        eq(K.decodeNotes("KSN", wire(b2)).notes[ITEM], NOTE, "back when sharing again")
        -- The item leaves: kept 30 days, then gone at the next scan.
        BAG[1] = nil
        bagsChanged()
        local n = K.mine().notes[ITEM]
        ok(n and n.on == false, "kept, not in stock")
        n.seen = K.mine().notes[ITEM].seen - 29 * 86400
        bagsChanged()
        ok(K.mine().notes[ITEM], "29 days: still kept")
        K.mine().notes[ITEM].seen = b2.Share.serverNow() - 31 * 86400
        BAG[3] = { 2600, 1 }
        bagsChanged()
        eq(K.mine().notes[ITEM], nil, "31 days: gone")
        -- At most NOTE_MAX_KEPT: the oldest unused go first.
        local notes = K.mine().notes
        local now = b2.Share.serverNow()
        for i = 1, K.NOTE_MAX_KEPT + 5 do notes[10000 + i] = { s = "x", t = now, seen = now - i, on = false } end
        K.pruneNotes(notes, now)
        local count = 0
        for _ in pairs(notes) do count = count + 1 end
        eq(count, K.NOTE_MAX_KEPT, "kept at most " .. K.NOTE_MAX_KEPT)
        eq(notes[10000 + K.NOTE_MAX_KEPT + 5], nil, "the oldest went")
        -- A damaged save entry goes, the rest stays.
        local saved2 = wow.logout()
        local m = saved2.GreenFangToolkitDB.bank.stock[GUID.B]
        m.notes[ITEM2] = { s = "好的", t = now, seen = now, on = true }
        m.notes[777] = { s = "壞|cff", t = now, seen = now }
        m.notes.bad = "x"
        local b3 = use(addClient(w, "B", { saved = saved2, at = NOW + 7200 }))
        installBags()
        eq(b3.BankStock.myNote(ITEM2), "好的", "a good one is read")
        eq(b3.BankStock.mine().notes[777], nil, "a damaged one goes")
        eq(b3.BankStock.mine().notes.bad, nil, "and a broken key")
    end))

    ---------------------------------------------------------------------------
    -- 6. Nobody else writes 乙's notes.
    ---------------------------------------------------------------------------

    test("GF-001-D18 6 no authority: not written, not shown; a note under 乙's id from somebody else is undone", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        addClient(w, "D")
        local b = use(addClient(w, "B"))
        run(w, 5)
        b = use(w.clients.B)
        custodian(b)
        b.BankStock.setNote(ITEM, NOTE)
        ok(run(w, 90, function() return noteOn(use(w.clients.A)) == NOTE end), "甲 sees 乙's note")
        -- 丁 is no custodian: refused; a KSN 丁 writes anyway is not shown.
        local d = use(w.clients.D)
        eq(d.BankStock.setNote(ITEM, "假的"), "no-authority", "丁 cannot write")
        eq(d.Share.get(DID, "KSN"), nil, "no record")
        d.Share.ownRecord("KSN", "1;" .. d.Share.b36(ITEM) .. "=假的")
        run(w, 60)
        local a = use(w.clients.A)
        eq(noteOn(a), NOTE, "甲 still shows only 乙's note")
        ok(not table.concat(a.BankUI.tipLines(rowOf(a)), "\n"):find("假的", 1, true), "丁's never shows")
        -- 丁 sends a note under 乙's id, newer than 乙's: 乙 (online) does not
        -- take it and sends his own again after it; everybody ends with 乙's.
        local fake = "1;" .. d.Share.b36(ITEM) .. "=假的備註"
        local t = d.Share.serverNow() + 5
        local msg = "S1~V~" .. BID .. "~KSN~" .. d.Share.b36(t) .. "~" .. d.Share.hash(fake) .. "~" .. fake
        for _, k in ipairs({ "A", "B" }) do
            use(w.clients[k])
            wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", msg, "GUILD", chatName(w, "D"))
            collect(w, w.clients[k])
        end
        b = use(w.clients.B)
        eq(b.BankStock.decodeNotes("KSN", wire(b)).notes[ITEM], NOTE, "乙 did not take it")
        local back = run(w, 60, function()
            local x = use(w.clients.A)
            local rec = x.Share.get(BID, "KSN")
            return noteOn(x) == NOTE and rec and rec.t > t
        end)
        ok(back, "甲 is back to 乙's note")
        realPrint(string.format("     D18: a forged note under the custodian's id is undone after %.1f s", back or -1))
        -- 乙 has no note at all and 丁 sends one under 乙's id: 乙 answers 「1;」.
        b = use(w.clients.B)
        b.BankStock.setNote(ITEM, "")
        run(w, 60)
        b = use(w.clients.B)
        t = b.Share.serverNow() + 5
        msg = "S1~V~" .. BID .. "~KSN~" .. b.Share.b36(t) .. "~" .. b.Share.hash(fake) .. "~" .. fake
        for _, k in ipairs({ "A", "B" }) do
            use(w.clients[k])
            wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", msg, "GUILD", chatName(w, "D"))
            collect(w, w.clients[k])
        end
        ok(run(w, 60, function()
            local x = use(w.clients.A)
            local rec = x.Share.get(BID, "KSN")
            return noteOn(x) == nil and rec and rec.t > t
        end), "undone again: no note")
    end))

    test("GF-001-D18 7 a forged note for a custodian who never wrote one is undone too", done(function()
        local w = newWorld({ names = "two" })
        addClient(w, "A")
        local b = use(addClient(w, "B"))
        run(w, 5)
        b = use(w.clients.B)
        custodian(b)
        ok(run(w, 90, function() return rowOf(use(w.clients.A)) ~= nil end), "甲 sees the stock")
        b = use(w.clients.B)
        eq(b.Share.get(BID, "KSN"), nil, "乙 has no note record at all")
        local fake = "1;" .. b.Share.b36(ITEM) .. "=假的備註"
        local t = b.Share.serverNow() + 5
        local msg = "S1~V~" .. BID .. "~KSN~" .. b.Share.b36(t) .. "~" .. b.Share.hash(fake) .. "~" .. fake
        for _, k in ipairs({ "A", "B" }) do
            use(w.clients[k])
            wow.fireRaw("CHAT_MSG_ADDON", "GFTKS", msg, "GUILD", chatName(w, "D"))
            collect(w, w.clients[k])
        end
        b = use(w.clients.B)
        local rec = b.Share.get(BID, "KSN")
        ok(rec == nil or rec.v ~= fake, "乙 did not take it")
        ok(run(w, 60, function()
            local x = use(w.clients.A)
            local r = x.Share.get(BID, "KSN")
            return noteOn(x) == nil and r ~= nil and r.t > t
        end), "甲 got 乙's empty notes after the forgery")
    end))
end
