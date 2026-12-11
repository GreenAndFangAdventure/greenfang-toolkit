-- GF-039-A: 職工名冊「所有人」 (D-031 A, D-032 point 14). Offline only: the
-- channel API is mocked (made-up names); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local MATE = "測試乙-測試伺服器"          -- in my guild's roster
    local OUT = "外人-別的伺服器"             -- another guild
    local LONE = "獨行俠-別的伺服器"          -- no guild
    local RELAYER = "轉述者-別的伺服器"

    local function chanAPI()
        local c = { ids = {}, nextId = 5 }
        JoinTemporaryChannel = function(name)
            c.ids[name:lower()] = c.nextId
            c.nextId = c.nextId + 1
        end
        LeaveChannelByName = function(name) c.ids[tostring(name):lower()] = nil end
        GetChannelName = function(name)
            local id = c.ids[tostring(name):lower()]
            if id then return id, name end
            return 0, nil
        end
        GetChannelList = function()
            local r = {}
            for n, id in pairs(c.ids) do r[#r + 1] = id; r[#r + 1] = n; r[#r + 1] = false end
            return unpack(r)
        end
        return c
    end
    local function clearAPI()
        JoinTemporaryChannel, LeaveChannelByName, GetChannelName, GetChannelList = nil, nil, nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(opts, saved)
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR, saved)
        ns.CrossGuild.random = function(a) return a end
        return ns
    end
    local function xsent(kind)
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (not kind or m.msg:find("^X1~" .. kind .. "~")) then out[#out + 1] = m end
        end
        return out
    end
    local function lastSent(kind) local l = xsent(kind); return l[#l] end
    local function from(sender, text, chatType)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, chatType or "CHANNEL", sender)
    end
    local function connect(ns)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        from(ME, lastSent("H").msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end
    local function hello(ns, sender, guild)
        from(sender, ns.CrossGuild.encode("H", { "1", "0.16.55", ns.CrossGuild.esc(guild or ""), "", "" }))
    end
    local verN = 0
    local function card(ns, sender, fields)
        verN = verN + 1
        local X = ns.CrossGuild
        local t = {}
        for i = 1, 4 do t[i] = X.esc(fields[i] or "") end
        from(sender, "X1~E~" .. ns.Share.b36(ns.Share.serverNow() + verN) .. "~" .. table.concat(t, ";"))
    end
    local function rowFor(ns, sender)
        for _, r in ipairs(ns.Everyone.rows("")) do if r.author == key(ns, sender) then return r end end
    end
    local function plain(t) return (tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function pageIds(ns)
        local t = {}
        for _, d in ipairs(ns.Framework.pagesOf("directory")) do t[#t + 1] = d.id end
        return table.concat(t, ",")
    end

    ---------------------------------------------------------------------------
    -- Off: 職工名冊 exactly as 0.16.55
    ---------------------------------------------------------------------------

    test("GF-039-A off: 所有人 shows how to turn it on, no db.xg, nothing sent", done(function()
        chanAPI()
        local ns = login()
        local EV = ns.Everyone
        ok(EV, "ns.Everyone loaded")
        eq(EV.enabled(), false, "off by default")
        -- 0.16.57 (owner「加提示」): the tab is always there; off, it says how to turn it on.
        eq(pageIds(ns), "roster,everyone", "職工名冊: 在籍職工 and 所有人")
        ns.Framework.open("roster")
        local tabs = {}
        for _, b in ipairs(ns.Framework.subTabButtons()) do if b:IsShown() then tabs[#tabs + 1] = plain(b:GetText()) end end
        eq(table.concat(tabs, ","), "在籍職工,所有人", "two sub-tabs")
        eq(ns.Framework.select("everyone").id, "everyone", "the page opens")
        eq(EV.empty:GetText(), EV.OFF_TEXT, "the off sentence")
        ok(EV.offHint:IsShown() and EV.offHint.button:IsShown(), "打開跨公會 shown")
        eq(plain(EV.offHint.button:GetText()), "打開跨公會", "button text")
        ok(not EV.cardButton:IsShown() and not EV.filterBar:IsShown() and not EV.searchBox:IsShown(), "no card button, filter, search while off")
        wow.click(EV.offHint.button)
        ok(ns.CrossGuildUI.window() and ns.CrossGuildUI.window():IsShown(), "the button opens the 跨公會 window")
        ns.CrossGuildUI.window():Hide()
        eq((EV.save({ on = true })), false, "saving does nothing")
        eq(EV.myItem(), nil, "no card")
        eq(#EV.rows(""), 0, "no rows")
        wow.advance(60)
        eq(#xsent(), 0, "nothing on GFTKX")
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.xg, nil, "no xg table")
        local list = table.concat(wow.TOC_FILES, ",")
        ok(list:find("XgRecipes.lua,Everyone.lua", 1, true), "Everyone.lua appended after XgRecipes.lua")
        local f = assert(io.open(ADDON_DIR .. "/Everyone.lua", "rb"))
        local src = f:read("*a"):gsub("%-%-[^\n]*", "")
        f:close()
        for _, name in ipairs({ "SendChatMessage", "ChatFrame_RemoveChannel", "SendAddonMessage" }) do
            ok(not src:find(name, 1, true), "Everyone.lua does not use " .. name)
        end
    end))

    test("GF-039-A on: 所有人 under 職工名冊; switching off goes back to 在籍職工 and forgets the cards", done(function()
        chanAPI()
        local ns = login()
        local EV, F = ns.Everyone, ns.Framework
        connect(ns)
        eq(pageIds(ns), "roster,everyone", "在籍職工 then 所有人")
        eq(F.pageTitle(F.get("everyone")), "所有人", "tab name")
        F.open("everyone")
        eq(F.current(), "everyone", "open")
        local tabs = {}
        for _, b in ipairs(F.subTabButtons()) do if b:IsShown() then tabs[#tabs + 1] = plain(b:GetText()) end end
        eq(table.concat(tabs, ","), "在籍職工,所有人", "two sub-tabs")
        hello(ns, OUT, "別的公會")
        card(ns, OUT, { "MAGE", "60", "", "" })
        ok(ns.db.xg.ev and ns.db.xg.ev.E and ns.db.xg.ev.E[key(ns, OUT)], "stored in db.xg.ev.E")
        ok(EV.cardButton:IsShown() and EV.filterBar:IsShown() and not EV.offHint:IsShown(), "on: the page, no off hint")
        ns.CrossGuild.setOn(false)
        eq(F.current(), "everyone", "stays on 所有人 (0.16.57)")
        eq(EV.empty:GetText(), EV.OFF_TEXT, "now the off sentence")
        ok(EV.offHint:IsShown() and not EV.cardButton:IsShown(), "off hint back, card button gone")
        eq(#EV.rows(""), 0, "no rows")
        eq(ns.db.xg.ev, nil, "cards forgotten")
    end))

    ---------------------------------------------------------------------------
    -- My card
    ---------------------------------------------------------------------------

    test("GF-039-A my card: off by default, only the chosen fields, per character, withdrawn when closed", done(function()
        chanAPI()
        local ns = login()
        local EV, X = ns.Everyone, ns.CrossGuild
        connect(ns)
        wow.advance(5)
        eq(EV.mine().on, false, "off by default")
        eq(#xsent("E"), 0, "no card sent")
        ok(EV.save({ on = true, f = { c = true, l = true, p = true, s = true }, s = "找人一起打黑石深淵" }), "saved")
        wow.advance(2)
        local m = lastSent("E")
        ok(m, "E sent")
        local item = m.msg:match("^X1~E~[^~]+~(.*)$")
        local parts = X.split(item, ";")
        eq(#parts, 4, "four fields: class, level, professions, text")
        eq(X.unesc(parts[1]), wow.state.player.classToken, "class token")
        eq(X.unesc(parts[2]), tostring(wow.state.player.level), "level")
        eq(X.unesc(parts[4]), "找人一起打黑石深淵", "text")
        ok(not item:find("%d+%.%d+;%d+%.%d+"), "no coordinates")
        -- Only class: the others empty.
        ok(EV.save({ on = true, f = { c = true, l = false, p = false, s = false }, s = "" }), "saved")
        wow.advance(2)
        item = lastSent("E").msg:match("^X1~E~[^~]+~(.*)$")
        parts = X.split(item, ";")
        eq(parts[2] or "", "", "no level"); eq(parts[3] or "", "", "no professions"); eq(parts[4] or "", "", "no text")
        -- Per character: another character of the account has no card.
        local guid = ns.selfGUID()
        ok(ns.db.xg.cfg.ev[guid].on, "kept under this character's GUID")
        ns.db.xg.cfg.ev[guid] = nil
        eq(EV.myItem(), nil, "another character: off")
        ns.db.xg.cfg.ev[guid] = { on = true, f = { c = true, l = true, p = true, s = true }, s = "" }
        -- Closing it: an empty E (the withdrawal).
        local before = #xsent("E")
        ok(EV.save({ on = false }), "closed")
        wow.advance(2)
        eq(#xsent("E"), before + 1, "one more E")
        ok(lastSent("E").msg:match("^X1~E~[^~]+~$"), "empty: withdrawn (" .. lastSent("E").msg .. ")")
        -- While closed the heartbeat sends at most one more empty E (the core's own withdrawal), then nothing.
        before = #xsent("E")
        wow.advance(3700)
        ok(#xsent("E") <= before + 1, "at most one more")
        for i = before + 1, #xsent("E") do ok(xsent("E")[i].msg:match("^X1~E~[^~]+~$"), "empty") end
        before = #xsent("E")
        wow.advance(3700)
        eq(#xsent("E"), before, "then nothing while closed")
    end))

    test("GF-039-A my card: blocked or long text is not saved; closing offline is sent on connect", done(function()
        chanAPI()
        local ns = login()
        local EV = ns.Everyone
        connect(ns)
        local okSave, why = EV.save({ on = true, s = "加line買便宜金幣" })
        eq(okSave, false, "blocked"); ok(why, "a reason")
        eq(EV.mine().on, false, "nothing changed")
        okSave, why = EV.save({ on = true, s = string.rep("字", 41) })
        eq(okSave, false, "41 characters"); eq(why, "long", "long")
        eq(EV.blockedText("long"), "超過 40 字", "said in words")
        ok(EV.save({ on = true, s = string.rep("字", 40) }), "40 is fine")
        wow.advance(2)
        ok(#xsent("E") >= 1, "sent")
        -- Next session: closed before the channel is up -> withdrawn once it is.
        local saved = wow.logout()
        clearAPI(); chanAPI()
        ns = login(nil, saved)
        EV = ns.Everyone
        ok(EV.save({ on = false }), "closed offline")
        ok(EV.settings(false).wd, "a withdrawal is pending")
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        from(ME, lastSent("H").msg)
        wow.advance(5)
        ok(lastSent("E") and lastSent("E").msg:match("^X1~E~[^~]+~$"), "the empty E went out on connect")
        eq(EV.settings(false).wd, nil, "no longer pending")
    end))

    ---------------------------------------------------------------------------
    -- Other people's cards
    ---------------------------------------------------------------------------

    test("GF-039-A cards: outside and same guild shown with their tags; bad ones dropped; not relayed", done(function()
        chanAPI()
        local ns = login()
        local EV, X = ns.Everyone, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        hello(ns, MATE, "綠皮與獠牙冒險事務所")
        card(ns, OUT, { "MAGE", "60", "164:300:1.185:150:0", "收鐵礦" })
        card(ns, LONE, { "", "", "", "" })
        card(ns, MATE, { "PRIEST", "42", "", "" })
        local r = rowFor(ns, OUT)
        ok(r, "outside card")
        eq(r.rec.c, "MAGE", "class"); eq(r.rec.l, 60, "level"); eq(r.rec.s, "收鐵礦", "text")
        eq(#r.rec.prof, 2, "two professions"); eq(r.rec.prof[1].active, true, "taking orders")
        ok(EV.profText(r.rec.prof):find("（接單中）", 1, true), "接單中 shown")
        ok(r.label:find("其他公會", 1, true), "tag: " .. r.label)
        local l = rowFor(ns, LONE)
        ok(l, "an empty card is fine (only the name)")
        eq(l.label, "沒有公會", "no guild tag")
        local mate = rowFor(ns, MATE)
        ok(mate, "same guild kept")
        eq(mate.label, "同公會", "同公會 tag")
        -- Dropped: blocked text, bad fields.
        local before = #EV.rows("")
        card(ns, "壞人-別的伺服器", { "MAGE", "60", "", "加line買金幣" })
        card(ns, "怪人-別的伺服器", { "mage!", "", "", "" })
        card(ns, "超人-別的伺服器", { "", "999", "", "" })
        card(ns, "多人-別的伺服器", { "", "", "1:1:1.2:1:1.3:1:1.4:1:1.5:1:1.6:1:1.7:1:1", "" })
        card(ns, "長人-別的伺服器", { "", "", "", string.rep("字", 41) })
        eq(#EV.rows(""), before, "five bad cards dropped")
        -- Not relayed (a card is withdrawn by its owner).
        from(RELAYER, "X1~R~" .. X.esc(key(ns, "遠人-別的伺服器")) .. "~E~" .. ns.Share.b36(ns.Share.serverNow()) .. "~MAGE;60;;")
        eq(X.stats.drop["relay-kind"], 1, "relay of E dropped")
        -- Withdrawn: gone (one E a sender every 10 s, contract §14.2).
        wow.advance(11)
        verN = verN + 1
        from(OUT, "X1~E~" .. ns.Share.b36(ns.Share.serverNow() + verN) .. "~")
        eq(rowFor(ns, OUT), nil, "withdrawn")
        -- Search: name, class, profession, text.
        wow.advance(11)
        card(ns, OUT, { "MAGE", "60", "164:300:1", "收鐵礦" })
        eq(#EV.rows("鐵礦"), 1, "by text")
        eq(#EV.rows(EV.className("PRIEST")), 1, "by class")
        eq(#EV.rows(EV.skillName(164)), 1, "by profession")
    end))

    test("GF-039-A cards: filter bar and black list; my own card first; kept 7 days at most", done(function()
        chanAPI()
        local ns = login()
        local EV, X = ns.Everyone, ns.CrossGuild
        connect(ns)
        hello(ns, OUT, "別的公會")
        hello(ns, LONE, "")
        card(ns, OUT, { "MAGE", "60", "", "" })
        card(ns, LONE, { "ROGUE", "20", "", "" })
        eq(#EV.rows(""), 2, "two")
        X.setFilter("o", false)
        eq(#EV.rows(""), 1, "其他公會 off")
        eq(EV.rows("")[1].author, key(ns, LONE), "only the one with no guild")
        X.setFilter("o", true)
        ok(X.addBlack(key(ns, LONE), "x"), "black")
        eq(#EV.rows(""), 1, "black list filtered")
        X.setFilter("b", true)
        eq(#EV.rows(""), 2, "顯示黑名單")
        X.setFilter("b", false)
        -- My card first, tagged 我自己.
        ok(EV.save({ on = true }), "my card on")
        local rows = EV.rows("")
        eq(rows[1].me, true, "me first"); eq(rows[1].label, "我自己", "tag")
        eq(EV.canBlack(rows[1]), false, "cannot black myself")
        -- 7 days unheard: gone.
        for _, e in pairs(ns.db.xg.ev.E) do e.at = e.at - EV.KEEP - 60 end
        rows = EV.rows("")
        eq(#rows, 1, "only mine left")
    end))

    test("GF-039-A heartbeat: at least 30 minutes, longer on a crowded channel", done(function()
        chanAPI()
        local ns = login()
        local EV = ns.Everyone
        connect(ns)
        eq(EV.interval(), 1800, "few people: 1800 s")
        for i = 1, 499 do hello(ns, "路人" .. i .. "-別的伺服器", "") end
        eq(EV.interval(), 2500, "500 people: 2500 s (0.2 E a second on the channel)")
        eq(ns.CrossGuild.kinds.E.interval, 2500, "the core reads it")
        eq(ns.CrossGuild.kinds.E.cap, 1, "one card per person")
        eq(ns.CrossGuild.kinds.E.relay, nil, "not relayed")
    end))

    ---------------------------------------------------------------------------
    -- No guild, the recipe page, the page's layout
    ---------------------------------------------------------------------------

    test("GF-039-A no guild: 所有人 opens while on; 在籍職工 keeps its sentence; no 配方 button", done(function()
        chanAPI()
        local ns = login({ inGuild = false })
        local EV, F = ns.Everyone, ns.Framework
        eq(pageIds(ns), "roster,everyone", "off: 所有人 is there too (with the off sentence)")
        eq(ns.UI.unavailableText(), ns.NO_GUILD_TEXT.roster, "roster sentence")
        connect(ns)
        eq(pageIds(ns), "roster,everyone", "on: 所有人 too")
        F.open("everyone")
        eq(F.closedPanel() == nil or not F.closedPanel():IsShown(), true, "not closed")
        eq(ns.UI.unavailableText(), ns.NO_GUILD_TEXT.roster, "roster still closed with its sentence")
        hello(ns, OUT, "別的公會")
        card(ns, OUT, { "MAGE", "60", "164:300:1", "" })
        local r = rowFor(ns, OUT)
        eq(EV.canOpenRecipes(r), false, "工匠配方 is closed without a guild")
        ok(EV.save({ on = true }), "my card works without a guild")
    end))

    test("GF-039-A 配方: opens 工匠配方 on the person (asks his whole list), no recipe data sent", done(function()
        chanAPI()
        local ns = login()
        local EV, R, XR = ns.Everyone, ns.Recipes, ns.XgRecipes
        connect(ns)
        XR.setScope("g")
        hello(ns, OUT, "別的公會")
        card(ns, OUT, { "MAGE", "60", "185:150:0.164:300:1", "" })
        local r = rowFor(ns, OUT)
        eq(EV.firstSkill(r), 164, "the one taking orders first")
        ok(EV.canOpenRecipes(r), "can open")
        local eBefore = #xsent("E")
        ok(EV.openRecipes(r), "opened")
        eq(ns.Framework.current(), "recipes", "工匠配方")
        eq(R.state.query, ns.shortName(wow.serverName(OUT)), "searched by his name")
        eq(XR.scope(), "a", "not 只看公會 any more")
        wow.advance(2)
        local g = lastSent("G")
        ok(g and g.chatType == "WHISPER", "his whole list asked for (G, whisper)")
        eq(#xsent("E"), eBefore, "no card sent")
        eq(#xsent("B"), 0, "no recipe data sent")
        -- A same-guild member: by GUID.
        hello(ns, MATE, "綠皮與獠牙冒險事務所")
        card(ns, MATE, { "PRIEST", "42", "197:200:0", "" })
        ok(EV.openRecipes(rowFor(ns, MATE)), "member")
        ok(R.state.guid ~= nil, "the member's GUID")
    end))

    test("GF-039-A layout: nothing overlaps, buttons 2-4 characters and 30 px", done(function()
        chanAPI()
        local ns = login()
        local EV, F = ns.Everyone, ns.Framework
        connect(ns)
        hello(ns, OUT, "別的公會")
        card(ns, OUT, { "MAGE", "60", "164:300:1.185:150:0", "收鐵礦" })
        F.open("everyone")
        wow.advance(2)
        local p = EV.panel()
        local function label(b) return plain(b.label and b.label._text or (b.GetText and b:GetText()) or "") end
        local function chars(s) local n = 0; for _ in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end; return n end
        for _, b in ipairs({ EV.cardButton, EV.actionBar.whisper, EV.actionBar.recipes, EV.actionBar.black }) do
            local t = label(b)
            ok(chars(t) >= 2 and chars(t) <= 4, "2-4 characters: " .. t)
            eq(b._h, 30, "30 px: " .. t)
        end
        -- The tool bar: 我的名片, the status, 搜尋 and its box, the count; no overlap.
        local function rect(o, w, h) local pt = o._points[1]; return pt[4], -pt[5], pt[4] + w, -pt[5] + h end
        local boxes = {
            { "我的名片", rect(EV.cardButton, EV.cardButton._w, 30) },
            { "status", rect(EV.status, wow.textWidth("目前：不公開", EV.status._font), 16) },
            { "search", rect(EV.searchBox, EV.searchBox._w, 30) },
            { "count", rect(EV.countIcon, 20, 20) },
        }
        for i = 1, #boxes do
            for j = i + 1, #boxes do
                local a, b = boxes[i], boxes[j]
                ok(not (a[2] < b[4] - 1 and b[2] < a[4] - 1 and a[3] < b[5] - 1 and b[3] < a[5] - 1), a[1] .. " × " .. b[1])
            end
        end
        ok(boxes[4][4] <= F.PANEL_WIDTH, "count inside the page")
        -- Columns fit the row.
        local last = EV.COLUMNS[#EV.COLUMNS]
        eq(last.x + last.w, EV.ROW_WIDTH, "columns fill the row exactly")
        -- The rows: one per card, the selected person's buttons.
        eq(#EV.shownRows(), 1, "one row")
        EV.select(EV.shownRows()[1])
        ok(EV.actionBar.whisper:IsShown() and EV.actionBar.recipes:IsShown() and EV.actionBar.black:IsShown(), "three buttons")
        local x1 = EV.actionBar.whisper._points[1][4]
        local x2 = EV.actionBar.recipes._points[1][4]
        local x3 = EV.actionBar.black._points[1][4]
        ok(x1 + EV.actionBar.whisper._w <= x2 and x2 + EV.actionBar.recipes._w <= x3, "in a row, not overlapping")
        -- 我的名片 window: the check boxes, the box and the two buttons.
        local w = EV.openCard()
        ok(w:IsShown(), "shown")
        eq(label(w.save), "儲存", "儲存"); eq(label(w.cancel), "取消", "取消")
        eq(w.save._h, 30, "30 px")
        local sx = w.save._points[1][4]
        local cx = w.cancel._points[1][4]
        ok(-sx >= -cx + w.cancel._w, "儲存 left of 取消, not overlapping")
        w.draft.on = true; w.sync()
        w.edit:SetText("找公會")
        w.save:GetScript("OnClick")(w.save)
        eq(EV.mine().on, true, "saved from the window")
        eq(EV.mine().s, "找公會", "text saved")
        eq(w:IsShown(), false, "closed")
        EV.refresh()
        eq(plain(EV.status:GetText()), "目前：公開中", "status")
    end))
end
