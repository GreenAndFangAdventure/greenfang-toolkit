-- GF-026-A3 (owner 2026-12-05; INVENTORY-2026-12b §4.1 / §4.2): feature names
-- follow the theme (爐石: 旅團名冊 / 臨時庫房 / 庫房; neutral: 公會名冊 /
-- 臨時倉庫 / 倉庫; 綠皮 unchanged), no 綠皮 words left in the other themes,
-- and the website / GF Sync parts and 匯入碼 only for a guild on the sync
-- list. Offline only; made-up names.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local LEGACY = "綠皮與獠牙冒險事務所"
    local HEARTH = "爐石休閒度假總部"
    local OTHER = "測試用隨便公會"
    local CASES = {
        { guild = LEGACY, id = "greenfang", directory = "職工名冊", bank = "臨時黑箱", short = "黑箱" },
        { guild = HEARTH, id = "hearth", directory = "旅團名冊", bank = "臨時庫房", short = "庫房" },
        { guild = OTHER, id = "neutral", directory = "公會名冊", bank = "臨時倉庫", short = "倉庫" },
    }

    local function login(guild, saved)
        local p = wow.defaultPlayer()
        p.guild = guild
        wow.reset({ player = p })
        local ns = wow.login(ADDON_DIR, saved)
        wow.advance(30)
        return ns
    end
    -- Every page, 同步與診斷, the probe page and every help line: all their words.
    local function everyText(ns)
        local F = ns.Framework
        for _, def in ipairs(F.availableModules()) do F.open(def.id) end
        ns.Diag.open()
        if ns.Probe and ns.Probe.Live then ns.Probe.Live.ui.open() end
        local out = {}
        -- (外觀's own button 「綠皮」 names the 綠皮 theme: that one stays)
        for _, t in ipairs(wow.allTexts()) do if t ~= ns.Themes.list.greenfang.label then out[#out + 1] = t end end
        for key in pairs(ns.Help.TEXT) do out[#out + 1] = ns.Help.legendLine(1, key) end
        for _, m in ipairs(ns.Notify.MODULES) do out[#out + 1] = m.text; out[#out + 1] = m.tip end
        for _, v in pairs(ns.Notify.MODULE_TEXT) do out[#out + 1] = v end
        for _, v in pairs(ns.NotifyUI.MODULE_SHORT) do out[#out + 1] = v end
        for _, v in pairs(ns.BankRequests.NOTIFY_TEXT) do out[#out + 1] = v end
        for _, v in pairs(ns.FlowText.TITLE) do out[#out + 1] = v end
        for _, key in ipairs({ "orders", "supply", "bank" }) do
            local okB, lines = pcall(ns.FlowText.lines, key)
            if okB and type(lines) == "table" then
                for _, l in ipairs(lines) do out[#out + 1] = type(l) == "table" and tostring(l.text or l[2] or "") or tostring(l) end
            end
        end
        for _, v in pairs(ns.NO_GUILD_TEXT) do out[#out + 1] = v end
        return out
    end

    for _, c in ipairs(CASES) do
        test("GF-026-A3 " .. c.id .. ": the left bar, the sub-tab, the help and every page say " .. c.directory .. "／" .. c.bank, function()
            local ns = login(c.guild)
            local Th, F = ns.Themes, ns.Framework
            eq(Th.currentId(), c.id, "theme")
            eq(Th.term("directory"), c.directory, "term directory")
            eq(Th.term("bank"), c.bank, "term bank"); eq(Th.term("bankShort"), c.short, "term bankShort")
            F.open("roster")
            eq(F.entryName("directory"), c.directory, "left bar")
            local seen = false
            for _, b in ipairs(F.navButtons()) do
                if b:IsShown() and b.entryKey == "directory" then seen = b:GetText():find(c.directory, 1, true) ~= nil end
            end
            ok(seen, "the left bar button reads " .. c.directory)
            ok(_G.GreenFangToolkit_MainWindow.TitleText:GetText():find("｜" .. c.directory, 1, true), "window title")
            F.open("bank")
            eq(F.pageTitle(F.get("bank")), c.bank, "the sub-tab")
            ok(ns.Help.legendLine(1, "bank_views"):find(c.bank, 1, true), "help line")
            eq(ns.SupplyUI.STOCK_TEXT, c.short, "the board's 黑箱 column")
            eq(ns.FlowText.TITLE.bank, c.bank .. "的流程", "流程 title")
            ok(ns.Help.legendLine(1, "nav"), "help")
            -- (the family name 爐邊的綠皮箱 is every theme's, not a 綠皮 word)
            local all = table.concat(everyText(ns), "\n"):gsub("爐邊的綠皮箱", "")
            ok(all:find(c.bank, 1, true), c.bank .. " shown")
            if c.id ~= "greenfang" then
                for _, word in ipairs({ "黑箱", "職工名冊", "綠皮" }) do
                    local at = all:find(word, 1, true)
                    ok(not at, "no 「" .. word .. "」 left: " .. (at and all:sub(math.max(1, at - 60), at + 40) or ""))
                end
            end
        end)
    end

    test("GF-026-A3 switching 外觀 rewrites the words from the 綠皮 originals (and back)", function()
        local ns = login(LEGACY)
        local Th = ns.Themes
        eq(ns.SupplyUI.STOCK_NAME, "臨時黑箱", "綠皮")
        Th.choose("hearth")
        eq(ns.SupplyUI.STOCK_NAME, "臨時庫房", "爐石")
        eq(ns.Notify.MODULE_TEXT.bank_request, "臨時庫房申領", "notify module name")
        eq(ns.NO_GUILD_TEXT.bank:find("臨時庫房", 1, true) ~= nil, true, "no-guild sentence")
        Th.choose("neutral")
        eq(ns.SupplyUI.STOCK_NAME, "臨時倉庫", "中性 (not 爐石 written over)")
        eq(ns.Framework.entryName("directory"), "公會名冊", "left bar")
        Th.choose("auto")
        eq(ns.SupplyUI.STOCK_NAME, "臨時黑箱", "back to 綠皮")
        eq(ns.Framework.entryName("directory"), "職工名冊", "back")
        eq(Th.tr("我保管的臨時黑箱，黑箱", "hearth"), "我保管的臨時庫房，庫房", "tr: long word first")
        eq(Th.tr("沒有那兩個字", "hearth"), "沒有那兩個字", "tr: nothing to change")
    end)

    test("GF-026-A3 the save and the messages keep their keys: nothing renamed in the data", function()
        local ns = login(HEARTH)
        local saved = wow.logout()
        local found = {}
        local function scan(t, path, depth)
            if depth > 12 then return end
            for k, v in pairs(t) do
                if type(v) == "string" and v:find("庫房", 1, true) then found[#found + 1] = path .. "." .. tostring(k) end
                if type(v) == "table" then scan(v, path .. "." .. tostring(k), depth + 1) end
            end
        end
        scan(saved.GreenFangToolkitDB, "db", 0)
        eq(table.concat(found, ", "), "", "no theme word in the save")
        eq(ns.Notify.MODULES[#ns.Notify.MODULES].key, "bank_request", "notify keys unchanged")
    end)

    ---------------------------------------------------------------------------
    -- Website and GF Sync only for a guild on the sync list
    ---------------------------------------------------------------------------

    local function heads(ns)
        local out = {}
        for i, h in ipairs(ns.Diag.heads()) do out[i] = { text = h:GetText(), shown = h:IsShown() } end
        return out
    end

    test("GF-026-A3 綠皮 (on the sync list): 同步與診斷, 匯入碼 and the location line as before", function()
        local ns = login(LEGACY)
        ns.Diag.open()
        local h = heads(ns)
        eq(h[1].text, "上傳到公會網站", "first title"); eq(h[2].text, "關於網站", "關於網站")
        ok(h[2].shown, "關於網站 shown")
        local gf = false
        for _, x in ipairs(h) do if x.text == "GF Sync 偵測" then gf = x.shown end end
        ok(gf, "GF Sync 偵測 shown")
        ns.Framework.open("orders")
        ok(ns.OrdersUI.pasteButton:IsShown(), "匯入碼 shown")
        eq(ns.Framework.syncColorKey(), "on", "version tip as before")
        ns.Sync.locationCommand("")
        local p = wow.printed()
        ok(p[#p]:find("公會內與網站看得到", 1, true), p[#p])
        eq(ns.Sync.notice(), "綠皮冒險工具箱會分享你的等級、職業、專業、配方和所在地給公會內有裝工具箱的人，並可能由他們上傳到公會網站。", "notice as before")
    end)

    for _, guild in ipairs({ HEARTH, OTHER }) do
        test("GF-026-A3 " .. guild .. " (not on the list): no website or GF Sync parts, no 匯入碼", function()
            local ns = login(guild)
            local w = ns.Diag.open()
            local h = heads(ns)
            eq(h[1].text, "網站同步", "plain first title")
            ok(h[1].shown, "the one line stays (says it does not upload)")
            for _, x in ipairs(h) do
                if x.text == "關於網站" or x.text == "GF Sync 偵測" then ok(not x.shown, x.text .. " hidden") end
            end
            -- The shown parts still lie one under the other, nothing on top of another.
            local K = GFTESTL_KIT
            if K then eq(table.concat(K.layoutProblems(w.content), " | "), "", "no overlap") end
            for _, t in ipairs(wow.allTexts()) do
                for _, bad in ipairs({ "上傳到公會網站", "下線後由 GF Sync 上傳", ns.Diag.SITE_NOTE, "GreenFangToolkit_Inbox" }) do
                    ok(not t:find(bad, 1, true), "no website talk: " .. t)
                end
            end
            ns.Framework.open("orders")
            ok(not ns.OrdersUI.pasteButton:IsShown(), "no 匯入碼")
            eq(ns.Framework.syncColorKey(), "nosite", "version tip")
            ok(not ns.Framework.SYNC_COLOR_TIP.nosite:find("上傳到公會網站", 1, true), "tip says no website")
            ns.Sync.locationCommand("")
            local p = wow.printed()
            ok(p[#p]:find("（公會內看得到", 1, true), p[#p])
            ok(not p[#p]:find("網站", 1, true), "no website")
        end)
    end

    test("GF-026-A3 the 綠皮 words written in the code are now neutral defaults (the theme sets its own)", function()
        local ns = login(OTHER)
        eq(ns.Framework.NAMES.page.supply, "調貨所", "neutral 調貨所")
        eq(ns.Framework.get("supply").title, "調貨所", "supply title")
        ok(ns.RecipeLink.TEXT.tip:find("到調貨所", 1, true), "recipe link")
        ok(ns.Sync.NOTICE:find("^工具箱會分享"), "the notice is written neutral")
        ok(ns.Sync.notice():find("^爐邊的綠皮箱會分享"), "and named by the theme")
        for _, file in ipairs({ "Framework.lua", "SupplyUI.lua", "RecipeLink.lua", "Sync.lua" }) do
            local fh = assert(io.open(ADDON_DIR .. "/" .. file, "rb"))
            local src = fh:read("*a"); fh:close()
            for line in src:gmatch("[^\n]+") do
                local code = line:gsub("%-%-.*$", "")
                ok(not code:find("綠皮調貨所", 1, true) and not code:find("綠皮冒險工具箱", 1, true), file .. ": " .. code)
            end
        end
    end)
end
