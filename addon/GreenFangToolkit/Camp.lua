-- Camp (GF-007-B/C, v2.0 §3 冒險指南「野外營地」, §10 WORK-CAMP): my campfire,
-- the guild members' campfires, and what is at a camp.
--
-- The game gives an AddOn no list of campfires; what is on me tells a lot
-- (GF-007-C: the way the CampWise, campfires and CampfireBuddy AddOns
-- already do it on Forever):
--   * I placed a fire: the spell of USING a campfire kit succeeds
--     (UNIT_SPELLCAST_SUCCEEDED, player only, spell ID checked for secret
--     first: the campfires AddOn's way), or I press 「我在這裡放了營火」. Then
--     its end is estimated. GF-007-G: the Cooking recipe that makes the kit
--     is not placing (it was taken for it before); see C.placeTier.
--   * I sit at a fire (mine or anyone's): Welcoming Campfire appears. My
--     position then is the fire's (CampWise's way; Campfire Nearby reaches
--     about 100 yards, so it is not used for the place).
--   * I am still there: Campfire Nearby stays; while it does I confirm the
--     fire once a minute.
--   * It went out: Campfire Nearby goes while I am still where I sat (no
--     other fire can be that close: the campfires AddOn's way). I walked
--     off: Campfire Nearby goes and I am far from it.
--   * What is at the camp: the Camp Benefits tooltip, one "object: effect"
--     line per object (CampWise, CampfireBuddy), counted only when the buff
--     was given at this fire (applied after I sat down).
-- Each path is capability-checked and pcalled; nothing is read in combat or
-- while auras are secret (C_Secrets.ShouldAurasBeSecret); a secret value
-- counts as nothing; after combat the auras are read once again.
--
-- Time left, on the short side (owner: the countdown may end early, never late):
--   placed by me: placedAt + 14 min - margins (C.estimateEnd), 「約剩 N 分（估計）」
--   only sat at:  nobody knows when it was placed, so it is shown as
--                 「不明（他沒放）」 for as long as someone confirms it (every
--                 minute; gone C.CONFIRM_TTL after the last word), and gone
--                 at once when the sitter says it went out or they left.
--   GF-007-E: a placer's estimate ran out while someone still sits there:
--                 「估計時間到了」 (remembered for this session, C.pastEstimates).
--   The page has the time in a column of its own, the map a short text under
--   each pin (C.fireTime); the tooltips say why there is no time.
--
-- Members see each other's fires through GFTKS group "CF" (Share.lua record
-- layer, local = true: never uploaded, GF Sync not needed): one record per
-- author ("the fire I am at / placed"), newest wins, only the author writes
-- it. A record past its end is refused on receipt (never stored or relayed)
-- and dropped from the store when it runs out; leaving, the fire going out
-- or turning sharing off sends a tombstone. Reports of several members within
-- C.SAME_YARDS on one map are one fire (C.fires). Older AddOns ignore the group.
--
-- Wire value of "CF" (base 36 numbers, "." separated):
--   <mapID>.<x>.<y>.<placedAt>.<seenAt>.<endAt>.<tier>.<how>.<objects>
--   x, y: 0..1000 (0.1 % of the map; empty when unknown); placedAt: server
--   time, empty when not placed by me; seenAt: last confirmed; endAt: the
--   end the author claims; tier: 1..3, 0 unknown; how: c (spell), b
--   (button), s (sat at it); objects: CampData codes, one character each.
--
-- Settings (GreenFangToolkitDB.settings.modules.camp, account wide):
--   share = false: do not share (nil, the default: share); map = false: no
--   members' pins (nil: shown); agreed = true once the player said yes to
--   sending the exact position. My fire: .mine[<GUID>].
--
-- Performance: two unit events for the player only, handled out of combat,
-- the aura one coalesced (1 s); PLAYER_REGEN_ENABLED to read again after
-- combat. No OnUpdate. Timers, one at a time each: the minute confirm while
-- I am at a fire; the countdown redraw while the page or the map shows it.

local _, ns = ...
local str = ns.str
local D = ns.CampData

local C = {}
ns.Camp = C

C.ID = "camp"
C.GROUP = "CF"
-- GF-007-G (owner 2026-12-04, D-025: 「依照其他插件建議我們取 14 分鐘」): five
-- AddOns say 15 minutes (campfires, CozyFire, CampfireBuddy, super-tweaks;
-- CampWise alone 10); we take 14, one minute short, and no longer cut 20 %
-- (it was 600 - 120). Not measured in the game. Old versions still cap a
-- received fire at their own 600 - 120 - 30: they show it shorter, never longer.
C.BASE = 840          -- 14 minutes
C.MARGIN = 0          -- the minute short of 15 is the margin
C.CLOCK = 30          -- server-time difference between two clients, rounding
C.BUTTON_LATE = 60    -- the button may be pressed a while after placing
C.LATE = { c = 0, b = C.BUTTON_LATE }
C.CONFIRM_EVERY = 60  -- while at a fire
C.CONFIRM_TTL = 150   -- a fire only sat at is shown this long after the last word
C.SAME_YARDS = 50     -- CampWise: reports this close are one camp
C.OUT_YARDS = 100     -- Campfire Nearby's reach (the campfires AddOn)
C.FRESH_SLACK = 15    -- Camp Benefits given this long before I sat down still counts (CampWise)
C.TICK = 60           -- page / map countdown redraw
C.HOW_TEXT = { c = "放營火的施法", b = "按鈕", s = "坐在營火旁" }
C.MAX_ROWS = 8

-- The fallback tier names (GF-007-G: the game's words); C.tierName asks the game first.
C.TIER_TEXT = { [1] = D.FIRES[1].name, [2] = D.FIRES[2].name, [3] = D.FIRES[3].name }
C.NEARBY_AURA = D.AURAS.nearby
C.OBJECT_SPELLS = { 1229432, 1230564, 1230171, 1229517, 1263425, 1229504, 1230117, 1229705 } -- the shared 1-hour cooldown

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
local function gameTime() return try(rawget(_G, "GetTime")) end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

function C.settings() return ns.Framework.moduleSettings(C.ID) end
function C.shareOn() return C.settings().share ~= false end
function C.mapOn() return C.settings().map ~= false end
function C.agreed() return C.settings().agreed == true end

---------------------------------------------------------------------------
-- Time left
---------------------------------------------------------------------------

function C.estimateEnd(placedAt, how)
    return placedAt + C.BASE - C.MARGIN - C.CLOCK - (C.LATE[how] or C.BUTTON_LATE)
end
-- Hook for a real end time from the game (nil until one is known).
function C.realEnd() return nil end
-- The end a received record may claim at most.
function C.capEnd(d)
    local cap = d.seenAt + C.CONFIRM_TTL
    if d.placedAt then cap = math.max(cap, d.placedAt + C.BASE - C.MARGIN - C.CLOCK) end
    return cap
end

-- 「約剩 N 分（估計）」: whole minutes, rounded down; under a minute 「不到 1 分」.
function C.leftText(endAt, now)
    local left = (endAt or 0) - (now or C.now())
    if left <= 0 then return nil end
    local m = math.floor(left / 60)
    return m >= 1 and string.format("約剩 %d 分（估計）", m) or "約剩不到 1 分（估計）"
end

-- GF-007-E (owner 2026-12-03: 「會友的營地為何沒有顯示剩餘時間?」; 「時間獨立出來
-- 顯示，地圖上也顯示吧」): the words of a member's fire's time. cell: the page's
-- 剩餘時間 column (at most 7 characters); pin: under the map pin (at most 3);
-- tip: the tooltips' first line, then why there is no time.
C.TIME = {
    head = "剩餘時間",
    sat = "不明（他沒放）", satPin = "不明",
    past = "估計時間到了", pastPin = "時間到",
    tipNone = "剩餘時間：",
    satWhy = "分享這個營火的會友只是坐在火邊，不是放營火的人，不知道營火何時放的，所以算不出還剩多久；有會友在火邊就一直列著，都離開或營火熄了就消失。",
    pastWhy = "放營火的會友估計的時間已經到了，但還有會友坐在火邊，營火可能還在；他們都離開或營火熄了就消失。",
    leftWhy = "從放營火的時間估計，估得比較短，營火可能還會多燒一會兒；時間到了，沒有會友還在火邊就消失。",
}
C.PAST_KEEP = 1800 -- a run-out estimate is remembered this long (seconds)

---------------------------------------------------------------------------
-- Wire
---------------------------------------------------------------------------

local b36, unb36 = function(n) return ns.Share.b36(n) end, function(s) return ns.Share.unb36(s) end

function C.encode(d)
    if type(d) ~= "table" or type(d.mapID) ~= "number" or type(d.seenAt) ~= "number" or type(d.endAt) ~= "number" then
        return nil
    end
    local function opt(v) return type(v) == "number" and b36(math.floor(v)) or "" end
    local how = ((d.how == "c" or d.how == "b") and d.placedAt) and d.how or "s"
    return table.concat({ b36(d.mapID), opt(d.x), opt(d.y), how == "s" and "" or opt(d.placedAt), b36(d.seenAt),
        b36(d.endAt), b36(d.tier or 0), how, D.encode(d.objects) }, ".")
end

-- nil for anything malformed, and for a fire that has gone out (counted once;
-- quiet: a stored value read again, not counted).
function C.decode(v, quiet)
    if type(v) ~= "string" or #v > 80 then return nil end
    local m, x, y, p, seen, e, tier, how, objs =
        v:match("^(%w+)%.(%w*)%.(%w*)%.(%w*)%.(%w+)%.(%w+)%.(%w+)%.([cbs])%.(%w*)$")
    if not m then return nil end
    local d = { mapID = unb36(m), seenAt = unb36(seen), endAt = unb36(e), tier = unb36(tier), how = how }
    if x ~= "" then d.x = unb36(x) end
    if y ~= "" then d.y = unb36(y) end
    if p ~= "" then d.placedAt = unb36(p) end
    if not (d.mapID and d.mapID > 0 and d.mapID < 100000 and d.seenAt and d.endAt and d.tier) then return nil end
    if (how == "s") ~= (d.placedAt == nil) then return nil end
    if d.seenAt < ns.Share.EPOCH or (d.placedAt and (d.placedAt > d.seenAt or d.placedAt < ns.Share.EPOCH)) then return nil end
    if (d.x and (d.x < 0 or d.x > 1000)) or (d.y and (d.y < 0 or d.y > 1000)) then return nil end
    if d.tier > 3 then d.tier = 0 end
    d.objects = D.decode(objs)
    d.endAt = math.min(d.endAt, C.capEnd(d)) -- never longer than the base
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
-- Where am I; how far apart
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
    if type(px) ~= "number" or type(py) ~= "number" or px < 0 or px > 1 or py < 0 or py > 1 or (px == 0 and py == 0) then
        return mapID
    end
    return mapID, math.floor(px * 1000 + 0.5), math.floor(py * 1000 + 0.5)
end

-- Yards between two points (0..1000) on one map; without the map's size a
-- 1 % step counts as 10 yards. nil when a point is unknown.
local sizes = {}
function C.yards(mapID, x1, y1, x2, y2)
    if not (x1 and y1 and x2 and y2) then return nil end
    local size = sizes[mapID]
    if size == nil then
        local cm = rawget(_G, "C_Map")
        local w, h = nil, nil
        if fn(cm, "GetMapWorldSize") then w, h = try(cm.GetMapWorldSize, mapID) end
        size = (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) and { w, h } or false
        sizes[mapID] = size
    end
    local w, h = 1000, 1000
    if size then w, h = size[1], size[2] end
    local dx, dy = (x2 - x1) / 1000 * w, (y2 - y1) / 1000 * h
    return math.sqrt(dx * dx + dy * dy)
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
-- Auras (never in combat, never while secret)
---------------------------------------------------------------------------

function C.aurasLocked()
    if ns.inCombat() then return true end
    local cs = rawget(_G, "C_Secrets")
    if fn(cs, "ShouldAurasBeSecret") and try(cs.ShouldAurasBeSecret) == true then return true end
    return false
end

local function spellName(id)
    local sp = rawget(_G, "C_Spell")
    return fn(sp, "GetSpellName") and try(sp.GetSpellName, id) or nil
end
C.spellName = spellName

local function aura(id)
    local ua = rawget(_G, "C_UnitAuras")
    if not fn(ua, "GetPlayerAuraBySpellID") then return nil end
    local a = try(ua.GetPlayerAuraBySpellID, id)
    if type(a) ~= "table" then return nil end
    local exp, dur = plain(a.expirationTime), plain(a.duration)
    return { id = id, name = plain(a.name) or spellName(id), instance = plain(a.auraInstanceID),
        expirationTime = type(exp) == "number" and exp or nil, duration = type(dur) == "number" and dur or nil }
end
C.aura = aura

-- The camp auras on me for the page: { { id, label, name, left } }; nil without the function or locked.
C.AURA_LIST = {
    { id = D.AURAS.nearby, label = "營火在附近" }, { id = D.AURAS.welcoming, label = "歡迎營火" },
    { id = D.AURAS.benefits, label = "營地效果" }, { id = D.AURAS.purple, label = "紫焰" },
    { id = D.AURAS.boostedRest, label = "加強休息冷卻" },
    { id = D.AURAS.wellRested, label = "睡袋休息" },
}
function C.auras()
    if not fn(rawget(_G, "C_UnitAuras"), "GetPlayerAuraBySpellID") or C.aurasLocked() then return nil end
    local now = gameTime()
    local out = {}
    for _, a in ipairs(C.AURA_LIST) do
        local r = aura(a.id)
        if r then
            r.label = a.label
            r.left = (r.expirationTime and r.expirationTime > 0 and now) and math.max(0, r.expirationTime - now) or nil
            out[#out + 1] = r
        end
    end
    return out
end

-- GF-007-G: a purple campfire's doubled Camp Benefits (2 hours, effects
-- doubled): 紫焰 on me, or Camp Benefits longer than D.DOUBLED_AFTER (CampWise's
-- way). auras: C.auras()' list (nil: read it). Only on my screen: not shared.
C.DOUBLED_TEXT = "效果加倍"
function C.doubled(auras)
    auras = auras or C.auras()
    for _, a in ipairs(auras or {}) do
        if a.id == D.AURAS.purple then return true end
        if a.id == D.AURAS.benefits and a.duration and a.duration > D.DOUBLED_AFTER then return true end
    end
    return false
end

-- The objects listed in my Camp Benefits tooltip ({ CampData object }, in
-- tooltip order) and whether the buff was given at the fire I sat at.
function C.benefitObjects(arrivedAt)
    local b = aura(D.AURAS.benefits)
    if not b then return nil end
    local ti = rawget(_G, "C_TooltipInfo")
    local data
    if b.instance and fn(ti, "GetUnitBuffByAuraInstanceID") then data = try(ti.GetUnitBuffByAuraInstanceID, "player", b.instance)
    elseif b.instance and fn(ti, "GetUnitAuraByAuraInstanceID") then data = try(ti.GetUnitAuraByAuraInstanceID, "player", b.instance) end
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and plain(line.leftText)
        if type(text) == "string" then
            for piece in text:gmatch("[^\r\n]+") do
                local name = piece:match("^%s*(.-)%s*:") or piece:match("^%s*(.-)%s*：")
                local o = name and D.byName(name)
                if o and not seen[o] then seen[o] = true; out[#out + 1] = o end
            end
        end
    end
    local fresh = false
    if arrivedAt and b.expirationTime and b.duration and b.duration > 0 then
        fresh = b.expirationTime - b.duration >= arrivedAt - C.FRESH_SLACK
    end
    return out, fresh
end

-- Seconds left on the camp object cooldown (the largest among the known spells); nil unknown.
function C.objectCooldown()
    local sp = rawget(_G, "C_Spell")
    if not fn(sp, "GetSpellCooldown") then return nil end
    local now = gameTime()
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
-- My fire: the one I placed or sit at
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
local function setMine(m)
    local guid = ns.selfGUID()
    if guid then mineStore()[guid] = m end
end
C.lastHow = nil -- how the last fire this session was found
C.atFire = false  -- I sat at (or placed) a fire and Campfire Nearby is still on me
C.arrivedAt = nil -- GetTime() when I got there
C.nearbySeen = false -- Campfire Nearby was on me since then (its loss only counts after that)

-- The same fire as my record? (same map and within C.SAME_YARDS)
local function sameFire(m, mapID, x, y)
    if not (m and m.mapID == mapID) then return false end
    local d = C.yards(mapID, m.x, m.y, x, y)
    return d == nil or d <= C.SAME_YARDS
end

-- I placed a fire now (how: "c" spell, "b" button). Returns the record.
function C.placed(how, tier)
    if ns.inCombat() then return nil, "combat" end
    if not ns.selfGUID() then return nil, "noguid" end
    local now = C.now()
    local mapID, x, y = C.position()
    local endAt = C.realEnd() or C.estimateEnd(now, how)
    local m = { mapID = mapID, x = x, y = y, placedAt = now, seenAt = now, endAt = endAt, tier = tier or 0, how = how }
    setMine(m)
    C.lastHow = how
    -- The spell: I stand at it. The button: only when a fire is on me.
    local near = not C.aurasLocked() and aura(D.AURAS.nearby) ~= nil
    C.atFire, C.nearbySeen = how == "c" or near, near
    C.arrivedAt = C.atFire and gameTime() or nil
    C.publish()
    C.changed()
    C.confirmLoop()
    return m
end

-- I sat down at a fire (Welcoming Campfire appeared).
function C.satDown()
    local now = C.now()
    local mapID, x, y = C.position()
    if not mapID then return nil end
    local m = C.mine()
    C.atFire, C.arrivedAt = true, gameTime()
    C.nearbySeen = aura(D.AURAS.nearby) ~= nil
    if m and m.placedAt and sameFire(m, mapID, x, y) then
        -- My own fire: keep its estimate; the spot where I sit is the exact one.
        m.x, m.y, m.seenAt = x or m.x, y or m.y, now
    else
        m = { mapID = mapID, x = x, y = y, seenAt = now, endAt = now + C.CONFIRM_TTL, tier = 0, how = "s" }
        C.lastHow = "s"
    end
    setMine(m)
    C.publish()
    C.confirmLoop()
    return m
end

-- Still at the fire: confirm (and read what is at the camp).
function C.confirm()
    local m = C.mine()
    if not (m and C.atFire) then return false end
    local now = C.now()
    m.seenAt = now
    if m.how == "s" then m.endAt = now + C.CONFIRM_TTL end
    local objs, fresh = C.benefitObjects(C.arrivedAt)
    if objs and fresh then m.objects = objs end
    C.publish()
    return true
end

-- Campfire Nearby went: the fire went out (I am still where I sat) or I left.
function C.nearbyGone()
    local m = C.mine()
    C.atFire = false
    if not m then return nil end
    local mapID, x, y = C.position()
    local d = (mapID == m.mapID) and C.yards(mapID, m.x, m.y, x, y) or nil
    local out = mapID == m.mapID and (d == nil or d <= C.OUT_YARDS)
    if out or m.how == "s" then
        setMine(nil)
        C.withdraw()
        C.changed()
        return out and "out" or "left"
    end
    return "left" -- my own fire still burns; its estimate stands
end

-- The confirm box before the exact position goes out the first time.
C.CONFIRM_TEXT = "要把營火的精確位置分享給公會成員嗎？\n同意後放營火或坐在營火旁會自動分享；不想分享就關掉「分享我的營火位置」。"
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
    local a, s = Share.selfAuthor(), Share.store()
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

-- My record goes (a tombstone to everyone).
function C.withdraw()
    local Share = ns.Share
    local a, s = Share.selfAuthor(), Share.store()
    local rec = a and s and Share.get(a, C.GROUP)
    if not rec then return false end
    local t = Share.serverNow()
    if rec.t >= t then t = rec.t + 1 end
    Share.applyTomb(a, C.GROUP, t)
    Share.sendRecord(a, C.GROUP, true)
    C.stats.withdrawn = C.stats.withdrawn + 1
    return true
end

-- Sharing on / off. Off: a tombstone goes out, members drop my fire.
function C.setShare(on)
    if on then C.settings().share = nil else C.settings().share = false end
    if on then C.publish() else C.withdraw() end
    C.changed()
end

function C.setMap(on)
    if on then C.settings().map = nil else C.settings().map = false end
    if ns.CampMap then ns.CampMap.refresh() end
end

-- The minute confirm while I am at a fire (one C_Timer at a time).
local confirming = false
function C.confirmLoop()
    if confirming or not C.atFire then return end
    confirming = true
    ns.after(C.CONFIRM_EVERY, function()
        confirming = false
        if not C.atFire then return end
        if not ns.inCombat() then
            pcall(C.checkAuras)
            if C.atFire then C.confirm() end
        end
        C.confirmLoop()
    end)
end
C.isConfirming = function() return confirming end

---------------------------------------------------------------------------
-- Members' fires
---------------------------------------------------------------------------

-- GF-007-E: placers' estimates seen this session, by author:
-- { mapID, x, y, endAt } (memory only; nothing saved, nothing sent).
local pastEst = {}
function C.pastEstimates() return pastEst end

-- Every live report of others: { a, name, mapID, x, y, placedAt, seenAt, endAt, tier, how, objects }.
-- A report that ran out (mine too) is dropped from the store on the way.
function C.reports()
    local s = ns.Share.store()
    local out, gone = {}, {}
    local me = ns.Share.selfAuthor()
    local now = C.now()
    local live = {}
    if s then
        for a, groups in pairs(s.rec) do
            local r = groups[C.GROUP]
            local d = r and C.decode(r.v, true)
            if r and not d then gone[#gone + 1] = a end -- it must not be offered again
            if d and a ~= me and d.endAt > now then
                local m = ns.Share.memberFor(a)
                d.a = a
                d.name = m and ns.shortName(m.name) or "公會成員"
                out[#out + 1] = d
                live[a] = true
                if d.placedAt then pastEst[a] = { mapID = d.mapID, x = d.x, y = d.y, endAt = d.endAt } end
            end
        end
    end
    for _, a in ipairs(gone) do ns.Share.dropRecord(a, C.GROUP) end
    -- GF-007-E: keep a placer's estimate once it ran out (C.PAST_KEEP); one
    -- taken back before its end (the fire went out, sharing off) is forgotten.
    for a, e in pairs(pastEst) do
        if (not live[a] and e.endAt > now) or e.endAt <= now - C.PAST_KEEP then pastEst[a] = nil end
    end
    table.sort(out, function(p, q) return p.a < q.a end)
    return out
end

-- The fires: reports within C.SAME_YARDS on one map are one fire.
--   { a (the first reporter), authors = { [a] = true }, names, name, mapID, x, y,
--     endAt (the latest claim), estimate (a placer's end, or nil), objects, tier }
-- Latest end first.
function C.fires()
    local fires = {}
    for _, d in ipairs(C.reports()) do
        local f
        for _, g in ipairs(fires) do
            if g.mapID == d.mapID then
                local yd = C.yards(d.mapID, g.x, g.y, d.x, d.y)
                if yd and yd <= C.SAME_YARDS then f = g; break end
            end
        end
        if not f then
            f = { a = d.a, authors = {}, names = {}, mapID = d.mapID, x = d.x, y = d.y, endAt = d.endAt, objects = {}, tier = 0 }
            fires[#fires + 1] = f
        end
        f.authors[d.a] = true
        f.names[#f.names + 1] = d.name
        if d.endAt > f.endAt then f.endAt = d.endAt end
        if d.placedAt then
            f.estimate = math.max(f.estimate or 0, d.endAt)
            f.x, f.y = d.x or f.x, d.y or f.y -- the placer stood at it
        end
        if #d.objects > #f.objects then f.objects = d.objects end
        if d.tier > f.tier then f.tier = d.tier end
    end
    local now = C.now()
    for _, f in ipairs(fires) do
        f.name = f.names[1] .. (#f.names > 1 and string.format(" 等 %d 人", #f.names) or "")
        -- GF-007-E: no live estimate, but one ran out at this fire.
        if not f.estimate then
            for _, e in pairs(pastEst) do
                if e.endAt <= now and e.mapID == f.mapID then
                    local yd = C.yards(f.mapID, e.x, e.y, f.x, f.y)
                    if yd == nil or yd <= C.SAME_YARDS then f.pastEstimate = math.max(f.pastEstimate or 0, e.endAt) end
                end
            end
        end
    end
    table.sort(fires, function(p, q) if p.endAt ~= q.endAt then return p.endAt > q.endAt end return p.a < q.a end)
    return fires
end

-- GF-007-E: a fire's time. kind: "left" (a placer's estimate still runs),
-- "past" (it ran out, someone still sits there), "sat" (nobody who shares
-- it placed it). cell: the page's column; pin: under the map pin.
function C.fireTime(f, now)
    now = now or C.now()
    local T = C.TIME
    if f.estimate and f.estimate > now then
        local m = math.floor((f.estimate - now) / 60)
        if m >= 1 then return "left", string.format("約剩 %d 分", m), string.format("%d 分", m) end
        return "left", "不到 1 分", "<1 分"
    end
    if f.pastEstimate then return "past", T.past, T.pastPin end
    return "sat", T.sat, T.satPin
end

-- The tooltips' first line: 「約剩 N 分（估計）」, else 「剩餘時間：…」.
function C.fireTimeText(f, now)
    now = now or C.now()
    local kind, cell = C.fireTime(f, now)
    if kind == "left" then return C.leftText(f.estimate, now) end
    return C.TIME.tipNone .. cell
end
-- The tooltips' second line: what the time means / why there is none.
function C.fireTimeWhy(f, now)
    local kind = C.fireTime(f, now)
    return C.TIME[kind .. "Why"]
end

-- The objects as names ("" when none known).
function C.objectNames(list)
    local out = {}
    for _, o in ipairs(list or {}) do out[#out + 1] = D.nameOf(o) end
    return table.concat(out, "、")
end

-- Remove reports whose fire ran out. Returns how many went.
function C.sweep()
    local s = ns.Share.store()
    if not s then return 0 end
    local function count()
        local n = 0
        for _, groups in pairs(s.rec) do if groups[C.GROUP] then n = n + 1 end end
        return n
    end
    local before = count()
    C.reports()
    return before - count()
end

---------------------------------------------------------------------------
-- Detection (events)
---------------------------------------------------------------------------

local seenWelcoming = false
function C.checkAuras()
    -- Without the aura function nothing can be told (the spell and the button still work).
    if C.aurasLocked() or not fn(rawget(_G, "C_UnitAuras"), "GetPlayerAuraBySpellID") then return end
    local nearby = aura(D.AURAS.nearby) ~= nil
    local welcoming = aura(D.AURAS.welcoming) ~= nil
    if C.atFire and nearby then C.nearbySeen = true end
    if welcoming and not seenWelcoming then C.satDown()
    elseif C.atFire and C.nearbySeen and not nearby then C.nearbyGone() end
    seenWelcoming = welcoming
    C.changed()
end

-- GF-007-G: the tier of a spell that placed a campfire, or nil. The placing
-- spells of CampData (from another AddOn, not checked in the game), and what
-- C_Item.GetItemSpell says the kits cast (asked when a spell of mine succeeds
-- out of combat; kept once known). A recipe (making a kit) is never placing.
local kitSpells = {}
function C.placeTier(spellID)
    if type(spellID) ~= "number" or D.FIRE_TIER[spellID] then return nil end
    if D.PLACE_TIER[spellID] then return D.PLACE_TIER[spellID] end
    if kitSpells[spellID] then return kitSpells[spellID] end
    local ci = C_Item -- a plain read (not rawget): the way BankStock reads it
    local getItemSpell = (type(ci) == "table" and ci.GetItemSpell) or rawget(_G, "GetItemSpell")
    if type(getItemSpell) ~= "function" then return nil end
    for tier, f in ipairs(D.FIRES) do
        local _, id = try(getItemSpell, f.kit)
        if type(id) == "number" and not D.FIRE_TIER[id] then kitSpells[id] = tier end
    end
    return kitSpells[spellID]
end

function C.onSpell(unit, _, spellID)
    if unit ~= "player" or ns.inCombat() then return end
    local tier = C.placeTier(plain(spellID))
    if tier then C.placed("c", tier) end
end

-- A campfire tier's name: the game's (its recipe's spell name), else ours.
function C.tierName(tier)
    local f = D.FIRES[tier or 0]
    if not f then return nil end
    return spellName(f.recipe) or C.TIER_TEXT[tier]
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
-- The countdown: redrawn once a minute (sooner when a fire runs out first)
-- while the page or the map shows it
---------------------------------------------------------------------------

local ticking = false
function C.visible()
    local U, M = ns.CampUI, ns.CampMap
    return (U and U.isShown and U.isShown()) or (M and M.isShown and M.isShown()) or false
end
function C.nextTick()
    local now, soonest = C.now(), nil
    local m = C.mine()
    if m then soonest = m.endAt end
    for _, d in ipairs(C.reports()) do if not soonest or d.endAt < soonest then soonest = d.endAt end end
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
    local mine = "沒有"
    if m then
        mine = C.mapName(m.mapID or 0) .. "，" .. (m.placedAt and (C.leftText(m.endAt) or "") or "坐在營火旁")
    end
    return string.format("分享我的營火位置：%s%s｜在地圖上顯示會友營火：%s｜這次登入送出 %d 筆、收到 %d 筆、丟掉過期 %d 筆、撤回 %d 次｜我的營火：%s｜在營火旁：%s｜上次記到營火是靠：%s｜會友的營火現在 %d 個",
        C.shareOn() and "開" or "關", C.agreed() and "（已同意送出位置）" or "（還沒同意送出位置）",
        C.mapOn() and "開" or "關", st.sent, st.received, st.expired, st.withdrawn, mine, C.atFire and "是" or "否",
        C.lastHow and C.HOW_TEXT[C.lastHow] or "這次登入還沒有", #C.fires())
end

function C.resetSession()
    for k in pairs(C.stats) do C.stats[k] = 0 end
    expiredSeen, lastSeen, mapNames, sizes, ticking, confirming = {}, {}, {}, {}, false, false
    for a in pairs(pastEst) do pastEst[a] = nil end
    for k in pairs(kitSpells) do kitSpells[k] = nil end
    seenWelcoming = false
    C.lastHow, C.confirmShown, C.atFire, C.arrivedAt, C.nearbySeen = nil, false, false, nil, false
end
