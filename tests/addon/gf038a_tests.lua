-- GF-038-A: 位面顯示 (D-032 points 16, 17, 20, 21; Layer.lua). Offline only:
-- the units, nameplates, phase reasons and the map are mocked here (made-up
-- names and GUIDs); nothing was checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local shareFrom, PEER, A_PEER, A_THIRD = T.shareFrom, T.PEER, T.A_PEER, T.A_THIRD
    local A_SELF = "0000-0000000A"
    local G_PEER, G_THIRD = "Player-" .. A_PEER, "Player-" .. A_THIRD
    local MAP, MAP2 = 1413, 1411

    local game
    local function installGame()
        game = { map = MAP, units = {}, names = {}, visible = {}, phase = {}, group = 0 }
        wow.state.units = game.units
        _G.C_Map = {
            GetMapInfo = function(id) if id == MAP then return { mapID = id, name = "貧瘠之地" } end end,
            GetBestMapForUnit = function(unit) if unit == "player" then return game.map end end,
            GetPlayerMapPosition = function() return { x = 0.4, y = 0.5 } end,
            GetMapWorldSize = function(id) if id == MAP then return 4000, 2700 end end,
        }
        local oldName = UnitName
        _G.UnitName = function(unit)
            if game.names[unit] then return game.names[unit], nil end
            return oldName(unit)
        end
        _G.UnitIsVisible = function(unit) return game.visible[unit] == true end
        _G.UnitPhaseReason = function(unit) return game.phase[unit] end
        _G.GetNumGroupMembers = function() return game.group end
        _G.IsInRaid = function() return false end
    end
    local function clearAPI()
        _G.UnitIsVisible, _G.UnitPhaseReason, _G.GetNumGroupMembers, _G.IsInRaid = nil, nil, nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); clearAPI(); if not okRun then error(err, 0) end end end

    local function login(saved)
        wow.reset()
        local ns = wow.login(ADDON_DIR, saved)
        installGame()
        ns.Share.rand = function(a) return a end
        wow.advance(25)
        return ns
    end
    -- A unit the game shows (a nameplate, a party member in sight).
    local function see(unit, guid, name)
        game.units[unit] = guid
        game.names[unit] = name
        game.visible[unit] = true
    end
    -- 乙's campfire in my store (as GF-007-B's tests put one there).
    local function peerFire(ns, a)
        a = a or A_PEER
        local s = ns.Share.store()
        local now = ns.Camp.now()
        local v = ns.Camp.encode({ mapID = MAP, x = 500, y = 500, placedAt = now - 60, seenAt = now - 60, endAt = now + 600, tier = 1, how = "c" })
        s.rec[a] = s.rec[a] or {}
        s.rec[a].CF = { t = now, h = ns.Share.hash(v), v = v, heardAt = now }
        ns.Share.recount()
        return v
    end
    local function rowTime(ns)
        ns.Framework.open("camp")
        ns.CampUI.refresh()
        local r = ns.CampUI.widgets.rows[1]
        return r:IsShown() and r.time:GetText() or nil, r
    end
    local function tipOf(frame)
        frame._scripts.OnEnter(frame)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = l.text end
        return table.concat(lines, "\n")
    end
    local function lySent()
        local out = {}
        for _, m in ipairs(wow.state.sent) do
            if m.prefix == "GFTKS" and tostring(m.msg):find("~" .. A_SELF .. "~LY~", 1, true) then out[#out + 1] = m end
        end
        return out
    end
    -- 乙's probe record, as it comes over GFTKS.
    local verT = 0
    local function peerProbe(ns, o)
        o = o or {}
        local L = ns.Layer
        local t = o.at or ns.Share.serverNow()
        local v = L.encode({ at = t, mapID = o.map or MAP, seen = o.seen or {}, npcs = o.npcs or {} })
        verT = verT + 1
        local rt = ns.Share.serverNow() + verT
        return shareFrom(ns, PEER, "S1~V~" .. (o.a or A_PEER) .. "~LY~" .. ns.Share.b36(rt) .. "~" .. ns.Share.hash(v) .. "~" .. v)
    end

    ---------------------------------------------------------------------------
    -- Off: as in 0.16.55 (only the switch itself shows)
    ---------------------------------------------------------------------------

    test("GF-038-A off: no tag, no button, no probe, nothing read, diag as before", done(function()
        local ns = login({ GreenFangToolkitDB = { settings = { modules = { camp = { layer = false } } } } })
        local L = ns.Layer
        eq(L.on(), false, "off")
        peerFire(ns)
        see("nameplate1", G_PEER, "測試乙")
        eq(L.noteUnit("nameplate1"), false, "nothing read")
        local time = rowTime(ns)
        ok(time and not time:find("同位面", 1, true), "row time untouched: " .. tostring(time))
        eq(time, "約剩 10 分", "as in 0.16.55")
        eq(L.widgets.button:IsShown(), false, "no 位面探測 button")
        eq(L.widgets.status:IsShown(), false, "no line")
        eq(L.widgets.switch.checked, false, "switch shows off")
        local _, row = rowTime(ns)
        ok(not tipOf(row):find("位面", 1, true), "tooltip untouched")
        local okP, why = L.press()
        eq(okP, false, "press does nothing"); eq(why, "off", "because off")
        eq(#lySent(), 0, "no LY")
        ok(not ns.Camp.diagText():find("位面", 1, true), "diag as before")
        eq(L.fireCell(ns.Camp.fires()[1], "7 分"), "7 分", "pin words untouched")
    end))

    test("GF-038-A switch: on by default; off forgets what was seen; on again", done(function()
        local ns = login()
        local L = ns.Layer
        eq(L.on(), true, "on by default")
        peerFire(ns)
        see("nameplate1", G_PEER, "測試乙")
        ok(L.noteUnit("nameplate1"), "seen")
        ok((rowTime(ns)):find("｜同位面", 1, true), "tagged")
        L.widgets.switch._scripts.OnClick(L.widgets.switch)
        eq(L.on(), false, "turned off")
        eq(ns.db.settings.modules.camp.layer, false, "saved")
        eq(rowTime(ns), "約剩 10 分", "tag gone")
        L.widgets.switch._scripts.OnClick(L.widgets.switch)
        eq(L.on(), true, "on again")
        eq(ns.db.settings.modules.camp.layer, nil, "default again")
        eq(L.seenRecently(G_PEER), false, "what was seen was forgotten")
    end))

    ---------------------------------------------------------------------------
    -- Campfires (point 16): only 同位面
    ---------------------------------------------------------------------------

    test("GF-038-A fires: the placer seen → 「N 分｜同位面」 on the row and pin, a tooltip line; nothing otherwise", done(function()
        local ns = login()
        local L = ns.Layer
        peerFire(ns)
        eq(rowTime(ns), "約剩 10 分", "not seen: no tag (not 位面不明 either)")
        local _, row = rowTime(ns)
        ok(not tipOf(row):find("位面", 1, true), "no layer line in the tooltip")
        -- Seen on a nameplate.
        see("nameplate3", G_PEER, "測試乙")
        wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
        eq(rowTime(ns), "10 分｜同位面", "tagged")
        ok(ns.labelWidth("14 分｜同位面") <= ns.CampUI.FCOL.time.w, "fits the time column")
        ok(tipOf(row):find("同位面（你看得到他：測試乙）", 1, true), tipOf(row))
        eq(L.fireCell(ns.Camp.fires()[1], "10 分"), "10 分｜同位面", "pin words")
        -- A player the game does not show (a party frame hovered far away) does not count.
        game.units.nameplate3 = nil
        L.forget()
        see("mouseover", G_PEER, "測試乙")
        game.visible.mouseover = false
        wow.fire("UPDATE_MOUSEOVER_UNIT")
        eq(rowTime(ns), "約剩 10 分", "not visible: not counted")
        -- Seen, then 5 minutes pass out of sight.
        game.visible.mouseover = true
        wow.fire("UPDATE_MOUSEOVER_UNIT")
        game.units.mouseover = nil
        eq(rowTime(ns), "10 分｜同位面", "seen")
        wow.advance(L.SEEN_FOR + 5)
        ok(not (rowTime(ns) or ""):find("同位面", 1, true), "5 minutes later: no tag")
    end))

    test("GF-038-A fires: joining or leaving a group and loading screens forget what was seen", done(function()
        local ns = login()
        peerFire(ns)
        for _, e in ipairs({ "GROUP_JOINED", "GROUP_LEFT", "PLAYER_ENTERING_WORLD" }) do
            see("target", G_PEER, "測試乙")
            wow.fire("PLAYER_TARGET_CHANGED")
            game.units.target = nil
            ok((rowTime(ns)):find("同位面", 1, true), e .. ": seen first")
            wow.fire(e)
            eq(rowTime(ns), "約剩 10 分", e .. ": forgotten")
        end
    end))

    test("GF-038-A fires: placer in my party — visible → 同位面; the game says another layer → no tag (point 16), 不同位面 for the party (point 20)", done(function()
        local ns = login()
        local L = ns.Layer
        peerFire(ns)
        game.group = 2
        game.units.party1, game.names.party1 = G_PEER, "測試乙"
        game.visible.party1 = true
        eq(rowTime(ns), "10 分｜同位面", "visible, no phase reason")
        eq(L.groupLines()[1], "測試乙 同位面", "party line")
        game.phase.party1 = L.SHARDING
        game.visible.party1 = false
        eq(rowTime(ns), "約剩 10 分", "another layer: the fire gets no tag")
        eq(L.groupLines()[1], "測試乙 不同位面", "party: 不同位面 (the game says)")
        eq(L.statusText(), "隊友：測試乙 不同位面", "the line on the page")
        -- Far away (and not seen in the last 5 minutes), the game says nothing.
        L.forget()
        game.phase.party1 = nil
        eq(L.groupLines()[1], "測試乙 位面不明", "otherwise 位面不明")
        -- Another phase reason (war mode, …) is not 不同位面.
        game.phase.party1 = 2
        eq(L.groupLines()[1], "測試乙 位面不明", "not sharding: 位面不明")
        -- Seen earlier, then the game says sharding: the game wins.
        game.phase.party1 = nil; game.visible.party1 = true
        L.scan(true)
        game.phase.party1 = L.SHARDING; game.visible.party1 = false
        eq(L.groupLines()[1], "測試乙 不同位面", "the game's word wins over seen")
        eq(rowTime(ns), "約剩 10 分", "no tag")
    end))

    test("GF-038-A fires: someone outside the guild seen → 同位面 (cross-guild key)", done(function()
        local ns = login()
        local L = ns.Layer
        local key = ns.CrossGuild.keyOf("外人-別的伺服器")
        local f = { authors = { [ns.Camp.XG_ID .. key] = true } }
        eq(L.fireSame(f), nil, "not seen")
        game.units.nameplate1, game.visible.nameplate1 = "Player-1111-00000001", true
        local oldName = UnitName
        _G.UnitName = function(u) if u == "nameplate1" then return "外人", "別的伺服器" end return oldName(u) end
        ok(L.noteUnit("nameplate1"), "seen")
        local name, why = L.fireSame(f)
        eq(name, nil, "no name for outside"); eq(why, L.WHY.iSee, "why")
        eq(L.fireCell(f, "3 分"), "3 分｜同位面", "tag")
    end))

    test("GF-038-A secret identity and combat: nothing read", done(function()
        local ns = login()
        local L = ns.Layer
        see("nameplate1", G_PEER, "測試乙")
        _G.C_Secrets = { ShouldUnitIdentityBeSecret = function() return true end }
        eq(L.noteUnit("nameplate1"), false, "secret: not read")
        _G.C_Secrets = nil
        wow.enterCombat()
        wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        eq(L.seenRecently(G_PEER), false, "combat: not read")
        eq(L.scan(true), false, "no scan in combat")
        wow.leaveCombat()
    end))

    ---------------------------------------------------------------------------
    -- The probe (point 17)
    ---------------------------------------------------------------------------

    test("GF-038-A probe: press sends LY (local, never uploaded); 乙 presses within 2 minutes and sees me → 同位面", done(function()
        local ns = login()
        local L = ns.Layer
        ns.Framework.open("camp")
        eq(L.widgets.button:IsShown(), true, "button shown")
        eq(L.widgets.button:GetText(), L.PROBE_LABEL, "named 位面探測")
        eq(#L.PROBE_LABEL, 12, "four characters"); eq(#L.SWITCH_LABEL, 12, "four characters")
        eq(L.widgets.button.gfHeight, 30, "30 px high")
        ok(ns.Share.isLocalGroup("LY"), "LY is local (never to GF Sync)")
        L.widgets.button._scripts.OnClick(L.widgets.button)
        wow.advance(2)
        eq(#lySent(), 1, "one LY went out")
        eq(lySent()[1].chatType, "GUILD", "to the guild only")
        eq(L.statusText(), L.WAITING, "waiting for a member")
        eq(L.widgets.status:GetText(), L.WAITING, "on the page")
        wow.advance(30)
        peerProbe(ns, { seen = { A_SELF } })
        eq(L.probe.results[A_PEER].status, "same", "same")
        eq(L.probe.results[A_PEER].why, L.WHY.heSees, "he sees me")
        eq(L.statusText(), "測試乙 同位面", "the line")
        local tip = tipOf(L.widgets.button)
        ok(tip:find("測試乙：同位面（他看得到你）", 1, true), tip)
        ok(tip:find(L.PROBE_TIP[1], 1, true), "how to use")
        ok(ns.Camp.diagText():find("位面：探測送出 1 次、收到 1 筆", 1, true), ns.Camp.diagText())
    end))

    test("GF-038-A probe: he pressed first, I press later (within 2 minutes) → compared at once; the same NPC GUID → 同位面", done(function()
        local ns = login()
        local L = ns.Layer
        game.units.target = "Creature-0-6871-0-111-3100-00004A1B2C"
        L.noteUnit("target")
        peerProbe(ns, { npcs = { { npc = "3100", spawn = "00004A1B2C", zone = "111" } } })
        wow.advance(60)
        ok(L.press(), "pressed")
        eq(L.probe.results[A_PEER].status, "same", "same")
        eq(L.probe.results[A_PEER].why, L.WHY.npc, "the NPC")
    end))

    test("GF-038-A probe: different NPC codes, another map, nothing to compare → 位面不明 (never 不同位面)", done(function()
        local ns = login()
        local L = ns.Layer
        game.units.target = "Creature-0-6871-0-111-3100-00004A1B2C"
        L.noteUnit("target")
        L.press()
        peerProbe(ns, { npcs = { { npc = "3100", spawn = "00004A1B2C", zone = "987" } } })
        eq(L.probe.results[A_PEER].status, "unknown", "codes differ: unknown")
        eq(L.probe.results[A_PEER].why, L.WHY.npcDiffer, "why")
        eq(L.statusText(), "測試乙 位面不明", "the line")
        peerProbe(ns, { map = MAP2 })
        eq(L.probe.results[A_PEER].why, L.WHY.otherMap, "another map")
        peerProbe(ns, {})
        eq(L.probe.results[A_PEER].why, L.WHY.nothing, "nothing to compare")
        eq(L.probe.results[A_PEER].status, "unknown", "unknown")
    end))

    test("GF-038-A probe: grouped and the game says another layer → 不同位面; I see him → 同位面", done(function()
        local ns = login()
        local L = ns.Layer
        game.group = 2
        game.units.party1, game.names.party1 = G_PEER, "測試乙"
        game.phase.party1 = L.SHARDING
        L.press()
        peerProbe(ns, { seen = { A_SELF } })
        eq(L.probe.results[A_PEER].status, "diff", "the game's word")
        eq(L.probe.results[A_PEER].why, L.WHY.groupDiff, "why")
        game.group = 0
        see("nameplate2", G_PEER, "測試乙")
        wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
        wow.advance(5)
        L.press()
        peerProbe(ns, {})
        eq(L.probe.results[A_PEER].status, "same", "seen")
        eq(L.probe.results[A_PEER].why, L.WHY.iSee, "I see him")
    end))

    test("GF-038-A probe: presses over 2 minutes apart do not pair; a result fades after 10 minutes", done(function()
        local ns = login()
        local L = ns.Layer
        L.press()
        wow.advance(L.WINDOW + 30)
        peerProbe(ns, { seen = { A_SELF } })
        eq(L.probe.results[A_PEER], nil, "too late: no pair")
        eq(L.statusText(), L.NOBODY, "said so")
        wow.advance(L.KEEP)
        eq(L.statusText(), "", "faded")
    end))

    test("GF-038-A LY codec: round trip; old, future and malformed refused; my seen list holds members only", done(function()
        local ns = login()
        local L = ns.Layer
        local t = ns.Share.serverNow()
        local d = L.decode(L.encode({ at = t, mapID = MAP, seen = { A_PEER, A_THIRD },
            npcs = { { npc = "3100", spawn = "00004A1B2C", zone = "111" } } }))
        eq(d.at, t, "at"); eq(d.mapID, MAP, "map"); eq(#d.seen, 2, "seen"); eq(d.npcs[1].zone, "111", "npc")
        eq(L.decode(L.encode({ at = t - L.KEEP - 1, mapID = MAP })), nil, "too old")
        eq(L.decode(L.encode({ at = t + 600, mapID = MAP })), nil, "future")
        eq(L.decode("x.y"), nil, "malformed")
        eq(L.decode(string.rep("a", 300)), nil, "too long")
        local many = {}
        for i = 1, 20 do many[i] = string.format("0000-%08X", i) end
        eq(#L.decode(L.encode({ at = t, mapID = MAP, seen = many })).seen, L.MAX_SEEN, "capped")
        -- Someone not in the guild seen: not in my record.
        see("nameplate1", "Player-1111-00000009", "路人")
        see("nameplate2", G_PEER, "測試乙")
        L.press()
        wow.advance(2)
        local v = ns.Share.get(A_SELF, "LY").v
        ok(v:find(A_PEER, 1, true), "a member seen is listed")
        ok(not v:find("1111-00000009", 1, true), "a stranger is not")
        -- A stored record that ran out is dropped when read.
        peerProbe(ns, {})
        wow.advance(L.KEEP + 10)
        L.press()
        eq(ns.Share.get(A_PEER, "LY"), nil, "dropped from the store")
    end))

    test("GF-038-A layout: the switch, the button and the line sit after the map switch on the top row, inside the panel", done(function()
        local ns = login()
        ns.Framework.open("camp")
        local w, L = ns.CampUI.widgets, ns.Layer.widgets
        local function x(o) return o._points[1][4] end
        ok(x(L.switch) > x(w.map) + 28 + ns.labelWidth(ns.CampUI.MAP_LABEL), "switch after the map switch")
        ok(x(L.button) > x(L.switch) + 28 + ns.labelWidth(ns.Layer.SWITCH_LABEL), "button after the switch")
        local pw = ns.Framework.PANEL_WIDTH or 1100
        ok(x(L.status) + L.status:GetWidth() <= pw - 16, "line inside the panel")
        ok(L.status:GetWidth() >= ns.labelWidth("測試乙 同位面"), "room for one result: " .. L.status:GetWidth())
        eq(x(w.place), 20, "the place button did not move")
    end))
end
