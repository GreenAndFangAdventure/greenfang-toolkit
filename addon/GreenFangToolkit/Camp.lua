-- Camp (GF-007-B, v2.0 §3 冒險指南「野外營地」, §10 WORK-CAMP): my campfire,
-- the guild members' campfires, and the camp object list.
--
-- The game gives an AddOn no list of campfires (GF-007-A research): only
-- what is on me (auras), my spells' cooldowns and my own position. So:
--   * "I placed a campfire" comes from, in this order, the campfire spell
--     succeeding (UNIT_SPELLCAST_SUCCEEDED, player only), a campfire aura of
--     mine appearing (UNIT_AURA, player only, coalesced), or the page's
--     「我在這裡放了營火」 button. Each path is capability-checked and pcalled;
--     a secret value counts as nothing.
--   * How long it burns is estimated, on the short side (C.estimateEnd): the
--     countdown reaching 0 while the fire still burns is fine, the other way
--     round is not. C.realEnd is the hook for a real end time, once the game
--     is shown to give one.
--   * Members see each other's fires through GFTKS group "CF" (Share.lua
--     record layer, local = true: never uploaded, GF Sync not needed): one
--     record per author, newest wins, only the author writes it. A record
--     past its end is refused on receipt (never stored or relayed) and
--     dropped from the store when it runs out; turning sharing off sends a
--     tombstone. Older AddOns ignore the group.
--
-- Wire value of "CF" (base 36 numbers, "." separated):
--   <mapID>.<x>.<y>.<placedAt>.<endAt>.<tier>.<how>
--   x, y: 0..1000 (0.1 % of the map; empty when unknown); placedAt, endAt:
--   server time; tier: 1 basic, 2 journeyman, 3 expert, 0 unknown; how: c
--   (spell), a (aura), b (button).
--
-- Settings (GreenFangToolkitDB.settings.modules.camp, account wide):
--   share = false: do not share (nil, the default: share); map = false: no
--   members' pins on the world map (nil: shown); agreed = true once the
--   player said yes to sending the exact position.
-- My fire: .mine[<GUID>] = { mapID, x, y, placedAt, endAt, tier, how }.
--
-- Performance: two unit events for the player only, handled out of combat,
-- the aura one coalesced (1 s); one PLAYER_REGEN_ENABLED to look again after
-- combat. No OnUpdate. The countdown on the page and the map is redrawn once
-- a minute (sooner when a fire runs out first), only while one of them is
-- shown (C.tick: one C_Timer at a time, not repeated once nothing shows).

local _, ns = ...
local str = ns.str

local C = {}
ns.Camp = C

C.ID = "camp"
C.GROUP = "CF"
C.BASE = 600          -- the guides' 「約 10 分鐘」 (Warcraft Tavern; HostedGG via Kami Labs)
C.MARGIN = 120        -- the guides may round up: 20 % off the base
C.CLOCK = 30          -- server-time difference between two clients, rounding
C.BUTTON_LATE = 60    -- the button may be pressed a while after placing
C.AURA_LATE = 15      -- the aura shows a little after the fire
C.TICK = 60           -- page / map countdown redraw
C.LATE = { c = 0, a = C.AURA_LATE, b = C.BUTTON_LATE }
C.HOW_TEXT = { c = "放營火的施法", a = "身上的營火增益", b = "按鈕" }
C.MAX_ROWS = 8

-- Campfire spells (GF-007-A, Warcraft Tavern; to be checked in the game).
C.FIRE_SPELLS = { [1229737] = 1, [1283400] = 2, [1291341] = 3 }
C.TIER_TEXT = { [1] = "基本營火", [2] = "熟練營火", [3] = "專家營火" }
C.NEARBY_AURA = 1283391 -- Campfire Nearby
C.OBJECT_SPELLS = { 1229432, 1230564, 1230171, 1229517, 1263425 } -- the shared 1-hour cooldown

C.stats = { sent = 0, received = 0, expired = 0, withdrawn = 0 }
local expiredSeen = {}

local function fn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function isSecret(v)
    if v == nil or type(issecretvalue) ~= "function" then return false end
    local ok, s = pcall(issecretvalue, v)
    return ok and s == true
end
local function plain(v) if isSecret(v) then return nil end return v end
-- pcall a function by value; nil on a missing function, an error or a secret.
local function try(f, ...)
    if type(f) ~= "function" then return nil end
    local res = { pcall(f, ...) }
    if not res[1] then return nil end
    for i = 2, table.maxn(res) do res[i] = plain(res[i]) end
    return unpack(res, 2, table.maxn(res))
end
C.try = try

function C.now() return ns.Share.serverNow() end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

function C.settings() return ns.Framework.moduleSettings(C.ID) end
function C.shareOn() return C.settings().share ~= false end
function C.mapOn() return C.settings().map ~= false end
function C.agreed() return C.settings().agreed == true end

---------------------------------------------------------------------------
-- Time left (estimated, never longer than the base)
---------------------------------------------------------------------------

-- The end of a fire placed at placedAt, found by how ("c" / "a" / "b").
function C.estimateEnd(placedAt, how)
    return placedAt + C.BASE - C.MARGIN - C.CLOCK - (C.LATE[how] or C.BUTTON_LATE)
end
-- GF-007-B hook: a real end time from the game (nil until one is known).
function C.realEnd() return nil end
-- The end a received record may claim at most.
function C.capEnd(placedAt) return placedAt + C.BASE - C.MARGIN - C.CLOCK end

-- 「約剩 N 分（估計）」: whole minutes, rounded down; under a minute 「不到 1 分」.
function C.leftText(endAt, now)
    local left = (endAt or 0) - (now or C.now())
    if left <= 0 then return nil end
    local m = math.floor(left / 60)
    return m >= 1 and string.format("約剩 %d 分（估計）", m) or "約剩不到 1 分（估計）"
end

---------------------------------------------------------------------------
-- Wire
---------------------------------------------------------------------------

local b36, unb36 = function(n) return ns.Share.b36(n) end, function(s) return ns.Share.unb36(s) end

function C.encode(d)
    if type(d) ~= "table" or type(d.mapID) ~= "number" or type(d.placedAt) ~= "number" or type(d.endAt) ~= "number" then
        return nil
    end
    local function opt(v) return type(v) == "number" and b36(math.floor(v)) or "" end
    return table.concat({ b36(d.mapID), opt(d.x), opt(d.y), b36(d.placedAt), b36(d.endAt),
        b36(d.tier or 0), (d.how == "c" or d.how == "a") and d.how or "b" }, ".")
end

-- nil for anything malformed, and for a fire that has gone out (counted once;
-- quiet: a stored value read again, not counted).
function C.decode(v, quiet)
    if type(v) ~= "string" or #v > 60 then return nil end
    local m, x, y, p, e, tier, how = v:match("^(%w+)%.(%w*)%.(%w*)%.(%w+)%.(%w+)%.(%w+)%.([cab])$")
    if not m then return nil end
    local d = { mapID = unb36(m), placedAt = unb36(p), endAt = unb36(e), tier = unb36(tier), how = how }
    if x ~= "" then d.x = unb36(x) end
    if y ~= "" then d.y = unb36(y) end
    if not (d.mapID and d.mapID > 0 and d.mapID < 100000 and d.placedAt and d.endAt and d.tier) then return nil end
    if d.placedAt < ns.Share.EPOCH or d.endAt <= d.placedAt then return nil end
    if (d.x and (d.x < 0 or d.x > 1000)) or (d.y and (d.y < 0 or d.y > 1000)) then return nil end
    if d.tier > 3 then d.tier = 0 end
    d.endAt = math.min(d.endAt, C.capEnd(d.placedAt)) -- never longer than the base
    if d.endAt <= C.now() then
        if not quiet and not expiredSeen[v] then expiredSeen[v] = true; C.stats.expired = C.stats.expired + 1 end
        return nil
    end
    return d
end

ns.Share.registerGroup({
    name = "CAMP",
    ["local"] = true,
    tomb = true,
    match = function(g) return g == C.GROUP end,
    encode = function(_, d) return C.encode(d) end,
    decode = function(_, v) return C.decode(v) end,
})

---------------------------------------------------------------------------
-- Where am I
---------------------------------------------------------------------------

-- mapID, x, y (0..1000) or nil; x, y nil when the position cannot be read.
function C.position()
    local cm = rawget(_G, "C_Map")
    if not fn(cm, "GetBestMapForUnit") then return nil end
    local mapID = try(cm.GetBestMapForUnit, "player")
    if type(mapID) ~= "number" then return nil end
    if not fn(cm, "GetPlayerMapPosition") then return mapID end
    local pos = try(cm.GetPlayerMapPosition, mapID, "player")
    if type(pos) ~= "table" then return mapID end
    local px, py
    if type(pos.GetXY) == "function" then px, py = try(pos.GetXY, pos) else px, py = plain(pos.x), plain(pos.y) end
    if type(px) ~= "number" or type(py) ~= "number" or px < 0 or px > 1 or py < 0 or py > 1 then return mapID end
    return mapID, math.floor(px * 1000 + 0.5), math.floor(py * 1000 + 0.5)
end

local mapNames = {}
function C.mapName(mapID)
    if mapNames[mapID] then return mapNames[mapID] end
    local cm = rawget(_G, "C_Map")
    local info = fn(cm, "GetMapInfo") and try(cm.GetMapInfo, mapID) or nil
    local name = type(info) == "table" and str(plain(info.name)) or ""
    if name == "" then return "地圖 " .. tostring(mapID) end
    mapNames[mapID] = name
    return name
end

---------------------------------------------------------------------------
-- My fire
---------------------------------------------------------------------------

local function mineStore()
    local s = C.settings()
    if type(s.mine) ~= "table" then s.mine = {} end
    return s.mine
end
function C.mine()
    local guid = ns.selfGUID()
    local m = guid and mineStore()[guid]
    if type(m) ~= "table" then return nil end
    if (m.endAt or 0) <= C.now() then mineStore()[guid] = nil; return nil end
    return m
end
C.lastHow = nil -- how the last fire this session was found

-- A fire placed now (how: "c" / "a" / "b"). Returns the record.
function C.placed(how, tier)
    if ns.inCombat() then return nil, "combat" end
    local guid = ns.selfGUID()
    if not guid then return nil, "noguid" end
    local now = C.now()
    local mapID, x, y = C.position()
    local placedAt = now - (how == "a" and C.AURA_LATE or 0)
    local endAt = C.realEnd() or C.estimateEnd(now, how)
    local m = { mapID = mapID, x = x, y = y, placedAt = placedAt, endAt = endAt, tier = tier or 0, how = how }
    mineStore()[guid] = m
    C.lastHow = how
    C.publish()
    C.changed()
    return m
end

-- The confirm box before the exact position goes out the first time.
C.CONFIRM_TEXT = "要把營火的精確位置分享給公會成員嗎？\n同意後放營火會自動分享；不想分享就關掉「分享我的營火位置」。"
C.confirmShown = false

-- Send my fire (when sharing is on and agreed); ask first the first time.
function C.publish()
    local m = C.mine()
    if not (m and m.mapID and C.shareOn()) then return false end
    if not C.agreed() then
        if C.confirmShown then return false end
        C.confirmShown = true
        ns.Widgets.confirm(C.CONFIRM_TEXT, function()
            C.confirmShown = false
            C.settings().agreed = true
            C.publish()
            C.changed()
        end, function()
            C.confirmShown = false
            if not C.agreed() then C.settings().share = false; C.changed() end
        end)
        return false
    end
    local Share = ns.Share
    local a = Share.selfAuthor()
    local s = Share.store()
    if not (a and s) then return false end
    local v = C.encode(m)
    if not v then return false end
    local t = Share.serverNow()
    local before = Share.get(a, C.GROUP)
    local tomb = s.tomb[a] and s.tomb[a][C.GROUP]
    if tomb and tomb >= t then t = tomb + 1 end
    if before and before.t >= t then t = before.t + 1 end
    local r = Share.offer(a, C.GROUP, t, Share.hash(v), v, true, a)
    if r ~= "new" and r ~= "confirm" then return false end
    if Share.sendRecord(a, C.GROUP, true) then C.stats.sent = C.stats.sent + 1 end
    return true
end

-- Sharing on / off. Off: a tombstone goes out, members drop my fire.
function C.setShare(on)
    on = on and true or false
    if on then C.settings().share = nil else C.settings().share = false end
    if on then
        C.publish()
    else
        local Share = ns.Share
        local a, s = Share.selfAuthor(), Share.store()
        if a and s and (Share.get(a, C.GROUP) or (s.tomb[a] and s.tomb[a][C.GROUP])) then
            local t = Share.serverNow()
            local rec = Share.get(a, C.GROUP)
            if rec and rec.t >= t then t = rec.t + 1 end
            Share.applyTomb(a, C.GROUP, t)
            Share.sendRecord(a, C.GROUP, true)
            C.stats.withdrawn = C.stats.withdrawn + 1
        end
    end
    C.changed()
end

function C.setMap(on)
    if on then C.settings().map = nil else C.settings().map = false end
    if ns.CampMap then ns.CampMap.refresh() end
end

---------------------------------------------------------------------------
-- Members' fires
---------------------------------------------------------------------------

-- Remove records whose fire went out (nothing keeps them; decode refuses them).
function C.sweep()
    local s = ns.Share.store()
    if not s then return 0 end
    local now, n = C.now(), 0
    local gone = {}
    for a, groups in pairs(s.rec) do
        local r = groups[C.GROUP]
        if r then
            local d = C.decodeStored(r.v)
            if not d or d.endAt <= now then gone[#gone + 1] = a end
        end
    end
    for _, a in ipairs(gone) do if ns.Share.dropRecord(a, C.GROUP) then n = n + 1 end end
    return n
end
-- A stored value read again (not counted: it was counted when it came, or it is ours).
function C.decodeStored(v) return C.decode(v, true) end

-- { a, name, mapID, x, y, endAt, tier }, latest end first. A fire that ran
-- out (mine too) is dropped from the store on the way.
function C.fires()
    local s = ns.Share.store()
    local out, gone = {}, {}
    local me = ns.Share.selfAuthor()
    local now = C.now()
    if s then
        for a, groups in pairs(s.rec) do
            local r = groups[C.GROUP]
            local d = r and C.decodeStored(r.v)
            if r and not d then gone[#gone + 1] = a end -- mine too: it must not be offered again
            if d and a ~= me then
                if d.endAt > now then
                    local m = ns.Share.memberFor(a)
                    d.a = a
                    d.name = m and ns.shortName(m.name) or "公會成員"
                    out[#out + 1] = d
                end
            end
        end
    end
    for _, a in ipairs(gone) do ns.Share.dropRecord(a, C.GROUP) end
    table.sort(out, function(p, q) if p.endAt ~= q.endAt then return p.endAt > q.endAt end return p.a < q.a end)
    return out
end

---------------------------------------------------------------------------
-- What is on me (the 我的營火 part): auras and the shared cooldown
---------------------------------------------------------------------------

local function spellName(id)
    local sp = rawget(_G, "C_Spell")
    return fn(sp, "GetSpellName") and try(sp.GetSpellName, id) or nil
end
C.spellName = spellName

-- { { label, name, left, duration } } for the camp auras on me; nil without the function.
function C.auras()
    local ua = rawget(_G, "C_UnitAuras")
    if not fn(ua, "GetPlayerAuraBySpellID") then return nil end
    local now = try(rawget(_G, "GetTime"))
    local out = {}
    for _, a in ipairs(ns.Probe.CAMP_AURAS) do
        local aura = try(ua.GetPlayerAuraBySpellID, a.id)
        if type(aura) == "table" then
            local exp, dur = plain(aura.expirationTime), plain(aura.duration)
            out[#out + 1] = { id = a.id, label = a.label, name = plain(aura.name) or spellName(a.id),
                left = (type(exp) == "number" and exp > 0 and now) and math.max(0, exp - now) or nil,
                duration = type(dur) == "number" and dur or nil, source = plain(aura.sourceUnit),
                mine = plain(aura.isFromPlayerOrPlayerPet) }
        end
    end
    return out
end

-- Seconds left on the camp object cooldown (the largest among the known spells); nil unknown.
function C.objectCooldown()
    local sp = rawget(_G, "C_Spell")
    if not fn(sp, "GetSpellCooldown") then return nil end
    local now = try(rawget(_G, "GetTime"))
    local best, known = 0, false
    for _, id in ipairs(C.OBJECT_SPELLS) do
        if spellName(id) then
            local cd = try(sp.GetSpellCooldown, id)
            if type(cd) == "table" then
                local start, dur = plain(cd.startTime), plain(cd.duration)
                if type(start) == "number" and type(dur) == "number" then
                    known = true
                    if dur > 1.5 and now then best = math.max(best, start + dur - now) end
                end
            end
        end
    end
    return known and best or nil
end

function C.mmss(sec)
    sec = math.max(0, math.floor((sec or 0) + 0.5))
    if sec >= 3600 then return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60) end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

---------------------------------------------------------------------------
-- Detection (events)
---------------------------------------------------------------------------

local nearbyBefore = false
-- The aura path: a campfire aura of mine appears and no fire of mine is known.
function C.checkAuras()
    if ns.inCombat() then return end
    local list = C.auras()
    local nearby, mine = false, false
    for _, a in ipairs(list or {}) do
        if a.id == C.NEARBY_AURA then
            nearby = true
            mine = a.source == "player" or a.mine == true
        end
    end
    if nearby and not nearbyBefore and mine and not C.mine() then C.placed("a") end
    nearbyBefore = nearby
    C.changed()
end

function C.onSpell(unit, _, spellID)
    if unit ~= "player" or ns.inCombat() then return end
    spellID = plain(spellID)
    local tier = type(spellID) == "number" and C.FIRE_SPELLS[spellID] or nil
    if tier then C.placed("c", tier) end
end

local listeners = {}
function C.onChange(f) listeners[#listeners + 1] = f end
function C.changed()
    for _, f in ipairs(listeners) do pcall(f) end
end

C.EVENTS = { "UNIT_AURA", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_REGEN_ENABLED" }
do
    local f = CreateFrame("Frame")
    C.eventFrame = f
    local function reg(e, unitEvent)
        if unitEvent and type(f.RegisterUnitEvent) == "function" and pcall(f.RegisterUnitEvent, f, e, "player") then return end
        pcall(f.RegisterEvent, f, e)
    end
    reg("UNIT_AURA", true)
    reg("UNIT_SPELLCAST_SUCCEEDED", true)
    reg("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(_, event, unit, ...)
        if event == "UNIT_AURA" then
            if unit ~= "player" or ns.inCombat() then return end
            ns.coalesce("camp-aura", 1, function() pcall(C.checkAuras) end)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            pcall(C.onSpell, unit, ...)
        elseif event == "PLAYER_REGEN_ENABLED" then
            ns.coalesce("camp-aura", 1, function() pcall(C.checkAuras) end)
        end
    end)
end

-- Members' fires changed: count, then redraw (coalesced).
local lastSeen = {}
ns.Share.onUpdate(function(a)
    if a == ns.Share.selfAuthor() then return end
    local r = ns.Share.get(a, C.GROUP)
    if r and lastSeen[a] ~= r.t then
        lastSeen[a] = r.t
        C.stats.received = C.stats.received + 1
    elseif not r then
        lastSeen[a] = nil
    end
    ns.coalesce("camp-share", 1, function() C.sweep(); C.changed() end)
end)

---------------------------------------------------------------------------
-- The countdown: redrawn once a minute while the page or the map shows it
---------------------------------------------------------------------------

local ticking = false
function C.visible()
    local U, M = ns.CampUI, ns.CampMap
    return (U and U.isShown and U.isShown()) or (M and M.isShown and M.isShown()) or false
end
-- The next redraw: in a minute, or right after the soonest fire runs out.
function C.nextTick()
    local now, soonest = C.now(), nil
    local m = C.mine()
    if m then soonest = m.endAt end
    for _, d in ipairs(C.fires()) do if not soonest or d.endAt < soonest then soonest = d.endAt end end
    if not soonest then return C.TICK end
    return math.max(1, math.min(C.TICK, soonest - now + 1))
end
function C.tick()
    if ticking then return end
    ticking = true
    ns.after(C.nextTick(), function()
        ticking = false
        if not C.visible() then return end
        C.sweep()
        C.changed()
        C.tick()
    end)
end
C.isTicking = function() return ticking end

---------------------------------------------------------------------------
-- 同步與診斷
---------------------------------------------------------------------------

function C.diagText()
    local st = C.stats
    local m = C.mine()
    return string.format("分享我的營火位置：%s%s｜在地圖上顯示會友營火：%s｜這次登入送出 %d 筆、收到 %d 筆、丟掉過期 %d 筆、撤回 %d 次｜我的營火：%s｜上次放營火是怎麼知道的：%s｜會友的營火現在 %d 個",
        C.shareOn() and "開" or "關", C.agreed() and "（已同意送出位置）" or "（還沒同意送出位置）",
        C.mapOn() and "開" or "關", st.sent, st.received, st.expired, st.withdrawn,
        m and (C.mapName(m.mapID or 0) .. "，" .. (C.leftText(m.endAt) or "")) or "沒有",
        C.lastHow and C.HOW_TEXT[C.lastHow] or "這次登入還沒有", #C.fires())
end

function C.resetSession()
    for k in pairs(C.stats) do C.stats[k] = 0 end
    expiredSeen, lastSeen, mapNames, nearbyBefore, ticking = {}, {}, {}, false, false
    C.lastHow, C.confirmShown = nil, false
end
