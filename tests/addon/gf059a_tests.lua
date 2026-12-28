-- GF-059-A (D-037, before CurseForge): a guild without the website and a
-- computer without GF Sync no longer read words about them; a guild on the
-- sync list (the 綠皮 theme) keeps the old words. Offline only; made-up names.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local SITE = "綠皮與獠牙冒險事務所" -- on the sync list (the default test player's guild)
    local OTHER = "測試用隨便公會"

    local function login(guild)
        local p = wow.defaultPlayer()
        if guild then p.guild = guild; wow.reset({ player = p }) else wow.reset({ inGuild = false }) end
        local ns = wow.login(ADDON_DIR)
        wow.advance(30)
        return ns
    end
    local function has(s, word) return tostring(s or ""):find(word, 1, true) ~= nil end
    local function tipOf(ns, key)
        for _, r in ipairs(ns.NotifyUI.settingsRows()) do if r.key == key then return r.tip end end
    end
    local function diagTexts()
        local out = {}
        for _, o in ipairs(wow.allObjects()) do
            if o._kind == "FontString" and o._text and o.IsVisible and o:IsVisible() then out[#out + 1] = tostring(o._text) end
        end
        return table.concat(out, "\n")
    end

    test("GF-059-A site guild: the old words stay (同步、事件、公會銀行、說明、通知、匯出)", function()
        local ns = login(SITE)
        eq(ns.Sync.mentionSite(), true, "site guild")
        ok(has(ns.Sync.statusText(), "GF Sync 會在你下線後讀取"), "status: " .. ns.Sync.statusText())
        ok(has(ns.Events.diagText(), "尚未接 GF Sync：只存在這台電腦"), "events")
        ok(has(ns.Events.diagText(), "待上傳 "), "events: 待上傳")
        eq(ns.GuildBank.storageText(), ns.GuildBank.STORE_TEXT.none, "bank: the old line")
        ok(has(ns.GuildBank.STORE_TEXT.none, "沒有 GF Sync"), "bank words")
        eq(ns.Help.textOf("set_state")[2], "工具箱資料和網站同步得順不順利。", "help")
        eq(tipOf(ns, "order_new"), "有人指定我做的委託（含網站下單）", "notify")
        eq(ns.UI.exportJsonName(), "JSON（供網站匯入）", "export name")
        eq(ns.UI.exportInstruction(), ns.UI.EXPORT_INSTRUCTION, "export instruction")
        ok(has(ns.UI.EXPORT_INSTRUCTION, "網站匯入時按 part 合併"), "old instruction")
        GreenFangToolkit_Inbox = "x"
        eq(ns.GuildBank.storageText(), ns.GuildBank.STORE_TEXT.sync, "with GF Sync: as before")
        GreenFangToolkit_Inbox = nil
    end)

    for _, guild in ipairs({ OTHER, false }) do
        local label = guild and "other guild" or "no guild"
        test("GF-059-A " .. label .. ", no GF Sync: no 網站下單, GF Sync or 待上傳 words", function()
            local ns = login(guild or nil)
            eq(ns.Sync.mentionSite(), false, "not a site guild, no GF Sync")
            local st = ns.Sync.statusText()
            eq(st, ns.Sync.otherGuildNote(), "status is the note alone")
            ok(not has(st, "GF Sync") and not has(st, "待上傳"), "status: " .. st)
            local ev = ns.Events.diagText()
            ok(not has(ev, "GF Sync") and not has(ev, "待上傳"), "events: " .. ev)
            ok(has(ev, ns.Events.LOCAL_TEXT) and has(ev, "容量 "), "events: kept here, the capacity")
            eq(ns.GuildBank.storageText(), ns.GuildBank.STORE_TEXT.plain, "bank: the plain line")
            ok(not has(ns.GuildBank.STORE_TEXT.plain, "GF Sync") and not has(ns.GuildBank.STORE_TEXT.plain, "網站"), "plain bank words")
            ok(has(ns.GuildBank.STORE_TEXT.plain, "匯出"), "still says how to keep it")
            local h = ns.Help.textOf("set_state")
            eq(h[1], "同步狀態", "help title")
            ok(not has(h[2], "網站") and not has(h[2], "GF Sync"), "help: " .. h[2])
            eq(tipOf(ns, "order_new"), "有人指定我做的委託", "notify")
            eq(ns.UI.exportJsonName(), "JSON（給程式讀）", "export name")
            eq(ns.UI.exportInstruction(), ns.UI.EXPORT_INSTRUCTION_PLAIN, "export instruction")
            ok(not has(ns.UI.EXPORT_INSTRUCTION_PLAIN, "網站"), "plain instruction")
            -- The export window itself says the plain words.
            ns.UI.showExport({ parts = { "{}" }, format = "json" })
            local all = diagTexts()
            ok(has(all, ns.UI.EXPORT_INSTRUCTION_PLAIN), "export window: plain instruction")
            -- 同步與診斷: no GF Sync anywhere on the page.
            ns.Diag.open()
            all = diagTexts()
            ok(not has(all, "GF Sync"), "同步與診斷 has no GF Sync:\n" .. all)
            ok(has(all, ns.Events.LOCAL_TEXT) and has(all, ns.Sync.otherGuildNote()), "the page was read: " .. all:sub(1, 200))
            if guild then ok(has(all, ns.GuildBank.STORE_TEXT.plain), "the bank's plain line on the page") end
        end)
    end

    test("GF-059-A other guild with GF Sync seen: GF Sync words are back where they are true", function()
        local ns = login(OTHER)
        GreenFangToolkit_Inbox = "x"
        eq(ns.Sync.mentionSite(), true, "GF Sync seen")
        eq(ns.GuildBank.storageText(), ns.GuildBank.STORE_TEXT.sync, "bank: as before")
        ok(has(ns.Events.diagText(), "尚未接 GF Sync"), "events: as before")
        eq(ns.Help.textOf("set_state")[2], "工具箱資料和網站同步得順不順利。", "help: as before")
        -- Not on the sync list: still no upload, no 網站下單.
        eq(ns.Sync.statusText(), ns.Sync.otherGuildNote(), "status: the note alone")
        eq(tipOf(ns, "order_new"), "有人指定我做的委託", "notify: no 網站下單")
        eq(ns.UI.exportJsonName(), "JSON（給程式讀）", "export: not for the website")
        GreenFangToolkit_Inbox = nil
    end)

    test("GF-059-A slash: /綠皮 still registered; the neutral help names /gftk only", function()
        local ns = login(OTHER)
        eq(SLASH_GREENFANGTOOLKIT1, "/gftk", "/gftk")
        eq(SLASH_GREENFANGTOOLKIT2, "/綠皮", "/綠皮 kept for old users")
        eq(ns.Themes.slashHelp(), "/gftk", "neutral help")
        ok(not has(ns.Themes.slashHelp(), "/綠皮"), "no /綠皮 in the neutral help")
        ns = login(SITE)
        eq(ns.Themes.slashHelp(), "/gftk 或 /綠皮", "green help as before")
    end)
end
