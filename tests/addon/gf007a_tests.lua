-- GF-007-A 野外營地 (probe only): 同步與診斷 has a 「野外營地（GF-007）」
-- section that reads, when the window opens or 更新 is pressed, what this
-- client gives about a camp: the guides' camp auras, every buff, the camp
-- spells (name, cooldown), vignettes and area POIs of the map, whether the
-- position can be read, rest state. Nothing in combat; no lasting listener.
-- Offline, made-up game answers (the spell IDs are the guides').

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    -- C_Spell and C_Map belong to the mock (wow.reset puts them back).
    local FAKES = { "C_UnitAuras", "C_VignetteInfo", "C_AreaPoiInfo", "IsResting", "GetXPExhaustion",
        "GetRestState", "UnitXPMax", "GetTime", "C_Camping" }
    local function clean()
        for _, k in ipairs(FAKES) do _G[k] = nil end
    end
    local function login(opts)
        clean()
        wow.reset(opts)
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local function campText(ns)
        ns.Diag.open()
        for i, h in ipairs(ns.Diag.heads()) do
            if h:GetText() == "野外營地（GF-007）" then return ns.Diag.lines()[i]:GetText() end
        end
    end
    local function has(text, part, what) ok(text and text:find(part, 1, true), (what or part) .. " | got: " .. tostring(text)) end

    -- A client with every camp function; calls counts every call.
    local calls
    local function install(opts)
        opts = opts or {}
        calls = 0
        local function count(fn) return function(...) calls = calls + 1; return fn(...) end end
        local NOW = 1000
        GetTime = function() return NOW end
        local campAura = { name = "營火在附近", spellId = 1283391, applications = 0, duration = 600,
            expirationTime = NOW + 552, auraInstanceID = 7, sourceUnit = "player", isHelpful = true }
        if opts.secretAura then wow.state.secrets = wow.state.secrets or {}; wow.state.secrets[campAura] = true end
        local buffs = { campAura, { name = "耐力", spellId = 1243, duration = 0, expirationTime = 0 } }
        C_UnitAuras = {
            GetPlayerAuraBySpellID = count(function(id) if id == 1283391 then return campAura end end),
            GetBuffDataByIndex = count(function(unit, i) if unit == "player" then return buffs[i] end end),
        }
        C_Spell = {
            GetSpellName = count(function(id)
                return ({ [1283391] = "營火在附近", [1229737] = "基本營火", [1229432] = "營帳" })[id]
            end),
            GetSpellCooldown = count(function(id)
                if id == 1229432 then return { startTime = NOW - 600, duration = 3600, isEnabled = true, isActive = true } end
                return { startTime = 0, duration = 0, isEnabled = true, isActive = false }
            end),
        }
        local V = { guid = "Vignette-0-1-2-3" }
        C_VignetteInfo = {
            GetVignettes = count(function() return { V.guid } end),
            GetVignetteInfo = count(function(g)
                if g == V.guid then return { name = "營火", vignetteID = 9001, type = 0, atlasName = "campfire",
                    onMinimap = true, onWorldMap = false, vignetteGUID = g } end
            end),
            GetVignettePosition = count(function(g) if g == V.guid then return { x = 0.4123, y = 0.5234 } end end),
        }
        C_AreaPoiInfo = {
            GetAreaPOIForMap = count(function() return { 55 } end),
            GetAreaPOIInfo = count(function(_, id) if id == 55 then return { name = "十字路口", areaPoiID = 55 } end end),
        }
        C_Map = C_Map or {}
        C_Map.GetBestMapForUnit = count(function(unit) if unit == "player" then return 1413 end end)
        C_Map.GetPlayerMapPosition = count(function() return { x = 0.4120, y = 0.5230 } end)
        IsResting = count(function() return true end)
        GetXPExhaustion = count(function() return 1450 end)
        UnitXPMax = count(function() return 29000 end)
        GetRestState = count(function() return 1, "充分休息", 2 end)
        C_Camping = { IsCampNearby = function() return false end }
    end

    -- Every value in a saved table (numbers too), to check no coordinate is kept.
    local function numbers(t, acc, seen)
        acc, seen = acc or {}, seen or {}
        if seen[t] then return acc end
        seen[t] = true
        for _, v in pairs(t) do
            if type(v) == "number" then acc[#acc + 1] = v
            elseif type(v) == "table" then numbers(v, acc, seen) end
        end
        return acc
    end

    test("GF-007-A 1 no camp functions: no error, the section says this client has none", function()
        local ns = login({ noSpellAPI = true })
        local text = campText(ns)
        ok(text and text ~= "讀取失敗", "section built: " .. tostring(text))
        has(text, "這一版只看遊戲給什麼資料，還沒有營地功能")
        has(text, "營地增益：這個用戶端沒有查增益的功能")
        has(text, "身上的增益：這個用戶端沒有逐一讀增益的功能")
        has(text, "營地法術：這個用戶端沒有查法術名稱的功能")
        has(text, "小地圖特殊標記：這個用戶端沒有小地圖特殊標記的功能")
        has(text, "這個用戶端沒有查目前地圖的功能")
        has(text, "缺功能 C_UnitAuras.GetPlayerAuraBySpellID")
        local r = GreenFangToolkitDB.probe.camp
        ok(type(r) == "table", "kept in the probe store")
        eq(r.auras[1].state, "nofn", "aura state")
        eq(r.buffs, "nofn", "buffs")
        eq(r.vignettes, "nil", "vignettes")
        clean()
    end)

    test("GF-007-A 2 functions there: shapes, times left, names, no coordinates kept", function()
        local ns = login()
        install()
        local text = campText(ns)
        has(text, "營火在附近「營火在附近」 #1283391：有，剩 9:12／共 10:00")
        has(text, "歡迎營火 #1289723：沒有")
        has(text, "身上的增益 2 個：營火在附近 #1283391 剩 9:12、耐力 #1243 不到期")
        has(text, "基本營火 #1229737：「基本營火」，沒在冷卻")
        has(text, "營帳 #1229432：「營帳」，冷卻剩 50:00")
        has(text, "熟練營火 #1283400：這個用戶端查不到")
        has(text, "小地圖特殊標記：1 個：營火（#9001，類型 0，小地圖 是，世界地圖 否，有座標）")
        has(text, "區域標記：1 個：十字路口")
        has(text, "位置：地圖 1413，自己的座標讀得到")
        has(text, "在休息區：是｜休息經驗：1450（本級的 5%）｜休息狀態「充分休息」")
        has(text, "名稱像營地的全域：C_Camping=table")
        local r = GreenFangToolkitDB.probe.camp
        eq(r.auras[1].aura.left, 552, "time left")
        has(r.auras[1].fields, "expirationTime", "aura field names kept")
        has(r.buffs.fields, "spellId", "buff field names kept")
        has(r.vignettes.fields, "vignetteID", "vignette field names kept")
        eq(r.restPct, 5, "rest share of the level")
        for _, n in ipairs(numbers(r)) do
            ok(n ~= 0.4123 and n ~= 0.5234 and n ~= 0.412 and n ~= 0.523, "no coordinate kept: " .. n)
        end
        local s = ns.Probe.text()
        has(s, "camp ", "the copy text has the camp lines")
        has(s, "營地增益：", "the copy text has the camp lines")
        clean()
    end)

    test("GF-007-A 3 in combat: nothing is called; out of combat 更新 reads again", function()
        local ns = login()
        install()
        wow.setCombat(true)
        local text = campText(ns)
        has(text, "戰鬥中不探測，脫離戰鬥後按「更新」。")
        eq(calls, 0, "no camp function called in combat")
        eq(ns.Probe.camp(), nil, "Probe.camp refuses in combat")
        wow.setCombat(false)
        ns.Diag.refresh()
        ok(calls > 0, "read after combat")
        text = campText(ns)
        has(text, "營地增益：")
        -- The result of before stays shown in combat, with its time.
        wow.setCombat(true)
        local n = calls
        ns.Diag.refresh()
        text = campText(ns)
        has(text, "戰鬥中不探測")
        has(text, "的結果。")
        has(text, "營火在附近「營火在附近」 #1283391：有")
        eq(calls, n, "still nothing called")
        wow.setCombat(false)
        clean()
    end)

    test("GF-007-A 4 errors and secret values are said plainly", function()
        local ns = login()
        install({ secretAura = true })
        C_VignetteInfo.GetVignettes = function() error("blocked") end
        C_Spell.GetSpellName = function() error("x") end
        local text = campText(ns)
        has(text, "營火在附近 #1283391：有但遊戲不給看")
        has(text, "小地圖特殊標記：讀取出錯")
        has(text, "基本營火 #1229737：讀取出錯")
        ok(not text:find("讀取失敗", 1, true), "the section itself did not fail")
        wow.state.secrets = {}
        clean()
    end)

    test("GF-007-A 5 no lasting event listener, no timer; events only checked", function()
        local ns = login()
        install()
        local timers = #wow.state.timers
        local function listening()
            local n = 0
            for _, f in ipairs(wow.state.frames) do
                for _, e in ipairs(ns.Probe.CAMP_EVENTS) do if f._events and f._events[e] then n = n + 1 end end
            end
            return n
        end
        local frames, before = #wow.state.frames, listening()
        ns.Probe.camp()
        ns.Probe.camp()
        eq(listening(), before, "no frame keeps a camp event after the probe")
        ok(#wow.state.frames <= frames + 1, "at most the one probe frame is made")
        eq(#wow.state.timers, timers, "no timer started")
        -- /gftk probe has the camp APIs in its list and records the camp too.
        local have = {}
        for _, a in ipairs(ns.Probe.APIS) do have[a] = true end
        ok(have["C_UnitAuras.GetPlayerAuraBySpellID"] and have["C_VignetteInfo.GetVignettes"], "probe list")
        GreenFangToolkitDB.probe.camp = nil
        ok(ns.Probe.command(""), "/gftk probe")
        ok(GreenFangToolkitDB.probe.camp, "camp recorded by /gftk probe")
        clean()
    end)
end
