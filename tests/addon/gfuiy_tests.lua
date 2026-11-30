-- GF-UI-Y: owner on 0.16.33 (職工名冊, 195 members, 69 online):
-- 「名冊的篩選器有問題 無法正常使用」 — 全部專業 / 全部職業 / 更多篩選: a click
-- does nothing (the list does not open, a box does not tick) and a pick does
-- not change the list. The tests here press the mouse at a point of the
-- screen and let the frame on top take it (strata, level, shown, mouse on,
-- rectangle, hit insets), as the client does; mock.lua keeps the client's
-- layers for it (_lstrata / _llevel: a parent's SetFrameStrata reaches every
-- frame under it). Nothing calls a menu line's OnClick by hand there.
-- Made-up names and GUIDs only; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    ---------------------------------------------------------------------------
    -- A guild of 195, 69 online, most without known professions.
    ---------------------------------------------------------------------------
    local N, ONLINE = 195, 69
    local CLASSES = {
        { "WARRIOR", "戰士" }, { "MAGE", "法師" }, { "PRIEST", "牧師" }, { "ROGUE", "盜賊" },
        { "DRUID", "德魯伊" }, { "HUNTER", "獵人" }, { "WARLOCK", "術士" }, { "PALADIN", "聖騎士" },
        { "SHAMAN", "薩滿" },
    }
    -- What each member is (the oracle the tests count with).
    local function info(i)
        if i == 1 then return { class = "DRUID", online = true, level = 32, skills = { [165] = true, [393] = true, [356] = true, [185] = true } } end
        if i == 2 then return { class = "WARRIOR", online = true, level = 60, skills = { [164] = true, [186] = true } } end
        if i == 3 then return { class = "MAGE", online = false, level = 25, skills = { [197] = true, [333] = true } } end
        if i == 4 then return { class = "HUNTER", online = false, level = 12, skills = {} } end
        local skills = {}
        if i % 5 == 0 then skills[164] = true; skills[186] = true
        elseif i % 7 == 0 then skills[171] = true; skills[182] = true end
        return { class = CLASSES[i % #CLASSES + 1][1], online = (i % 3 == 0) or i == 8 or i == 10 or i == 14,
            level = 10 + i % 51, skills = skills, name = string.format("成員%03d", i) }
    end
    local function roster()
        local list = wow.defaultRoster()
        for i = #list + 1, N do
            local m = info(i)
            local cls
            for _, c in ipairs(CLASSES) do if c[1] == m.class then cls = c end end
            local row = { name = m.name .. "-測試伺服器", rank = "會員", level = m.level,
                class = cls[2], classToken = cls[1], zone = "奧格瑪", online = m.online,
                guid = string.format("Player-0000-%08X", 0x100 + i) }
            if m.skills[164] then row.club = { race = 2, profession1ID = 164, profession2ID = 186 }
            elseif m.skills[171] then row.club = { race = 2, profession1ID = 171, profession2ID = 182 } end
            list[i] = row
        end
        return list
    end
    local function expected(fn)
        local n = 0
        for i = 1, N do if fn(info(i), i) then n = n + 1 end end
        return n
    end

    local function login()
        wow.reset({ roster = roster() })
        local ns = wow.login(ADDON_DIR)
        wow.advance(130)
        ns.Framework.open("roster")
        return ns
    end
    local function shown(ns) return tonumber((ns.UI.countText:GetText():match("^(%d+)/"))) end
    local function total(ns) return tonumber((ns.UI.countText:GetText():match("/(%d+)$"))) end

    ---------------------------------------------------------------------------
    -- The mouse: the frame on top at a point of the screen (y up, 1920 x 1080).
    ---------------------------------------------------------------------------
    local W, H = 1920, 1080
    local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
        FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
    local MOUSE_KINDS = { Button = true, CheckButton = true, EditBox = true, Slider = true }

    local rectOf
    local function anchorXY(rel, relPoint, seen)
        local r = rectOf(rel, seen)
        if not r then return nil end
        relPoint = relPoint or "CENTER"
        local x = relPoint:find("LEFT") and r.l or relPoint:find("RIGHT") and r.r or (r.l + r.r) / 2
        local y = relPoint:find("TOP") and r.t or relPoint:find("BOTTOM") and r.b or (r.t + r.b) / 2
        return x, y
    end
    local function sizeOf(f)
        local w = f._w or f._fixedWidth
        local h = f._h
        if f._kind == "FontString" then
            w = (type(f._fixedWidth) == "number" and f._fixedWidth > 0) and f._fixedWidth or wow.textWidth(f._text, f._font)
            h = h or 16
        end
        return w, h
    end
    rectOf = function(f, seen)
        if f == UIParent then return { l = 0, r = W, b = 0, t = H } end
        if type(f) ~= "table" then return nil end
        seen = seen or {}
        if seen[f] then return nil end
        seen[f] = true
        local all = f._allPoints
        if all then
            local r = rectOf(all == true and f._parent or all, seen)
            seen[f] = nil
            return r
        end
        local pts = {}
        for _, p in ipairs(f._points or {}) do
            local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
            if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
            if type(rel) == "string" then rel = rawget(_G, rel) end
            pts[point] = { rel or f._parent or UIParent, relPoint or point, x or 0, y or 0 }
        end
        local l, r, t, b, cx, cy
        for point, p in pairs(pts) do
            local ax, ay = anchorXY(p[1], p[2], seen)
            if not ax then seen[f] = nil; return nil end
            ax, ay = ax + p[3], ay + p[4]
            if point:find("LEFT") then l = ax elseif point:find("RIGHT") then r = ax else cx = ax end
            if point:find("TOP") then t = ay elseif point:find("BOTTOM") then b = ay else cy = ay end
        end
        seen[f] = nil
        local w, h = sizeOf(f)
        if not (l and r) then
            if not w then return nil end
            if l then r = l + w elseif r then l = r - w elseif cx then l, r = cx - w / 2, cx + w / 2 else return nil end
        end
        if not (t and b) then
            if not h then return nil end
            if t then b = t - h elseif b then t = b + h elseif cy then t, b = cy + h / 2, cy - h / 2 else return nil end
        end
        return { l = l, r = r, t = t, b = b }
    end
    local function visible(f)
        while f and f ~= UIParent do
            if not f._shown then return false end
            f = f._parent
        end
        return true
    end
    local function mouseOn(f)
        if f._mouse ~= nil then return f._mouse end
        return MOUSE_KINDS[f._kind] == true
    end
    local function hitRect(f)
        local r = rectOf(f)
        if not r then return nil end
        local i = f._hitInsets
        if i then r = { l = r.l + i[1], r = r.r - i[2], t = r.t - i[3], b = r.b + i[4] } end
        return r
    end
    -- The frame the client gives a click at (x, y): the highest strata, then
    -- level, then the one made last.
    local function hitAt(x, y)
        local best, bestKey
        for order, f in ipairs(wow.allObjects()) do
            if f._kind ~= "Texture" and f._kind ~= "FontString" and f._kind ~= "Font" and mouseOn(f) and visible(f) then
                local r = hitRect(f)
                if r and x >= r.l and x <= r.r and y >= r.b and y <= r.t then
                    local key = { STRATA[f._lstrata or "MEDIUM"] or 3, f._llevel or 0, order }
                    if not bestKey or key[1] > bestKey[1] or (key[1] == bestKey[1] and (key[2] > bestKey[2]
                        or (key[2] == bestKey[2] and key[3] > bestKey[3]))) then best, bestKey = f, key end
                end
            end
        end
        return best
    end
    local function centre(obj)
        local r = rectOf(obj)
        assert(r, "no rectangle for " .. tostring(obj._kind))
        return (r.l + r.r) / 2, (r.t + r.b) / 2
    end
    local function describe(f)
        if not f then return "nothing" end
        if f._name then return f._name end
        return (f._kind or "?") .. "(" .. tostring(f._lstrata) .. "/" .. tostring(f._llevel) .. ")"
    end
    -- Press the mouse at the middle of obj (a frame, a texture or a text):
    -- whatever is on top there takes the click. Returns the frame that took it.
    local function press(obj)
        local x, y = centre(obj)
        local f = hitAt(x, y)
        if f then wow.click(f) end
        return f
    end
    local function pressAt(x, y)
        local f = hitAt(x, y)
        if f then wow.click(f) end
        return f
    end
    -- The menu line of a value (or of a text: 全選 / 全不選).
    local function line(b, key)
        for _, it in ipairs(b.menu.items) do
            if it:IsShown() and (it.value == key or (it.value == nil and it.label:GetText() == key)) then return it end
        end
    end

    -- Open with the mouse, and check that the button itself took the click.
    local function openByMouse(b, what)
        local f = press(b)
        ok(f == b, what .. ": the button takes the click (took " .. describe(f) .. ")")
        ok(b.menu:IsShown(), what .. ": the list opens")
    end
    local function tickByMouse(b, key, what, viaBox)
        local it = line(b, key)
        ok(it, what .. ": line " .. tostring(key))
        local f = press(viaBox and it.check or it)
        ok(f == it, what .. ": the line takes the click (took " .. describe(f) .. ")")
        ok(b.menu:IsShown(), what .. ": the list stays open")
    end

    local function scenarioByMouse(ns, what)
        local UI = ns.UI
        eq(shown(ns), N, what .. ": everyone at first")
        -- 專業: only 鍛造 (全選 off, then 鍛造 on).
        openByMouse(UI.skillChoice, what .. " 專業")
        tickByMouse(UI.skillChoice, "全選", what .. " 專業 全選 off")
        eq(shown(ns), 0, what .. ": nothing ticked, nobody listed")
        tickByMouse(UI.skillChoice, 164, what .. " 專業 鍛造", true)
        eq(shown(ns), expected(function(m) return m.skills[164] end), what .. ": 鍛造 only")
        eq(UI.skillChoice:GetText(), ns.Data.skillName(nil, 164), what .. ": the button says 鍛造")
        -- A click outside closes it.
        local f = pressAt(5, 5)
        ok(not UI.skillChoice.menu:IsShown(), what .. ": a click outside closes the list (took " .. describe(f) .. ")")
        -- 職業: 戰士 off.
        openByMouse(UI.classChoice, what .. " 職業")
        tickByMouse(UI.classChoice, "WARRIOR", what .. " 職業 戰士")
        eq(shown(ns), expected(function(m) return m.skills[164] and m.class ~= "WARRIOR" end), what .. ": 鍛造, not 戰士")
        pressAt(5, 5)
        -- 更多篩選: 在線, by its box and by its words.
        local mb = UI.moreFilterButton
        f = press(mb)
        ok(f == mb, what .. " 更多篩選: the button takes the click (took " .. describe(f) .. ")")
        ok(UI.moreFilterMenu:IsShown(), what .. " 更多篩選: the list opens")
        f = press(UI.onlineCheck)
        ok(f == UI.onlineCheck, what .. " 在線 box: takes the click (took " .. describe(f) .. ")")
        ok(UI.filters.online, what .. ": 在線 on")
        ok(UI.moreFilterMenu:IsShown(), what .. ": 更多篩選 stays open")
        eq(shown(ns), expected(function(m) return m.skills[164] and m.class ~= "WARRIOR" and m.online end), what .. ": and online")
        f = press(UI.activeCheck.label)
        ok(f == UI.activeCheck, what .. " 接單中 words: the box takes the click (took " .. describe(f) .. ")")
        ok(UI.filters.active, what .. ": 接單中 on by its words")
        f = press(UI.activeCheck.label)
        ok(not UI.filters.active, what .. ": 接單中 off again")
        pressAt(5, 5)
        ok(not UI.moreFilterMenu:IsShown(), what .. ": 更多篩選 closed by a click outside")
        -- 清除 by the mouse.
        f = press(UI.clearButton)
        ok(f == UI.clearButton, what .. " 清除 takes the click (took " .. describe(f) .. ")")
        eq(shown(ns), N, what .. ": 清除 brings everyone back")
    end

    ---------------------------------------------------------------------------

    test("GF-UI-Y 1 filters on 195 members: one, several, 全選, 全不選, all three with 搜尋, 清除", function()
        local ns = login()
        local UI = ns.UI
        eq(total(ns), N, "195 members")
        eq(shown(ns), N, "everyone")
        local sk, cl = UI.skillChoice, UI.classChoice
        wow.click(sk)
        wow.click(line(sk, "全選")) -- everything off
        eq(sk:GetText(), "未選", "button: nothing")
        eq(shown(ns), 0, "全不選: nobody")
        wow.click(line(sk, 164))
        eq(shown(ns), expected(function(m) return m.skills[164] end), "鍛造")
        wow.click(line(sk, 171))
        eq(shown(ns), expected(function(m) return m.skills[164] or m.skills[171] end), "鍛造 or 鍊金")
        eq(sk:GetText(), "2 個專業", "button: two")
        wow.click(line(sk, "全選"))
        eq(shown(ns), N, "全選: everyone, also those without a known profession")
        eq(sk:GetText(), "全部專業", "button: everything")
        wow.click(line(sk, "全不選"))
        eq(shown(ns), 0, "全不選 line: nobody")
        sk.menu:Hide()
        sk.selectAll()
        -- 職業.
        wow.click(cl)
        wow.click(line(cl, "WARRIOR")); wow.click(line(cl, "MAGE"))
        eq(shown(ns), expected(function(m) return m.class ~= "WARRIOR" and m.class ~= "MAGE" end), "not 戰士 / 法師")
        wow.click(line(cl, "全選")); wow.click(line(cl, "全選"))
        wow.click(line(cl, "MAGE"))
        eq(shown(ns), expected(function(m) return m.class == "MAGE" end), "法師 only")
        cl.menu:Hide()
        -- 更多篩選: 在線, 等級.
        UI.onlineCheck:GetScript("OnClick")(UI.onlineCheck)
        eq(shown(ns), expected(function(m) return m.class == "MAGE" and m.online end), "法師 online")
        cl.selectAll()
        eq(shown(ns), ONLINE, "69 online")
        UI.levelBox:SetText("40")
        UI.levelBox:GetScript("OnTextChanged")(UI.levelBox)
        wow.advance(1)
        eq(shown(ns), expected(function(m) return m.online and m.level >= 40 end), "online, 40 and up")
        -- All three and 搜尋.
        sk.setOnly(164)
        cl.selectNone(); cl.toggle("WARRIOR"); cl.toggle("PRIEST")
        UI.searchBox:SetText("成員1")
        UI.searchBox:GetScript("OnTextChanged")(UI.searchBox)
        wow.advance(1)
        local want = expected(function(m, i)
            return m.skills[164] and (m.class == "WARRIOR" or m.class == "PRIEST") and m.online and m.level >= 40
                and m.name ~= nil and m.name:find("成員1", 1, true) ~= nil
        end)
        eq(shown(ns), want, "專業 + 職業 + 在線 + 等級 + 搜尋")
        UI.clearFilters()
        eq(shown(ns), N, "清除: everyone")
        eq(sk:GetText(), "全部專業", "清除: 全部專業")
        eq(cl:GetText(), "全部職業", "清除: 全部職業")
        eq(UI.moreFilterButton:GetText(), "更多篩選", "清除: 更多篩選")
        eq(UI.searchBox:GetText(), "", "清除: no search text")
    end)

    test("GF-UI-Y 2 roster events and shared data while a list is open: it stays open, the picks stay", function()
        local ns = login()
        local UI = ns.UI
        local sk = UI.skillChoice
        openByMouse(sk, "專業")
        tickByMouse(sk, "全選", "全選 off")
        tickByMouse(sk, 164, "鍛造")
        local want = expected(function(m) return m.skills[164] end)
        eq(shown(ns), want, "鍛造")
        for _ = 1, 5 do
            wow.fire("GUILD_ROSTER_UPDATE", false)
            wow.advance(3)
        end
        ok(sk.menu:IsShown(), "still open after five roster updates")
        ok(sk.selected and sk.selected[164] and not sk.selected[186], "the pick is kept")
        eq(shown(ns), want, "the list still filtered")
        -- A new member who does 鍛造 joins: the list follows with the same pick.
        local list = wow.state.roster
        list[#list + 1] = { name = "新人甲-測試伺服器", rank = "新進", level = 20, class = "戰士", classToken = "WARRIOR",
            zone = "奧格瑪", online = true, guid = "Player-0000-0FFFFFFF", club = { race = 2, profession1ID = 164 } }
        wow.fire("GUILD_ROSTER_UPDATE", true)
        wow.advance(130)
        ok(sk.menu:IsShown(), "still open after the roster changed")
        eq(total(ns), N + 1, "196 members")
        eq(shown(ns), want + 1, "the new 鍛造 member is listed")
        -- Shared data comes in (roles of some members).
        local S = ns.Share
        local t = S.serverNow() - 10
        for i, m in ipairs(ns.Roster.current().members) do
            local a = S.authorOf(m.guid)
            if a and i % 4 == 0 and i < 60 then S.offer(a, ns.Profile.GROUP, t, S.hash("t.td"), "t.td", true, a) end
        end
        wow.advance(5)
        ok(sk.menu:IsShown(), "still open after shared data came in")
        ok(sk.selected and sk.selected[164], "the pick is kept")
        tickByMouse(sk, 186, "採礦 too")
        eq(shown(ns), expected(function(m) return m.skills[164] or m.skills[186] end) + 1, "the list follows the next tick")
    end)

    test("GF-UI-Y 3 by the mouse: each list opens and ticks, also after the world map was open", function()
        local ns = login()
        scenarioByMouse(ns, "as opened")
        -- The world map (or a profession window) opens and closes: the toolkit
        -- goes behind it (LOW) and comes back (DIALOG).
        ns.Framework.gameWindowShown("map")
        ns.Framework.gameWindowClosed("map")
        scenarioByMouse(ns, "after the map")
    end)

    test("GF-UI-Y 3a after the map opened and closed once: a 專業 line still takes the click", function()
        local ns = login()
        ns.Framework.gameWindowShown("map")
        ns.Framework.gameWindowClosed("map")
        local sk = ns.UI.skillChoice
        openByMouse(sk, "專業")
        tickByMouse(sk, 164, "鍛造")
        ok(sk.selected and not sk.selected[164], "鍛造 off")
        -- Some ticked: only members with one of the ticked professions (those
        -- with none known have none of them; GF-UI-C, unchanged).
        eq(shown(ns), expected(function(m)
            for id in pairs(m.skills) do if id ~= 164 then return true end end
            return false
        end), "the list follows")
    end)

    test("GF-UI-Y 3b by the mouse while the toolkit is behind a profession window (LOW)", function()
        local ns = login()
        ns.Framework.gameWindowShown("trade")
        scenarioByMouse(ns, "behind")
        ns.Framework.gameWindowClosed("trade")
        scenarioByMouse(ns, "back")
    end)

    test("GF-UI-Y 3c no layer over the lists: help off, nothing between the line and the mouse", function()
        local ns = login()
        local sk = ns.UI.skillChoice
        openByMouse(sk, "專業")
        for _, it in ipairs(sk.menu.items) do
            if it:IsShown() then
                eq(hitAt(centre(it)), it, "line " .. it.label:GetText() .. " on top")
                eq(hitAt(centre(it.label)), it, "words of " .. it.label:GetText() .. " take it to the line")
            end
        end
        local blocker = ns.clickBlocker()
        ok(blocker and blocker:IsShown(), "the click-outside layer is there")
        ok(STRATA[sk.menu._lstrata] > STRATA[blocker._lstrata]
            or (sk.menu._lstrata == blocker._lstrata and sk.menu._llevel > blocker._llevel), "the list is above it")
        local help = _G[ns.Framework.WINDOW_NAME].gfHelpOverlay
        ok(not (help and help:IsShown()), "help is off")
    end)

    test("GF-UI-Y 4 the words and the box of a line do the same; several ticks keep it open; outside closes", function()
        local ns = login()
        local cl = ns.UI.classChoice
        openByMouse(cl, "職業")
        tickByMouse(cl, "MAGE", "法師 by its words")
        local afterWords = ns.UI.countText:GetText()
        tickByMouse(cl, "MAGE", "法師 back")
        tickByMouse(cl, "MAGE", "法師 by its box", true)
        eq(ns.UI.countText:GetText(), afterWords, "box and words: the same result")
        tickByMouse(cl, "PRIEST", "牧師")
        tickByMouse(cl, "ROGUE", "盜賊")
        ok(cl.menu:IsShown(), "three ticks: still open")
        eq(shown(ns), expected(function(m) return m.class ~= "MAGE" and m.class ~= "PRIEST" and m.class ~= "ROGUE" end), "three off")
        -- The button again closes it (the click-outside layer takes that click).
        press(cl)
        ok(not cl.menu:IsShown(), "the button again: closed")
        openByMouse(cl, "職業 again")
        local f = pressAt(1900, 20)
        ok(not cl.menu:IsShown(), "a click far outside closes it (took " .. describe(f) .. ")")
        ok(cl.selected and not cl.selected.MAGE, "closing keeps the picks")
    end)

    test("GF-UI-Y 5 every check-box and choice list sits on the screen, not in its window", function()
        local ns = login()
        local list = { ns.UI.skillChoice, ns.UI.classChoice }
        ns.Framework.open("recipes")
        if ns.Recipes.skillChoice then list[#list + 1] = ns.Recipes.skillChoice end
        if ns.Recipes.whoChoice then list[#list + 1] = ns.Recipes.whoChoice end
        if ns.Recipes.feeChoice then list[#list + 1] = ns.Recipes.feeChoice end
        ok(#list >= 4, "the lists made")
        for _, b in ipairs(list) do
            eq(b.menu._parent, UIParent, "menu on the screen")
            eq(b.menu._lstrata, "TOOLTIP", "menu on top")
        end
        eq(ns.UI.moreFilterMenu._parent, UIParent, "更多篩選 on the screen")
        -- The window going behind and back does not move them.
        ns.Framework.gameWindowShown("map")
        ns.Framework.gameWindowClosed("map")
        for _, b in ipairs(list) do eq(b.menu._lstrata, "TOOLTIP", "still on top") end
        eq(ns.UI.moreFilterMenu._lstrata, "TOOLTIP", "更多篩選 still on top")
    end)

    test("GF-UI-Y 6 1,000 members: one tick is quick; 同步與診斷 says what is picked", function()
        local list = wow.defaultRoster()
        for i = #list + 1, 1000 do
            local m = info(i)
            local row = { name = string.format("成員%04d-測試伺服器", i), rank = "會員", level = m.level,
                class = "戰士", classToken = m.class, zone = "奧格瑪", online = m.online,
                guid = string.format("Player-0000-%08X", 0x100 + i) }
            if m.skills[164] then row.club = { race = 2, profession1ID = 164, profession2ID = 186 } end
            list[i] = row
        end
        wow.reset({ roster = list })
        local ns = wow.login(ADDON_DIR)
        wow.advance(130)
        ns.Framework.open("roster")
        local sk = ns.UI.skillChoice
        wow.click(sk)
        local c0 = os.clock()
        local ticks = 0
        for _ = 1, 5 do
            wow.click(line(sk, 164)); wow.click(line(sk, 164)); ticks = ticks + 2
        end
        local ms = (os.clock() - c0) * 1000 / ticks
        GF_PERF = GF_PERF or {}
        GF_PERF.gfuiyTickMs = ms
        T.realPrint(string.format("     GF-UI-Y: one tick on 1,000 members %.1f ms", ms))
        ok(ms < 60, "one tick under 60 ms: " .. ms)
        wow.click(line(sk, "全選")); wow.click(line(sk, 164))
        local text = ns.UI.filterStatusText()
        ok(text:find("專業：", 1, true) and text:find(ns.Data.skillName(nil, 164), 1, true), "the picked profession: " .. text)
        ok(text:find("職業：全部", 1, true), "職業 all: " .. text)
        ok(text:find(ns.UI.countText:GetText(), 1, true), "the count: " .. text)
        ok(text:find("最近重畫：", 1, true), "the last redraw reason: " .. text)
        ns.Diag.open()
        local found
        for i, h in ipairs(ns.Diag.heads()) do
            if h:GetText() == "職工名冊" then found = ns.Diag.lines()[i]:GetText() end
        end
        ok(found and found:find("名冊篩選：", 1, true), "同步與診斷 職工名冊 has 名冊篩選: " .. tostring(found))
    end)
end
