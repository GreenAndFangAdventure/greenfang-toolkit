-- 0.16.54 integration (claude-pm PM20): the places where the eight cross-guild
-- lines (GF-035-A～H) meet. Offline only: the channel API is mocked here
-- (made-up names); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local ME = "測試甲-測試伺服器"
    local OUT = "外人-別的伺服器"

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
    local function lastSent(kind)
        local last
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKX" and (m.msg:find("^X1~" .. kind .. "~") or m.msg == "X1~" .. kind) then last = m end
        end
        return last
    end
    local function from(sender, text)
        wow.fire("CHAT_MSG_ADDON", "GFTKX", text, "CHANNEL", sender)
    end
    local function connect(ns)
        ns.CrossGuild.setOn(true)
        wow.advance(30)
        from(ME, lastSent("H").msg)
        wow.advance(3)
        eq(ns.CrossGuild.status().state, "ok", "connected")
    end
    local function key(ns, sender) return ns.CrossGuild.keyOf(wow.serverName(sender)) end

    test("int-0.16.54 no guild: 委託、冒險、調貨 open only while 跨公會 is on; the others stay closed", done(function()
        chanAPI()
        local ns = login({ inGuild = false })
        for _, page in ipairs({ "orders", "adventure", "supply", "recipes", "roster", "bank" }) do
            eq(ns.noGuildClosed(page), ns.NO_GUILD_TEXT[page], page .. ": its sentence while off (as 0.16.53)")
        end
        connect(ns)
        for _, page in ipairs({ "orders", "adventure", "supply" }) do
            eq(ns.noGuildClosed(page), nil, page .. ": open while on")
        end
        for _, page in ipairs({ "recipes", "roster", "bank", "guildBank" }) do
            eq(ns.noGuildClosed(page), ns.NO_GUILD_TEXT[page], page .. ": still closed")
        end
        -- The 委託 page itself opens and draws without a guild.
        ns.Framework.open("orders")
        ns.OrdersUI.refresh()
        ok(ns.Framework.panel("orders"), "the orders page is there")
        ns.CrossGuild.setOn(false)
        wow.advance(6)
        eq(ns.noGuildClosed("orders"), ns.NO_GUILD_TEXT.orders, "switched off: closed again")
    end))

    test("int-0.16.54 with a guild nothing changes: noGuildClosed is nil either way", done(function()
        chanAPI()
        local ns = login()
        eq(ns.noGuildClosed("orders"), nil, "off")
        connect(ns)
        eq(ns.noGuildClosed("orders"), nil, "on")
    end))

    test("int-0.16.54 X6 指定 reaches X3's Orders.openNew: an outside crafter becomes xgTo", done(function()
        chanAPI()
        local ns = login()
        connect(ns)
        ok(type(ns.Orders.openNew) == "function", "X3 gives openNew")
        local captured
        local real = ns.OrdersUI.openOrder
        ns.OrdersUI.openOrder = function(o) captured = o; return o end
        local k = key(ns, OUT)
        ns.XgRecipes.order({ id = 12345, skill = 185 }, { key = k })
        eq(captured and captured.xgTo, k, "designated to the outside crafter")
        eq(captured.crafter, nil, "not a guild crafter")
        eq(captured.recipe, 12345, "the recipe")
        eq(captured.skill, 185, "the profession")
        captured = nil
        ns.XgRecipes.order({ id = 12345, skill = 185 }, nil)
        eq(captured and captured.xgTo, nil, "發給所有會做的人: nobody designated")
        eq(captured.scope, "x", "across guilds")
        ns.OrdersUI.openOrder = real
    end))

    test("int-0.16.54 X5 on X3's rows: rowButton answers xg views; the row draws 推薦 and 不推薦", done(function()
        chanAPI()
        local ns = login()
        connect(ns)
        local R = ns.Recommend
        local me, out = ns.CrossGuild.myKey(), key(ns, OUT)
        local t = ns.Share.serverNow()
        eq(R.onCrossView({ xg = true, state = "deal", id = "x9.1", xgCustomerKey = out, xgCrafterKey = me, closedAt = t - 60 }), true, "the deal is kept")
        local rb = R.rowButton({ xg = true, state = "deal", id = "x9.1" })
        ok(rb and rb.neg, "推薦 and 不推薦 for the xg row")
        -- The order row's buttons: fill one row by hand with the xg view.
        local UI = ns.OrdersUI
        local b = CreateFrame("Button", nil, UIParent)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.badge = b:CreateTexture(nil, "OVERLAY")
        b.cd = CreateFrame("Cooldown", nil, b)
        UI.fillNegButton(b, { id = "x9.1" }, rb.neg)
        eq(b.action, "neg", "the 不推薦 button")
        eq(b.tip, R.BUTTON_NEG[rb.neg.name], "named " .. R.BUTTON_NEG[rb.neg.name])
        b:GetScript("OnClick")(b)
        wow.advance(6)
        eq(R.crossHalf("x9.1").ev, "-", "pressed: 不推薦 on my half")
    end))

    test("int-0.16.54 the recipes tooltip of an outside crafter uses Recommend.statTextKey", done(function()
        chanAPI()
        local ns = login()
        local R = ns.Recommend
        local asked = {}
        local realT, realK = R.statText, R.statTextKey
        R.statText = function(g) asked.guid = g; return nil end
        R.statTextKey = function(k) asked.key = k; return "成交 1 單（1 人）" end
        local lines = {}
        local realAdd = GameTooltip.AddLine
        GameTooltip.AddLine = function(_, s) lines[#lines + 1] = s end
        ns.Recipes.crafterTip({ member = { name = "外人", key = "外人-別的伺服器", outside = false }, fee = { GetText = function() return "" end } })
        GameTooltip.AddLine = realAdd
        R.statText, R.statTextKey = realT, realK
        eq(asked.key, "外人-別的伺服器", "asked by author key")
        eq(asked.guid, nil, "not as a guid")
        local found = false
        for _, s in ipairs(lines) do if s == "成交 1 單（1 人）" then found = true end end
        ok(found, "the line is shown")
    end))
end
