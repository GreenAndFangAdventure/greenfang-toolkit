-- GF-026-A A2 (D-026; plan docs/research/GF-026-A_multi-guild-plan.md §5,
-- owner 2026-12-05): three themes (綠皮, 爐石, 中性 = 爐邊的綠皮箱), chosen
-- by the character's guild or in 事務設定「外觀」 per character; the family
-- name 爐邊的綠皮箱 next to the version for the guild themes; the Alliance
-- left-bar pictures by the character's faction. Offline only; made-up names.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local LEGACY = "綠皮與獠牙冒險事務所"
    local HEARTH = "爐石休閒度假總部"
    local OTHER = "測試用隨便公會"

    local function player(guild, guid)
        local p = wow.defaultPlayer()
        p.guild = guild
        if guid then p.guid = guid end
        return p
    end
    local function login(guild, saved, opts)
        opts = opts or {}
        if guild then wow.reset({ player = player(guild, opts.guid) }) else wow.reset({ inGuild = false }) end
        if opts.faction then wow.state.player.faction = opts.faction end
        if opts.loading then wow.state.guildNameLoading = true end
        local ns = wow.login(ADDON_DIR, saved)
        if not opts.loading then wow.advance(30) end
        return ns
    end
    local function title() return _G.GreenFangToolkit_MainWindow.TitleText:GetText() end
    local function corner(ns)
        local b = ns.Framework.infoButton()
        return b and b.gfText
    end
    local function printed()
        return table.concat(wow.printed(), "\n")
    end

    test("GF-026-A2 toc: Title 爐邊的綠皮箱, Themes.lua after Core and before Theme; the folder and the save name stay", function()
        local fh = assert(io.open(ADDON_DIR .. "/GreenFangToolkit.toc", "rb"))
        local toc = fh:read("*a"); fh:close()
        ok(toc:find("## Title-zhTW: 爐邊的綠皮箱", 1, true), "Title") -- GF-070-A: the Chinese name is Title-zhTW now
        ok(toc:find("## Author: GreenAndFangAdventure", 1, true), "Author: publisher, not the guild")
        ok(not toc:find("## Notes: 綠皮與獠牙", 1, true), "Notes: no guild name")
        ok(toc:find("## X-Website: https://github.com/GreenAndFangAdventure/greenfang-toolkit", 1, true), "Website: project page")
        ok(toc:find("## SavedVariables: GreenFangToolkitDB", 1, true), "save name not changed")
        ok(toc:find("Core.lua\r?\nThemes.lua\r?\nTheme.lua"), "load order")
        eq(wow.TOC_FILES[2], "Core.lua", "mock order 2"); eq(wow.TOC_FILES[3], "Themes.lua", "mock order 3")
    end)

    test("GF-026-A2 the theme table: every name and the neutral theme 爐邊的綠皮箱", function()
        local ns = login(LEGACY)
        local Th = ns.Themes
        eq(Th.FAMILY, "爐邊的綠皮箱", "family name")
        eq(Th.list.neutral.name, "爐邊的綠皮箱", "neutral name")
        eq(Th.list.greenfang.name, "綠皮冒險工具箱", "綠皮 name unchanged")
        eq(Th.list.hearth.name, "爐石度假服務台", "爐石 name unchanged")
        eq(Th.list.greenfang.report, ns.Config.report, "綠皮 keeps the Config link")
        eq(Th.list.hearth.report, nil, "爐石 no link yet"); eq(Th.list.neutral.report, nil, "neutral no link")
        for _, id in ipairs(Th.ORDER) do
            local t = Th.list[id]
            ok(type(t.name) == "string" and t.name ~= "", id .. " name")
            ok(type(t.supplyName) == "string" and t.supplyName ~= "", id .. " supply name")
            ok(t.prefixColor:match("^%x%x%x%x%x%x$"), id .. " prefix colour")
        end
    end)

    test("GF-026-A2 綠皮 guild: everything as before, 「爐邊的綠皮箱 v…」 in the corner", function()
        local ns = login(LEGACY)
        eq(ns.Themes.currentId(), "greenfang", "auto by guild")
        ns.Framework.open("roster")
        ok(title():find("^綠皮冒險工具箱｜職工名冊"), title())
        eq(corner(ns), "爐邊的綠皮箱 " .. ns.Framework.versionText(), "corner")
        eq(ns.Framework.pageTitle(ns.Framework.get("supply")), "綠皮調貨所", "supply tab")
        ns.say("測試")
        ok(printed():find("[綠皮冒險工具箱]", 1, true), "prefix")
        eq(ns.Sync.notice(), "綠皮冒險工具箱會分享你的等級、職業、專業、配方和所在地給公會內有裝工具箱的人，並可能由他們上傳到公會網站。", "the notice as before (website clause kept)")
        local w = ns.Diag.open()
        ok(ns.Diag.reportButton and ns.Diag.reportButton:IsShown(), "問題回報 shown")
        eq(w.TitleText:GetText(), "綠皮冒險工具箱｜同步與診斷", "diag title")
        eq(ns.Theme.C.text[1], tonumber("E8", 16) / 255, "base colours")
    end)

    test("GF-026-A2 爐石 guild: its name, 旅店交換櫃台, its colours before the window is built, no report button", function()
        local ns = login(HEARTH)
        local Th, C = ns.Themes, ns.Theme.C
        eq(Th.currentId(), "hearth", "auto by guild")
        eq(ns.Theme.built, false, "nothing themed built at login")
        ns.Framework.open("roster")
        eq(Th.colorsApplied, "hearth", "colours applied")
        eq(Th.reloadNeeded, false, "no reload needed")
        ok(title():find("^爐石度假服務台｜旅團名冊"), title()) -- GF-026-A3: 爐石 calls it 旅團名冊
        eq(corner(ns), "爐邊的綠皮箱 " .. ns.Framework.versionText(), "corner")
        eq(ns.Framework.pageTitle(ns.Framework.get("supply")), "旅店交換櫃台", "supply tab")
        eq(ns.RecipeLink.TEXT.tip, "到旅店交換櫃台徵求這張圖紙（不會自動送出）", "recipe link tip")
        local near = function(a, b) return math.abs(a - b) < 1e-6 end
        ok(near(C.text[1], 0xf2 / 255) and near(C.text[2], 0xe4 / 255) and near(C.text[3], 0xc8 / 255), "text #f2e4c8")
        ok(near(C.head[3], 0x76 / 255), "head #365B76")
        ok(near(C.panel[4], 0.55), "panel keeps its alpha")
        ok(near(C.goldLine[4], 0.85), "goldLine keeps its alpha")
        ok(near(C.disabled[4], 0.45), "disabled keeps its alpha")
        ns.say("測試")
        ok(printed():find("|cffe2b85a[爐石度假服務台]|r", 1, true), "prefix")
        ok(not ns.Sync.notice():find("網站", 1, true), "no website in the notice")
        ok(ns.Sync.notice():find("^爐石度假服務台會分享"), ns.Sync.notice())
        ns.Diag.open()
        eq(ns.Diag.reportButton, nil, "no 問題回報 button")
        for _, t in ipairs(wow.allTexts()) do ok(not t:find("綠皮冒險工具箱", 1, true), "no 綠皮 name: " .. t) end
    end)

    for _, guild in ipairs({ OTHER, false }) do
        test("GF-026-A2 " .. (guild or "no guild") .. ": the neutral theme 爐邊的綠皮箱, the version alone in the corner", function()
            local ns = login(guild or nil)
            eq(ns.Themes.currentId(), "neutral", "neutral")
            ns.Framework.open("sleepingbag")
            ok(title():find("^爐邊的綠皮箱｜"), title())
            eq(corner(ns), ns.Framework.versionText(), "version only (the title has the name)")
            eq(ns.Framework.pageTitle(ns.Framework.get("supply")), "調貨所", "supply tab")
            ns.say("測試")
            ok(printed():find("[爐邊的綠皮箱]", 1, true), "prefix")
            ok(not ns.Sync.notice():find("網站", 1, true), "no website in the notice")
            ns.handleSlash("help")
            ok(printed():find("/gftk：開啟工具箱", 1, true), "help names /gftk only")
            eq(ns.Themes.colorsApplied, "neutral", "neutral colours")
            eq(ns.Theme.C.text[1], tonumber("E8", 16) / 255, "the base colours")
        end)
    end

    test("GF-026-A2 every alias is registered; the help names the current theme's", function()
        local ns = login(HEARTH)
        eq(SLASH_GREENFANGTOOLKIT1, "/gftk", "/gftk"); eq(SLASH_GREENFANGTOOLKIT2, "/綠皮", "/綠皮"); eq(SLASH_GREENFANGTOOLKIT3, "/爐石", "/爐石")
        ns.handleSlash("help")
        ok(printed():find("/gftk 或 /爐石：開啟工具箱", 1, true), "help")
    end)

    test("GF-026-A2 外觀 (個人設定) is kept per character: another character on the account still goes by its guild; 自動 undoes it", function()
        local ns = login(LEGACY)
        ns.SettingsUI.open("theme") -- GF-064-A: 外觀 moved to 個人設定
        eq(#ns.SettingsUI.controls.themeButtons, 4, "自動 綠皮 爐石 中性")
        local labels = {}
        for _, b in ipairs(ns.SettingsUI.controls.themeButtons) do labels[#labels + 1] = b:GetText() end
        eq(table.concat(labels, ","), "自動,綠皮,爐石,中性", "labels")
        eq(ns.SettingsUI.controls.themeButtons[1].gfSelected, true, "自動 chosen")
        wow.click(ns.SettingsUI.controls.themeButtons[3])
        eq(ns.Themes.currentId(), "hearth", "chosen 爐石")
        eq(ns.SettingsUI.controls.themeButtons[3].gfSelected, true, "爐石 gold"); eq(ns.SettingsUI.controls.themeButtons[1].gfSelected, false, "自動 not")
        local guid = wow.state.player.guid
        local saved = wow.logout()
        eq(saved.GreenFangToolkitDB.settings.modules.theme.characters[guid].choice, "hearth", "kept under this GUID")
        -- Another 綠皮 character on the same account: automatic, 綠皮.
        ns = login(LEGACY, saved, { guid = "Player-0000-0000000B" })
        eq(ns.Themes.currentId(), "greenfang", "the other character goes by its guild")
        saved = wow.logout()
        -- Back on the first: still 爐石; 自動 takes it back to 綠皮.
        ns = login(LEGACY, saved)
        eq(ns.Themes.currentId(), "hearth", "the choice stays")
        ns.SettingsUI.open("theme") -- GF-064-A: 外觀 moved to 個人設定
        wow.click(ns.SettingsUI.controls.themeButtons[1])
        eq(ns.Themes.currentId(), "greenfang", "自動 again")
        eq(ns.Themes.state().choice, nil, "nothing kept for 自動")
    end)

    test("GF-026-A2 a change after the window is built: text at once, colours wait, a 重新載入介面 button (no command)", function()
        local ns = login(LEGACY)
        ns.Framework.open("roster")
        local text1 = ns.Theme.C.text[1]
        ns.SettingsUI.open("theme") -- GF-064-A: 外觀 moved to 個人設定
        ok(not ns.SettingsUI.controls.reload:IsShown(), "no reload button")
        wow.click(ns.SettingsUI.controls.themeButtons[3]) -- 爐石
        ok(title():find("^爐石度假服務台｜"), "title at once: " .. title())
        eq(ns.Theme.C.text[1], text1, "colours not changed under a built window")
        eq(ns.Themes.reloadNeeded, true, "reload needed")
        ok(ns.SettingsUI.controls.reload:IsShown(), "reload button shown")
        ok(ns.Themes.diagText():find(ns.Themes.RELOAD_NOTE, 1, true), "the line says so")
        local reloaded = 0
        local old = rawget(_G, "ReloadUI")
        ReloadUI = function() reloaded = reloaded + 1 end
        wow.click(ns.SettingsUI.controls.reload)
        ReloadUI = old
        eq(reloaded, 1, "the button reloads")
        -- 中性 has the same colours as 綠皮: no reload asked.
        wow.click(ns.SettingsUI.controls.themeButtons[4])
        eq(ns.Themes.reloadNeeded, false, "neutral = the built colours")
        ok(not ns.SettingsUI.controls.reload:IsShown(), "button hidden again")
        -- The reload: the 爐石 colours from the start.
        wow.click(ns.SettingsUI.controls.themeButtons[3])
        local saved = wow.logout()
        ns = login(LEGACY, saved)
        ns.Framework.open("roster")
        eq(ns.Themes.colorsApplied, "hearth", "applied after the reload")
        eq(ns.Themes.reloadNeeded, false, "nothing waits")
    end)

    test("GF-026-A2 a login still loading the guild: the last guild's theme, no neutral flash; a new character starts neutral", function()
        local ns = login(HEARTH)
        local saved = wow.logout()
        ns = login(HEARTH, saved, { loading = true })
        eq(ns.guildState(), "loading", "loading")
        eq(ns.Themes.currentId(), "hearth", "the last guild's theme")
        -- A character never seen: neutral while loading, 爐石 once the name is there.
        ns = login(HEARTH, nil, { loading = true })
        eq(ns.Themes.currentId(), "neutral", "nothing remembered yet")
        wow.state.guildNameLoading = false
        wow.advance(30)
        ns.Framework.open("roster")
        eq(ns.Themes.currentId(), "hearth", "the guild arrived")
        eq(ns.Themes.colorsApplied, "hearth", "before the window was built")
        -- Leaving the guild: neutral, and nothing remembered.
        wow.state.inGuild = false
        ns.Themes.refresh()
        eq(ns.Themes.currentId(), "neutral", "no guild")
        eq(ns.Themes.state().lastGuild, nil, "forgotten")
    end)

    test("GF-026-A2 the corner fits next to 流程 (製作委託): the family name stays, 流程 moves left", function()
        local ns = login(LEGACY)
        local F = ns.Framework
        F.open("orders")
        local flow = F.flowButton()
        ok(flow, "流程 shown")
        local cv = "爐邊的綠皮箱 " .. F.versionText()
        eq(corner(ns), cv, "the whole corner text")
        ok(F.flowInfoW() >= ns.labelWidth(cv), "room for it")
        local p = flow._points[1]
        eq(p[4], -(F.INFO_RIGHT + F.flowInfoW() + F.FLOW_GAP), "流程 left of it")
        -- A page without 流程, then back: the same place.
        F.open("roster")
        F.open("orders")
        eq(F.flowButton()._points[1][4], -(F.INFO_RIGHT + F.flowInfoW() + F.FLOW_GAP), "anchored once")
        eq(#F.flowButton()._points, 1, "one anchor")
    end)

    ---------------------------------------------------------------------------
    -- Alliance pictures (owner 2026-12-05, LOG #711): by faction, not theme
    ---------------------------------------------------------------------------

    local function navIcon(ns, key)
        local F = ns.Framework
        ns.Icons.resetNavPortrait()
        F.select("character")
        for _, x in ipairs(F.navButtons()) do if x:IsShown() and x.entryKey == key then return x end end
    end

    test("GF-026-A2 Alliance, any theme: the human head and the Alliance banner on the left; the Horde as before", function()
        for _, case in ipairs({ { LEGACY, "greenfang" }, { OTHER, "neutral" }, { HEARTH, "hearth" } }) do
            local ns = login(case[1], nil, { faction = "Alliance" })
            eq(ns.Themes.currentId(), case[2], "theme")
            eq(ns.Icons.faction(), "Alliance", "faction")
            local b = navIcon(ns, "profile")
            eq(b.iconPath, "Interface\\Icons\\INV_Misc_Head_Human_01", case[2] .. ": human head (no atlas here)")
            eq(navIcon(ns, "directory").iconPath, "Interface\\Icons\\INV_BannerPVP_02", case[2] .. ": Alliance banner")
            eq(ns.Framework.navShown.directory, "Interface\\Icons\\INV_BannerPVP_02", "recorded for the probe")
        end
        local ns = login(LEGACY)
        eq(ns.Icons.faction(), "Horde", "Horde")
        eq(navIcon(ns, "profile").iconPath, "Interface\\Icons\\INV_Misc_Head_Orc_01", "orc head as before")
        eq(navIcon(ns, "directory").iconPath, "Interface\\Icons\\INV_BannerPVP_01", "Horde banner as before")
        -- The Alliance banner missing in the client: the same fallbacks as before.
        wow.reset({ player = player(LEGACY), missingFiles = { ["Interface\\Icons\\INV_BannerPVP_02"] = true } })
        wow.state.player.faction = "Alliance"
        ns = wow.login(ADDON_DIR)
        eq(navIcon(ns, "directory").iconPath, "Interface\\Icons\\INV_Misc_GroupLooking", "fallback")
    end)

    test("GF-026-A2 Alliance race heads: human man; 高天盟 (95) woman, else the human woman; the client's faction wins", function()
        local ns = login(LEGACY, nil, { faction = "Alliance" })
        local I = ns.Icons
        local have = {}
        local oldCT, oldSex, oldCI = rawget(_G, "C_Texture"), rawget(_G, "UnitSex"), rawget(_G, "C_CreatureInfo")
        local sex, factionInfo = 2, nil
        local okRun, err = pcall(function()
            C_Texture = { GetAtlasInfo = function(n) return have[n] and { width = 128 } or nil end }
            UnitSex = function(unit) if unit == "player" then return sex end end
            C_CreatureInfo = {
                GetRaceInfo = function(id)
                    if id == 96 then return { clientFileString = "WindElf" } end
                    if id == 95 then return { clientFileString = "SkyElf" } end
                end,
                GetFactionInfo = function(id) return factionInfo and factionInfo[id] or nil end,
            }
            have["raceicon128-orc-male"], have["raceicon128-human-male"] = true, true
            eq(navIcon(ns, "profile").iconAtlas, "raceicon128-human-male", "a man: human")
            sex = 3
            have["raceicon128-windelf-female"] = true
            have["raceicon128-human-female"] = true
            eq(navIcon(ns, "profile").iconAtlas, "raceicon128-human-female", "95 missing: the human woman, never the Horde 96")
            have["raceicon128-skyelf-female"] = true
            eq(navIcon(ns, "profile").iconAtlas, "raceicon128-skyelf-female", "a woman: 高天盟 (95)")
            -- The client says otherwise: it wins.
            factionInfo = { [96] = { groupTag = "Alliance" }, [95] = { groupTag = "Horde" } }
            eq(navIcon(ns, "profile").iconAtlas, "raceicon128-windelf-female", "GetFactionInfo wins")
            factionInfo = nil
            navIcon(ns, "profile") -- back to 95 (the probe reads what is shown)
            eq(I.portraitAtlases(3, "Horde")[1], "raceicon128-windelf-female", "the Horde: 96 first, as before")
            eq(I.portraitAtlases(2, "Horde"), I.PORTRAIT_MALE, "the Horde man: orc, as before")
            -- The probe page line and the copy text.
            local line = ns.Probe.iconLine()
            ok(line:find("陣營：聯盟（Alliance）", 1, true), line)
            ok(line:find("職工檔案圖：raceicon128-skyelf-female", 1, true), line)
            ok(line:find("職工名冊圖：INV_BannerPVP_02", 1, true), line)
            local pr = ns.Probe.portraits()
            eq(pr.faction, "Alliance", "probe faction"); eq(pr.navDirectory, "Interface\\Icons\\INV_BannerPVP_02", "probe banner")
            ok(ns.Probe.Live.text():find("陣營：聯盟", 1, true), "in the copy text")
            ns.Probe.Live.ui.open()
            ok(_G[ns.Probe.Live.ui.WINDOW_NAME].note:GetText():find("職工名冊圖：INV_BannerPVP_02", 1, true), "on the probe page")
        end)
        C_Texture, UnitSex, C_CreatureInfo = oldCT, oldSex, oldCI
        if not okRun then error(err, 0) end
    end)

    test("GF-026-A2 old save and going back: nothing moved, the choice only under settings.modules.theme", function()
        local ns = login(HEARTH)
        ns.Themes.choose("neutral")
        local saved = wow.logout()
        local db = saved.GreenFangToolkitDB
        local st = db.settings.modules.theme.characters[wow.state.player.guid]
        eq(st.choice, "neutral", "choice"); eq(st.lastGuild, HEARTH, "last guild")
        eq(db.schemaVersion, 2, "schemaVersion unchanged")
        -- A save without any theme setting (0.16.46): automatic.
        db.settings.modules.theme = nil
        ns = login(HEARTH, saved)
        eq(ns.Themes.choice(), "auto", "automatic")
        eq(ns.Themes.currentId(), "hearth", "by guild")
    end)
end
