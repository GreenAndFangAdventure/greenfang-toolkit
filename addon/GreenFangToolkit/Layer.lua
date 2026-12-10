-- Layer (GF-038-A, D-032 points 16, 17, 20, 21; research
-- docs/research/GF-033-A_layering.md): which layer (位面) other players are
-- on, said only when it is known. Not verified in game.
--
-- What the game still tells an AddOn (GF-033-A §1, §8a, §9b): since
-- 2026-11-20 the layer number in NPC GUIDs is scrambled, the realm calls
-- are empty. Left:
--   * I can see a player (nameplate, mouseover, target, a party member the
--     game calls visible): that player is on my layer. Seen counts for
--     L.SEEN_FOR seconds; joining or leaving a group and loading screens
--     forget it (a layer may change then).
--   * A party or raid member: UnitPhaseReason says Sharding (遊戲說在別的
--     位面) → 不同位面 (point 20: only then); visible and no phase reason →
--     同位面.
--   * Two members press 位面探測 within L.WINDOW (point 17): each sends a
--     GFTKS record "LY" (local, never uploaded; older versions drop the
--     unknown group) with the press time, the map, the members he sees and a
--     few NPC GUIDs. Same layer when one sees the other, or the same NPC
--     carries the same GUID for both (the old zoneUID way, kept because it
--     costs nothing; scrambled GUIDs never match, so a mismatch says
--     nothing).
-- Everything else is 位面不明 (point 21). The campfires get only the tag
-- 同位面 (point 16): a fire whose placer I can see (or a probe said so);
-- nothing on any other fire.
--
-- Switch: settings.modules.camp.layer = false turns it off (nil, the
-- default: on). Off: no tag, no button, nothing read or sent; the camp page
-- shows only the switch itself more than 0.16.55.
--
-- Not done here (D-032 points 18, 19: help to change layer): see
-- docs/research/GF-038-A_notes.md.
--
-- "LY" value (base 36 numbers, "." separated):
--   <pressedAt>.<mapID>.<seen>.<npcs>
--   seen: author ids (GUID without "Player-") of members I see, "," separated, at most L.MAX_SEEN
--   npcs: "<npcID>:<spawnUID>:<zoneUID>" (as in the GUID), "," separated, at most L.MAX_NPCS
-- Refused on receipt (and dropped from the store when read) once older than
-- L.KEEP; a press time over Share.FUTURE ahead is refused too.

local _, ns = ...
local str = ns.str

local L = {}
ns.Layer = L

L.GROUP = "LY"
L.SEEN_FOR = 300     -- a player seen this long ago still counts as on my layer
L.WINDOW = 120       -- two presses this close are one probe
L.KEEP = 600         -- a probe record is kept (and its result shown) this long
L.MAX_SEEN = 8
L.MAX_NPCS = 4
L.MAX_TRACK = 300    -- players remembered as seen at most
L.NAMEPLATES = 40
L.SHARDING = 1       -- Enum.PhaseReason.Sharding (UnitDocumentation, forever branch)

L.SWITCH_LABEL = "顯示位面"
L.PROBE_LABEL = "位面探測"
L.SAME, L.DIFF, L.UNKNOWN = "同位面", "不同位面", "位面不明"
L.TEXT = { same = L.SAME, diff = L.DIFF, unknown = L.UNKNOWN }
L.WHY = {
    iSee = "你看得到他",
    heSees = "他看得到你",
    npc = "同一隻 NPC 的代號一樣",
    groupSee = "同隊，遊戲看得到他",
    groupDiff = "同隊，遊戲說他在別的位面",
    otherMap = "你們不在同一張地圖",
    npcDiffer = "NPC 代號不一樣（遊戲 11 月起會打亂代號，不能當作不同位面）",
    nothing = "沒看到對方，也沒有同一隻 NPC 可比",
}
L.WAITING = "等會友也按"
L.NOBODY = "沒有會友也按"
L.PROBE_TIP = {
    "兩位會友各按一次（2 分鐘內），看你們在不在同一個位面。",
    "站近一點、互相點對方，或兩人都點同一隻 NPC 再按，比較準。",
    "只送給公會，結果只在自己的畫面；看不出來就寫「位面不明」。",
}
L.SAME_TIP = "同位面（%s）"

L.stats = { sent = 0, received = 0 }

local function fn(t, k) return type(t) == "table" and type(t[k]) == "function" end
local function plain(v) if ns.isSecret(v) then return nil end return v end
local function try(f, ...)
    if type(f) ~= "function" then return nil end
    local res = { pcall(f, ...) }
    if not res[1] then return nil end
    for i = 2, table.maxn(res) do res[i] = plain(res[i]) end
    return unpack(res, 2, table.maxn(res))
end
local function now() return ns.Share.serverNow() end
local b36 = function(n) return ns.Share.b36(n) end
local unb36 = function(s) return ns.Share.unb36(s) end

---------------------------------------------------------------------------
-- Switch
---------------------------------------------------------------------------

local function settings() return ns.Framework.moduleSettings("camp") end
function L.on() return settings().layer ~= false end
function L.setOn(on)
    if on then settings().layer = nil else settings().layer = false end
    if not on then L.forget() end
    L.changed()
end

---------------------------------------------------------------------------
-- Who I see
---------------------------------------------------------------------------

local seen = {}      -- [player GUID] = { at = server time, full = "name-realm" }
local seenCount = 0
local samples = {}   -- NPC GUIDs read this session: { { npc, spawn, zone, map, at } }, newest last
L.epoch = 0          -- server time of the last group change or loading screen

function L.forget()
    seen, seenCount, samples = {}, 0, {}
    L.probe = nil
    L.epoch = now()
end

-- Is the unit's identity readable (not secret)?
local function identityOK(unit)
    local cs = rawget(_G, "C_Secrets")
    if fn(cs, "ShouldUnitIdentityBeSecret") and try(cs.ShouldUnitIdentityBeSecret, unit) == true then return false end
    return true
end

-- The parts of a creature GUID: npcID, spawnUID, zoneUID (nil for anything else).
function L.npcParts(guid)
    if type(guid) ~= "string" then return nil end
    local kind, _, _, _, zone, npc, spawn = guid:match("^(%a+)%-(%w+)%-(%w+)%-(%w+)%-(%w+)%-(%w+)%-(%w+)$")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return npc, spawn, zone
end

local function phaseReason(unit)
    if type(rawget(_G, "UnitPhaseReason")) ~= "function" then return nil end
    return try(UnitPhaseReason, unit)
end
local function visible(unit)
    if type(rawget(_G, "UnitIsVisible")) ~= "function" then return nil end
    return try(UnitIsVisible, unit) == true
end

-- Note one unit: a player I can see, or an NPC's GUID (kept for the probe).
function L.noteUnit(unit)
    if not L.on() or not identityOK(unit) then return false end
    local guid = try(UnitGUID, unit)
    if type(guid) ~= "string" or guid == ns.selfGUID() then return false end
    if guid:match("^Player%-") then
        -- Hovering or targeting a party frame gives a unit far away: only one the game shows counts.
        if visible(unit) ~= true or phaseReason(unit) ~= nil then return false end
        local name, realm = try(UnitName, unit)
        local full = type(name) == "string" and name ~= "" and ((type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name) or nil
        if not seen[guid] then
            seenCount = seenCount + 1
            if seenCount > L.MAX_TRACK then L.prune() end
        end
        seen[guid] = { at = now(), full = full or (seen[guid] and seen[guid].full) }
        return true
    end
    local npc, spawn, zone = L.npcParts(guid)
    if not npc then return false end
    for i, s in ipairs(samples) do
        if s.npc == npc and s.spawn == spawn then table.remove(samples, i); break end
    end
    local cm = rawget(_G, "C_Map")
    local map = fn(cm, "GetBestMapForUnit") and try(cm.GetBestMapForUnit, "player") or nil
    samples[#samples + 1] = { npc = npc, spawn = spawn, zone = zone, map = map, at = now() }
    while #samples > 20 do table.remove(samples, 1) end
    return true
end

function L.prune()
    local t = now()
    local n = 0
    for g, e in pairs(seen) do
        if t - e.at > L.SEEN_FOR then seen[g] = nil else n = n + 1 end
    end
    seenCount = n
end

-- The group's units ("party1".., "raid1"..).
function L.groupUnits()
    local out = {}
    local raid = ns.call(IsInRaid) == true
    local n = ns.num((ns.call(GetNumGroupMembers))) or 0
    for i = 1, math.min(n, 40) do out[#out + 1] = (raid and "raid" or "party") .. i end
    return out
end

-- Read everything I can see now: target, mouseover, nameplates, the group.
local lastScan = nil
function L.scan(force)
    if not L.on() or ns.inCombat() then return false end
    local t = ns.now()
    if not force and lastScan and t - lastScan < 2 then return false end
    lastScan = t
    local units = { "target", "mouseover" }
    for i = 1, L.NAMEPLATES do units[#units + 1] = "nameplate" .. i end
    for _, u in ipairs(L.groupUnits()) do units[#units + 1] = u end
    for _, u in ipairs(units) do pcall(L.noteUnit, u) end
    return true
end

local function seenRecently(guid)
    local e = seen[guid]
    return e ~= nil and now() - e.at <= L.SEEN_FOR
end
L.seenRecently = seenRecently

-- The group unit of a GUID, or nil.
local function unitOfGuid(guid)
    for _, u in ipairs(L.groupUnits()) do
        if try(UnitGUID, u) == guid then return u end
    end
    return nil
end

-- What the game says about a group member: "same", "diff" or "unknown", and why.
function L.unitStatus(unit)
    local pr = phaseReason(unit)
    if pr == L.SHARDING then return "diff", L.WHY.groupDiff end
    if pr == nil and visible(unit) == true then return "same", L.WHY.groupSee end
    return "unknown", nil
end

-- The status of a player by GUID: the group first (the game's word), then
-- whether I saw him, then a probe. "same" / "diff" / "unknown", and why.
function L.guidStatus(guid)
    if not L.on() or type(guid) ~= "string" then return "unknown" end
    local unit = unitOfGuid(guid)
    if unit then
        local st, why = L.unitStatus(unit)
        if st ~= "unknown" then return st, why end
    end
    if seenRecently(guid) then return "same", L.WHY.iSee end
    local a = ns.Share.authorOf(guid)
    local r = a and L.probe and L.probe.results and L.probe.results[a]
    if r and r.status == "same" then return "same", r.why end
    return "unknown"
end

-- The same for a cross-guild author key (CrossGuild keyOf).
function L.keyStatus(key)
    local XG = ns.CrossGuild
    if not (L.on() and XG and XG.keyOf and type(key) == "string") then return "unknown" end
    if XG.keyForUnit then
        for _, u in ipairs(L.groupUnits()) do
            local okCall, k = pcall(XG.keyForUnit, u)
            if okCall and k == key then
                local st, why = L.unitStatus(u)
                if st ~= "unknown" then return st, why end
            end
        end
    end
    local t = now()
    for _, e in pairs(seen) do
        if e.full and t - e.at <= L.SEEN_FOR then
            local okCall, k = pcall(XG.keyOf, e.full)
            if okCall and k == key then return "same", L.WHY.iSee end
        end
    end
    return "unknown"
end

---------------------------------------------------------------------------
-- Campfires (point 16): only 同位面
---------------------------------------------------------------------------

-- Is any placer of the fire on my layer? Returns the placer's name and why, or nil.
function L.fireSame(f)
    if not (L.on() and type(f) == "table" and type(f.authors) == "table") then return nil end
    L.scan()
    local XGID = ns.Camp.XG_ID
    local list = {}
    for a in pairs(f.authors) do list[#list + 1] = a end
    table.sort(list)
    for _, a in ipairs(list) do
        local st, why
        if a:sub(1, #XGID) == XGID then st, why = L.keyStatus(a:sub(#XGID + 1))
        else st, why = L.guidStatus(ns.Share.guidOf(a)) end
        if st == "same" then
            local m = a:sub(1, #XGID) ~= XGID and ns.Share.memberFor(a)
            return m and ns.shortName(m.name) or nil, why
        end
    end
    return nil
end

-- The words under the pin / in the row's time cell: "7 分" → "7 分｜同位面".
function L.fireCell(f, text)
    if text and select(2, L.fireSame(f)) ~= nil then return text .. "｜" .. L.SAME end
    return text
end

-- A line under a fire's tooltip when it is on my layer; nothing otherwise.
function L.fireTip(f)
    if not GameTooltip then return false end
    local name, why = L.fireSame(f)
    if not why then return false end
    local c = ns.COLOR and ns.COLOR.good or { 0.3, 1, 0.3 }
    GameTooltip:AddLine(string.format(L.SAME_TIP, why .. (name and ("：" .. name) or "")), c[1], c[2], c[3], true)
    return true
end

---------------------------------------------------------------------------
-- The probe (point 17)
---------------------------------------------------------------------------

L.probe = nil -- { at, mapID, results = { [author] = { status, why, name, at } } }

function L.encode(d)
    if type(d) ~= "table" or type(d.at) ~= "number" or type(d.mapID) ~= "number" then return nil end
    local s, n = {}, {}
    for _, a in ipairs(d.seen or {}) do
        if type(a) == "string" and a:match("^[%w%-]+$") and #s < L.MAX_SEEN then s[#s + 1] = a end
    end
    for _, x in ipairs(d.npcs or {}) do
        if type(x) == "table" and #n < L.MAX_NPCS and tostring(x.npc):match("^%w+$")
            and tostring(x.spawn):match("^%w+$") and tostring(x.zone):match("^%w+$") then
            n[#n + 1] = x.npc .. ":" .. x.spawn .. ":" .. x.zone
        end
    end
    return table.concat({ b36(math.floor(d.at)), b36(d.mapID), table.concat(s, ","), table.concat(n, ",") }, ".")
end

function L.decode(v)
    if type(v) ~= "string" or #v > 240 then return nil end
    local p, m, s, n = v:match("^(%w+)%.(%w+)%.([%w,%-]*)%.([%w,:]*)$")
    if not p then return nil end
    local d = { at = unb36(p), mapID = unb36(m), seen = {}, npcs = {} }
    if not (d.at and d.mapID and d.mapID > 0 and d.mapID < 100000) then return nil end
    local t = now()
    if d.at < ns.Share.EPOCH or d.at > t + (ns.Share.FUTURE or 120) or t - d.at > L.KEEP then return nil end
    for a in s:gmatch("[^,]+") do if #d.seen < L.MAX_SEEN then d.seen[#d.seen + 1] = a end end
    for x in n:gmatch("[^,]+") do
        local npc, spawn, zone = x:match("^(%w+):(%w+):(%w+)$")
        if npc and #d.npcs < L.MAX_NPCS then d.npcs[#d.npcs + 1] = { npc = npc, spawn = spawn, zone = zone } end
    end
    return d
end

ns.Share.registerGroup({
    name = "LAYER",
    ["local"] = true,
    match = function(g) return g == L.GROUP end,
    encode = function(_, d) return L.encode(d) end,
    decode = function(_, v) return L.decode(v) end,
})

-- My NPC samples for the probe: this map's, newest first.
local function mySamples(mapID)
    local out = {}
    local t = now()
    for i = #samples, 1, -1 do
        local s = samples[i]
        if (s.map == nil or s.map == mapID) and t - s.at <= L.KEEP and #out < L.MAX_NPCS then out[#out + 1] = s end
    end
    return out
end

-- The members I see now (author ids), for the probe.
local function seenMembers()
    local out = {}
    local t = now()
    local list = {}
    for g, e in pairs(seen) do if t - e.at <= L.SEEN_FOR then list[#list + 1] = g end end
    table.sort(list)
    for _, g in ipairs(list) do
        local a = ns.Share.authorOf(g)
        if a and ns.Share.memberFor(a) and #out < L.MAX_SEEN then out[#out + 1] = a end
    end
    return out
end

-- One pair: what my press and his record say. status, why.
function L.compare(a, d)
    local guid = ns.Share.guidOf(a)
    local unit = unitOfGuid(guid)
    if unit then
        local st, why = L.unitStatus(unit)
        if st == "diff" then return "diff", why end
        if st == "same" then return "same", why end
    end
    if seenRecently(guid) then return "same", L.WHY.iSee end
    local me = ns.Share.selfAuthor()
    for _, s in ipairs(d.seen or {}) do if s == me then return "same", L.WHY.heSees end end
    local mine = L.probe and L.probe.npcs or {}
    local compared = false
    for _, x in ipairs(d.npcs or {}) do
        for _, y in ipairs(mine) do
            if x.npc == y.npc and x.spawn == y.spawn then
                if x.zone == y.zone then return "same", L.WHY.npc end
                compared = true
            end
        end
    end
    if L.probe and L.probe.mapID ~= d.mapID then return "unknown", L.WHY.otherMap end
    return "unknown", compared and L.WHY.npcDiffer or L.WHY.nothing
end

-- Results for every member whose press is within L.WINDOW of mine.
function L.match()
    local P = L.probe
    if not P then return 0 end
    local s = ns.Share.store()
    if not s then return 0 end
    local me = ns.Share.selfAuthor()
    local n = 0
    local gone = {}
    for a, groups in pairs(s.rec) do
        local r = groups[L.GROUP]
        if r and a ~= me then
            local d = L.decode(r.v)
            if not d then gone[#gone + 1] = a
            elseif math.abs(d.at - P.at) <= L.WINDOW then
                local st, why = L.compare(a, d)
                local m = ns.Share.memberFor(a)
                P.results[a] = { status = st, why = why, name = m and ns.shortName(m.name) or "公會成員", at = now() }
                n = n + 1
            end
        end
    end
    for _, a in ipairs(gone) do ns.Share.dropRecord(a, L.GROUP) end
    return n
end

-- 位面探測 pressed.
function L.press()
    if not L.on() then return false, "off" end
    if ns.inCombat() then return false, "combat" end
    local Share = ns.Share
    local a, s = Share.selfAuthor(), Share.store()
    if not (a and s) then return false, "noguild" end
    L.scan(true)
    local cm = rawget(_G, "C_Map")
    local mapID = fn(cm, "GetBestMapForUnit") and try(cm.GetBestMapForUnit, "player") or nil
    if type(mapID) ~= "number" then return false, "nomap" end
    local t = now()
    L.probe = { at = t, mapID = mapID, npcs = mySamples(mapID), results = {} }
    local v = L.encode({ at = t, mapID = mapID, seen = seenMembers(), npcs = L.probe.npcs })
    if not v then return false, "encode" end
    local before = Share.get(a, L.GROUP)
    local rt = t
    if before and before.t >= rt then rt = before.t + 1 end
    local r = Share.offer(a, L.GROUP, rt, Share.hash(v), v, true, a)
    if r ~= "new" and r ~= "confirm" then return false, r end
    if Share.sendRecord(a, L.GROUP, true) then L.stats.sent = L.stats.sent + 1 end
    L.match()
    L.changed()
    return true
end

-- The probe's line on the camp page (about 140 px on the top row: kept
-- short, cut with "…"; the button's tooltip has the names, results and why).
function L.statusText()
    if not L.on() then return "" end
    local P = L.probe
    if P and now() - P.at <= L.KEEP then
        local parts, list = {}, {}
        for a in pairs(P.results) do list[#list + 1] = a end
        table.sort(list)
        for _, a in ipairs(list) do
            local r = P.results[a]
            parts[#parts + 1] = r.name .. " " .. L.TEXT[r.status]
        end
        if #parts == 0 then return now() - P.at <= L.WINDOW and L.WAITING or L.NOBODY end
        return table.concat(parts, "、") -- short: the button's tooltip has the whole of it
    end
    local mates = L.groupLines()
    if #mates > 0 then return "隊友：" .. table.concat(mates, "、") end
    return ""
end

-- Point 20, 21: every group member, "名字 同位面／不同位面／位面不明".
function L.groupLines()
    local out = {}
    if not L.on() then return out end
    for _, u in ipairs(L.groupUnits()) do
        local guid = try(UnitGUID, u)
        if type(guid) == "string" and guid ~= ns.selfGUID() then
            local st = L.unitStatus(u)
            if st == "unknown" and seenRecently(guid) then st = "same" end
            local name = try(UnitName, u)
            out[#out + 1] = str(name ~= nil and name or "隊友") .. " " .. L.TEXT[st]
        end
    end
    return out
end

-- The details (the button's tooltip): the results with why, the group.
function L.detailLines()
    local out = {}
    local P = L.probe
    if P and now() - P.at <= L.KEEP then
        local list = {}
        for a in pairs(P.results) do list[#list + 1] = a end
        table.sort(list)
        for _, a in ipairs(list) do
            local r = P.results[a]
            out[#out + 1] = r.name .. "：" .. L.TEXT[r.status] .. (r.why and ("（" .. r.why .. "）") or "")
        end
    end
    for _, line in ipairs(L.groupLines()) do out[#out + 1] = "隊友 " .. line end
    return out
end

function L.diag()
    if not L.on() then return "" end
    local n = 0
    local t = now()
    for _, e in pairs(seen) do if t - e.at <= L.SEEN_FOR then n = n + 1 end end
    return string.format("｜位面：探測送出 %d 次、收到 %d 筆｜5 分鐘內看得到的玩家 %d 位", L.stats.sent, L.stats.received, n)
end

---------------------------------------------------------------------------
-- The camp page: the switch, 位面探測, its line (top row, after the
-- existing switches; nothing else moves). CampUI calls L.build and L.refreshUI.
---------------------------------------------------------------------------

local w = {}
L.widgets = w

function L.build(p, x, y)
    w.switch = ns.checkBox(p, L.SWITCH_LABEL, x, y - 1, function(on) L.setOn(on) end)
    local bx = x + 28 + ns.labelWidth(L.SWITCH_LABEL) + 24
    w.button = ns.OrdersUI.textButton(p, L.PROBE_LABEL, function() L.press(); L.refreshUI() end)
    w.button:SetPoint("TOPLEFT", p, "TOPLEFT", bx, y)
    w.button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        for _, line in ipairs(L.PROBE_TIP) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        local d = L.detailLines()
        if #d > 0 then GameTooltip:AddLine(" ") end
        for _, line in ipairs(d) do GameTooltip:AddLine(line, 1, 0.82, 0, true) end
        GameTooltip:Show()
    end)
    w.button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local sx = bx + (w.button.gfWidth or 96) + 12
    local pw = (ns.Framework and ns.Framework.PANEL_WIDTH) or 1100
    w.status = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    w.status:SetPoint("TOPLEFT", p, "TOPLEFT", sx, y - 7)
    w.status:SetWidth(math.max(60, pw - 16 - sx))
    w.status:SetJustifyH("LEFT")
    return w
end

function L.refreshUI()
    if not w.switch then return end
    local on = L.on()
    w.switch.set(on)
    if on then
        L.scan()
        w.button:Show()
        w.status:SetText(L.statusText())
        w.status:Show()
    else
        w.button:Hide()
        w.status:SetText("")
        w.status:Hide()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

function L.changed()
    if ns.Camp and ns.Camp.changed then ns.Camp.changed() end
end

L.EVENTS = { "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED",
    "GROUP_JOINED", "GROUP_LEFT", "PLAYER_ENTERING_WORLD", "UNIT_PHASE", "GROUP_ROSTER_UPDATE" }
do
    local f = CreateFrame("Frame")
    L.eventFrame = f
    for _, e in ipairs(L.EVENTS) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, unit)
        if not L.on() then return end
        if event == "GROUP_JOINED" or event == "GROUP_LEFT" or event == "PLAYER_ENTERING_WORLD" then
            -- The layer may change now: what I saw before no longer says anything.
            L.forget()
            L.changed()
        elseif event == "UNIT_PHASE" or event == "GROUP_ROSTER_UPDATE" then
            ns.coalesce("layer-group", 1, function() L.changed() end)
        elseif not ns.inCombat() then
            if event == "NAME_PLATE_UNIT_ADDED" then pcall(L.noteUnit, unit)
            elseif event == "UPDATE_MOUSEOVER_UNIT" then pcall(L.noteUnit, "mouseover")
            elseif event == "PLAYER_TARGET_CHANGED" then pcall(L.noteUnit, "target") end
        end
    end)
end

-- Another member's probe: count it and, while mine is open, compare.
local lastT = {}
ns.Share.onUpdate(function(a)
    if a == ns.Share.selfAuthor() then return end
    local r = ns.Share.get(a, L.GROUP)
    if not r or lastT[a] == r.t then return end
    lastT[a] = r.t
    L.stats.received = L.stats.received + 1
    if L.on() and L.probe and now() - L.probe.at <= L.KEEP then
        L.match()
        ns.coalesce("layer-probe", 1, function() L.changed() end)
    end
end)

function L.resetSession()
    L.forget()
    L.epoch = 0
    lastScan, lastT = nil, {}
    for k in pairs(L.stats) do L.stats[k] = 0 end
end
