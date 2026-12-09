-- Comm: in-game sharing between guild members who have the toolkit (D-011).
--
-- Each player broadcasts only THEIR OWN character on the GUILD channel. A
-- received message is about its sender, the name the game server puts in
-- CHAT_MSG_ADDON, and nobody else: messages carry no subject name, a message
-- that tries to name someone is dropped, and nothing received is ever sent on.
--
-- 16001 (docs/research/forever-api-16001.md): C_ChatInfo.RegisterAddonMessagePrefix,
-- C_ChatInfo.SendAddonMessage and CHAT_MSG_ADDON are verified in ForeverAPI;
-- the old globals are gone. Without C_ChatInfo the feature is simply off.
--
-- Wire format v1 (one addon message, at most 255 bytes):
--   "1~<msgID>~<part>~<parts>~<chunk>"
-- The chunks joined in order form the body: ";"-separated key=value pairs,
--   L=<level>  C=<classToken>  T=<capturedAt>
--   P=<id>,<rank>,<max>,<name>/<id>,<rank>,<max>,<name>/...
--   Z=<zone>  S=<subZone>          (whenever the client knows it, D-015)
-- Values are %XX-escaped for % ; = , / ~ | and control characters.
-- An unknown version is ignored; unknown keys are ignored.

local _, ns = ...
local str, keyName = ns.str, ns.keyName

local Comm = {}
ns.Comm = Comm

Comm.PREFIX = "GFTK"
Comm.VERSION = "1"
Comm.MAX_BYTES = 255
Comm.THROTTLE = 300 -- seconds between broadcasts of the same character
Comm.MAX_PARTS = 8
Comm.PART_TIMEOUT = 60
-- Keys that would name another character. A message with any of them is
-- dropped whole: data is only ever about the sender.
Comm.FORBIDDEN_KEYS = { N = true, U = true, G = true, R = true, W = true }

local registered = false
local lastSentAt, lastSig, pendingTimer = nil, nil, false
local partials = {} -- [sender .. "~" .. msgID] = { parts, total, at }
local msgCounter = 0

---------------------------------------------------------------------------
-- Encoding (pure; covered by offline tests)
---------------------------------------------------------------------------

local function esc(v)
    return (str(v):gsub("[%%;=,/~|%c]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function unesc(v)
    return (v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function Comm.encodeBody(d)
    local fields = {}
    local function add(k, v) if v ~= nil and v ~= "" then fields[#fields + 1] = k .. "=" .. v end end
    add("L", d.level and tostring(d.level))
    add("C", d.classToken and esc(d.classToken))
    add("T", d.capturedAt and tostring(d.capturedAt))
    local profs = {}
    for _, p in ipairs(d.professions or {}) do
        profs[#profs + 1] = table.concat({ tostring(p.skillLineID or ""), tostring(p.rank or ""),
            tostring(p.max or ""), esc(p.name) }, ",")
    end
    add("P", table.concat(profs, "/"))
    if type(d.location) == "table" then
        add("Z", esc(d.location.zone))
        add("S", d.location.subZone and esc(d.location.subZone))
    end
    return table.concat(fields, ";")
end

-- Returns the data table, or nil, reason.
function Comm.decodeBody(body)
    local d = { professions = {} }
    for field in str(body):gmatch("[^;]+") do
        local k, v = field:match("^(%w+)=(.*)$")
        if not k then return nil, "malformed" end
        if Comm.FORBIDDEN_KEYS[k] then return nil, "third-party" end
        if k == "L" then d.level = tonumber(v)
        elseif k == "C" then d.classToken = unesc(v)
        elseif k == "T" then d.capturedAt = tonumber(v)
        elseif k == "P" then
            for item in v:gmatch("[^/]+") do
                local id, rank, max, name = item:match("^(%d*),(%d*),(%d*),(.*)$")
                if id and name ~= "" then
                    d.professions[#d.professions + 1] = { name = unesc(name), skillLineID = tonumber(id),
                        rank = tonumber(rank), max = tonumber(max) }
                end
            end
        -- GF-FIX-A (review 中-3): no | escapes, control characters or huge names.
        elseif k == "Z" then d.zone = ns.cleanText(unesc(v), 64)
        elseif k == "S" then d.subZone = ns.cleanText(unesc(v), 64)
        end
    end
    if type(d.capturedAt) ~= "number" then return nil, "no-time" end
    if d.classToken and (#d.classToken > 16 or not d.classToken:match("^[A-Z]+$")) then d.classToken = nil end
    if d.zone and d.zone ~= "" then
        d.location = { zone = d.zone, subZone = (d.subZone ~= "" and d.subZone) or nil }
    end
    d.zone, d.subZone = nil, nil
    return d
end

-- Cut a body into chunks so that every full message fits MAX_BYTES, never
-- splitting a UTF-8 character.
function Comm.split(body, msgID)
    local room = Comm.MAX_BYTES - #string.format("%s~%s~%d~%d~", Comm.VERSION, msgID, Comm.MAX_PARTS, Comm.MAX_PARTS)
    local chunks, i = {}, 1
    while i <= #body do
        local j = math.min(#body, i + room - 1)
        while j < #body and j > i do
            local b = body:byte(j + 1)
            if b < 0x80 or b >= 0xC0 then break end -- next byte starts a character
            j = j - 1
        end
        chunks[#chunks + 1] = body:sub(i, j)
        i = j + 1
    end
    if #chunks == 0 then chunks[1] = "" end
    local out = {}
    for n, c in ipairs(chunks) do
        out[n] = string.format("%s~%s~%d~%d~%s", Comm.VERSION, msgID, n, #chunks, c)
    end
    return out
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

function Comm.available()
    return C_ChatInfo ~= nil and type(C_ChatInfo.SendAddonMessage) == "function"
end

function Comm.register()
    if registered or not (C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function") then
        return registered
    end
    registered = Comm.registerPrefix(Comm.PREFIX)
    return registered
end

-- GF-001-D15: every toolkit prefix registers through here, so 同步與診斷
-- can say whether the game accepted it. 16001 returns a
-- RegisterAddonMessagePrefixResult (0 = success, 1 = already registered);
-- older clients return true. Returns true when the prefix is usable.
Comm.prefixResults = {}
function Comm.registerPrefix(prefix)
    if not (C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function") then
        Comm.prefixResults[prefix] = "no-api"
        return false
    end
    local okCall, r = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    local good = okCall and (r == nil or r == true or r == 0 or r == 1)
    Comm.prefixResults[prefix] = good and "ok" or (okCall and tostring(r) or "error")
    return good and true or false
end

-- GF-001-D15: the game's answer to our last SendAddonMessage (any prefix).
-- 0 / true / nil (older clients) is success; Share and Ledger only treat the
-- throttle codes as failures, so another code shows up only here.
Comm.lastSend = nil -- { r = <raw result>, at = time, prefix = prefix }
function Comm.noteSend(prefix, r)
    Comm.lastSend = { r = r, at = ns.now(), prefix = prefix }
    return r
end

-- GF-001-D10: GuildForge found that on Forever AreOutgoingAddonChatMessagesRestricted()
-- answers true nearly all the time while messages still arrive, so 0.8.x may
-- never have sent anything. Only trust these checks inside instances (combat
-- is handled by the caller).
local function restricted()
    if ns.call(IsInInstance) ~= true then return false end
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local r = ns.call(C_ChatInfo.InChatMessagingLockdown)
        if r == true then return true end
    end
    if C_ChatInfo and type(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) == "function" then
        local r = ns.call(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted)
        if r == true then return true end
    end
    return false
end

-- What this character would broadcast (all professions, including cooking,
-- fishing and first aid). Location only while the player shares it.
function Comm.ownData()
    local p = ns.Sync.player()
    local profs = {}
    for i, prof in ipairs((ns.Data.ownProfessionsDetailed())) do
        profs[i] = { name = prof.name, skillLineID = prof.skillLineID, rank = prof.rank, max = prof.max }
    end
    return {
        level = p.level, classToken = p.classToken ~= "" and p.classToken or nil,
        capturedAt = ns.now(), professions = profs,
        -- D-019 (GF-FIX-A): not when the player turned location sharing off.
        location = ns.Sync.shareLocation() and ns.Data.location() or nil,
    }
end

-- Returns true, parts or false, reason. force skips the throttle.
function Comm.broadcast(force)
    if ns.guildState() ~= "guild" then return false, "other-guild" end
    if not Comm.available() then return false, "no-api" end
    if ns.inCombat() then Comm.queueBroadcast(); return false, "combat" end
    if restricted() then return false, "restricted" end
    local now = ns.now()
    if not force and lastSentAt and now - lastSentAt < Comm.THROTTLE then
        Comm.queueBroadcast(Comm.THROTTLE - (now - lastSentAt) + 1)
        return false, "throttled"
    end
    local data = Comm.ownData()
    -- Only re-send when level, class or professions changed (location alone
    -- does not trigger a broadcast; it rides along with the next one).
    local sig = Comm.encodeBody({ level = data.level, classToken = data.classToken,
        capturedAt = 0, professions = data.professions })
    if not force and sig == lastSig then return false, "unchanged" end
    Comm.register()
    msgCounter = msgCounter + 1
    local msgID = string.format("%x%x", math.floor(now) % 0x100000, msgCounter % 0x100)
    local parts = Comm.split(Comm.encodeBody(data), msgID)
    for _, m in ipairs(parts) do
        Comm.noteSend(Comm.PREFIX, ns.call(C_ChatInfo.SendAddonMessage, Comm.PREFIX, m, "GUILD"))
    end
    lastSentAt, lastSig = now, sig
    return true, #parts
end

-- One delayed broadcast (after the throttle window or after combat).
function Comm.queueBroadcast(delay)
    if pendingTimer then return end
    pendingTimer = true
    ns.after(delay or 5, function()
        pendingTimer = false
        Comm.broadcast(false)
    end)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local function realmNoSpace() return (ns.realm():gsub("%s", "")) end

-- GF-001-D15: a realm name compared without spaces, hyphens or apostrophes
-- (the form CHAT_MSG_ADDON senders carry), lower case.
local function realmKey(r) return (str(r):gsub("[%s%-']", ""):lower()) end
Comm.realmKey = realmKey

-- "Name-Realm" for a sender that may come without a realm.
-- GF-001-D24 (owner 0.16.30: 「伺服器 不明」, 「寄件人不在名冊 8」): with the
-- realm unknown a bare sender stays bare (it was 「名字 姓氏-」, which no
-- roster name and no "Name-Realm" split could match), and a trailing "-"
-- (callers adding "-" .. ns.realm() to a bare name) is dropped.
local function fullName(sender)
    sender = str(sender)
    if sender:sub(-1) == "-" then sender = sender:sub(1, -2) end
    if sender:find("-", 1, true) then return sender end
    local realm = realmNoSpace()
    if realm == "" then return sender end
    return sender .. "-" .. realm
end
Comm.fullName = fullName -- GF-035-A: the cross-guild author key is keyName(fullName(sender))

local rosterMember -- below

-- GF-001-D16 (owner 2026-11-29: probe 「認得是自己：否」 while the echo was
-- counted): on this realm every character has a two-part name. The roster
-- and CHAT_MSG_ADDON give 「名字 姓氏」, UnitName("player") only 「名字」, so
-- comparing names never found us. The roster member the sender is, by GUID,
-- decides first; then the names (UnitName and the full name, with or
-- without the space and the realm).
local function nameForms(n)
    n = str(n)
    if n == "" then return {} end
    return { n, (n:gsub("%s", "")) }
end
local function isSelf(sender)
    local guid = ns.selfGUID and ns.selfGUID() or nil
    local m = rosterMember(sender)
    if m and guid and m.guid then return m.guid == guid end
    local full = guid and ns.Data and ns.Data.fullName and ns.Data.fullName(guid) or nil
    local bare = keyName(str(sender))
    local bareShort = bare:match("^([^-]+)%-") or bare
    for _, n in ipairs(nameForms(full)) do
        if keyName(n) == bare or keyName(n) == bareShort then return true end
    end
    local own = str((ns.call(UnitName, "player")))
    if own == "" then return false end
    local s = keyName(fullName(sender))
    if s == keyName(fullName(own)) or s == keyName(own .. "-" .. ns.realm()) then return true end
    -- GF-001-D15: the same realm written without hyphens or apostrophes.
    local short, realm = fullName(sender):match("^([^-]+)-(.+)$")
    return short ~= nil and keyName(short) == keyName(own) and realmKey(realm) == realmKey(ns.realm())
end
Comm.isSelf = isSelf

-- The roster member the sender is, or nil (not in the target guild's roster).
-- Name -> member, rebuilt only when the roster snapshot changes (GF-001-D14:
-- a scan per message cost about 1.7 ms at 1,000 members).
local byNameFor, byName
rosterMember = function(sender)
    local snap = ns.Roster.current()
    if not snap then return nil end
    if byNameFor ~= snap then
        byName = {}
        for _, m in ipairs(snap.members) do
            local n = keyName(m.name)
            if byName[n] == nil then byName[n] = m end
            local compact = keyName((m.name:gsub("%s", "")))
            if byName[compact] == nil then byName[compact] = m end
        end
        byNameFor = snap
    end
    local full = fullName(sender)
    local m = byName[keyName(full)]
    if m then return m end
    -- GF-001-D15 (two players, 0.16.22): on this realm the roster gives
    -- same-realm names WITHOUT "-Realm" while CHAT_MSG_ADDON senders carry
    -- "Name-Realm" (realm without spaces), so every message from another
    -- player was dropped as not-in-roster. A sender of our own realm is the
    -- roster's bare name. Another realm never matches a bare name.
    local short, realm = full:match("^([^-]+)-(.+)$")
    if not short then return nil end
    local own = realmKey(ns.realm())
    if own ~= "" and realmKey(realm) ~= own then return nil end
    return byName[keyName(short)]
end

Comm.memberFor = rosterMember

local function peerTable()
    local db = ns.db
    if not db then return nil end
    if type(db.peers) ~= "table" then db.peers = {} end
    return db.peers
end

-- Latest data from a guild member, by roster name ("Name-Realm"), or nil.
function Comm.peerFor(name)
    local peers = peerTable()
    return peers and peers[keyName(name)] or nil
end

-- Since GF-001-D10 the records live in ns.Share (which rebuilds peers; the
-- site gets them as member.share at logout, GF-001-D14).
local function accept(sender, member, d)
    if d.capturedAt > ns.now() + 600 then return false, "future" end
    if d.level and (d.level < 1 or d.level > 200) then d.level = nil end
    local stored, why = ns.Share.fromV1(member, d)
    if not stored then return false, why end
    return true -- the roster page redraws through Share.onUpdate (coalesced)
end

-- Handle one CHAT_MSG_ADDON. Returns true when data was stored, else false, reason.
function Comm.onMessage(prefix, text, channel, sender)
    if prefix ~= Comm.PREFIX then return false, "prefix" end
    if channel ~= "GUILD" then return false, "channel" end
    -- GF-001-D15: /gftk probe share test messages are never data.
    if Comm.onProbe(text, sender) then return false, "probe" end
    if isSelf(sender) then return false, "self" end
    if ns.guildState() ~= "guild" then return false, "other-guild" end
    local version, msgID, part, total, chunk = str(text):match("^([^~]+)~([^~]+)~(%d+)~(%d+)~(.*)$")
    if not version then return false, "malformed" end
    if version ~= Comm.VERSION then return false, "version" end
    part, total = tonumber(part), tonumber(total)
    if total < 1 or total > Comm.MAX_PARTS or part < 1 or part > total then return false, "malformed" end
    local member = rosterMember(sender)
    if not member then return false, "not-in-roster" end
    local body = chunk
    if total > 1 then
        local key = keyName(fullName(sender)) .. "~" .. msgID
        local now = ns.now()
        for k, p in pairs(partials) do
            if now - p.at > Comm.PART_TIMEOUT then partials[k] = nil end
        end
        local p = partials[key] or { parts = {}, total = total, at = now }
        partials[key] = p
        p.parts[part] = chunk
        for i = 1, total do if not p.parts[i] then return false, "partial" end end
        partials[key] = nil
        body = table.concat(p.parts, "", 1, total)
    end
    local d, why = Comm.decodeBody(body)
    if not d then return false, why end
    return accept(sender, member, d)
end

---------------------------------------------------------------------------
-- GF-001-D15: what this session heard on the toolkit's prefixes, for
-- 同步與診斷 (counts only: no names or GUIDs are kept or shown), and
-- /gftk probe share (one test message, only when typed).
---------------------------------------------------------------------------

local function ourPrefix(prefix)
    prefix = str(prefix)
    return #prefix <= 5 and prefix:sub(1, 4) == "GFTK"
end
Comm.ourPrefix = ourPrefix

-- Result of onMessage -> the bucket shown in 同步與診斷.
local BUCKET = {
    ["not-in-roster"] = "roster", ["other-guild"] = "guild", version = "version",
    prefix = "other", channel = "other", malformed = "other", ["unknown-type"] = "other",
    ["unknown-author"] = "other", timeout = "other", ["third-party"] = "other",
    ["no-time"] = "other", invalid = "other", probe = "probe",
    xg = "xg", -- GF-035-A: the cross-guild layer (GFTKX), counted apart, never 「不在名冊」
}
Comm.RX_BUCKET = BUCKET

local rx
function Comm.resetRx()
    rx = { total = 0, self = 0, ok = 0, roster = 0, guild = 0, version = 0, other = 0, probe = 0, xg = 0, heard = {} }
    return rx
end
Comm.resetRx()
function Comm.rx() return rx end

-- Called for every CHAT_MSG_ADDON with the handler's result.
function Comm.noteRx(prefix, sender, result)
    if not ourPrefix(prefix) then return nil end
    rx.total = rx.total + 1
    if result == "self" or isSelf(sender) then rx.self = rx.self + 1; return "self" end
    local b = BUCKET[result] or "ok"
    rx[b] = rx[b] + 1
    if b ~= "roster" then
        local m = rosterMember(sender)
        if m then rx.heard[keyName(m.name)] = true end
    end
    return b
end

local SEND_NAMES = { [3] = "被節流", [8] = "頻道被節流" }
function Comm.sendResultText(r)
    if r == nil then return "沒有回傳" end
    if r == 0 or r == true then return "成功" end
    if r == false then return "失敗" end
    local name = SEND_NAMES[r]
    if not name and type(Enum) == "table" and type(Enum.SendAddonMessageResult) == "table" then
        for k, v in pairs(Enum.SendAddonMessageResult) do if v == r then name = tostring(k) end end
    end
    return string.format("失敗（%s%s）", name and (name .. "，") or "", "代碼 " .. tostring(r))
end

local STATE_TEXT = { guild = "在公會", loading = "載入中", none = "沒有公會" }

local function rosterCounts()
    local snap = ns.Roster and ns.Roster.current()
    if not snap then return 0, 0, 0, 0 end
    local n, withGuid, bare, online = 0, 0, 0, 0
    local onlineBy = {}
    for _, m in ipairs(snap.members) do
        n = n + 1
        if m.guid then withGuid = withGuid + 1 end
        if not str(m.name):find("-", 1, true) then bare = bare + 1 end
        if m.online then onlineBy[keyName(m.name)] = true end
    end
    for k in pairs(rx.heard) do if onlineBy[k] then online = online + 1 end end
    return n, withGuid, bare, online
end
Comm.rosterCounts = rosterCounts

function Comm.prefixText()
    local bad = {}
    local any = false
    for p, v in pairs(Comm.prefixResults) do
        any = true
        if v ~= "ok" then bad[#bad + 1] = p .. (v == "no-api" and " 沒有此功能" or (" 失敗 " .. v)) end
    end
    if not any then return "還沒註冊" end
    table.sort(bad)
    return #bad == 0 and "成功" or table.concat(bad, "、")
end

-- Two short lines for 同步與診斷 「遊戲內分享」.
function Comm.rxText()
    local n, withGuid, _, online = rosterCounts()
    local last = Comm.lastSend
    return string.format("收訊（這次登入）：工具箱訊息 %d 則，自己回音 %d｜已收下 %d、寄件人不在名冊 %d、自己不在公會 %d、版本不同 %d、其他 %d｜聽到的線上會友 %d 位",
        rx.total, rx.self, rx.ok + rx.probe, rx.roster, rx.guild, rx.version, rx.other, online)
        -- GF-035-A: only once something came on the cross-guild prefix.
        .. (rx.xg > 0 and string.format("｜跨公會 %d 則", rx.xg) or "")
        .. "\n" .. string.format("檢查：前綴註冊 %s｜最後送出 %s｜公會狀態 %s｜名冊 %d 人（有 GUID %d）",
        Comm.prefixText(), last and Comm.sendResultText(last.r) or "還沒送過",
        STATE_TEXT[(ns.guildState())] or "不明", n, withGuid)
        .. "\n" .. Comm.flowText()
        .. Comm.realmNote()
end

-- GF-001-D24: in plain words, when this character cannot read the realm name.
function Comm.realmNote()
    if ns.realm() ~= "" then return "" end
    return "\n伺服器名稱讀不到：會友的訊息改用名字（不看伺服器）對名冊"
        .. (rx.roster > 0 and string.format("｜仍有 %d 則寄件人不在名冊：名冊裡沒有這個名字（或名冊還沒更新）", rx.roster) or "")
end

-- GF-001-D16: did recipes and the 黑箱 stock really come over? One line, no
-- names: records taken this session by kind, our whispers and the server's
-- "No player named" answers, whispered data that reached us, records asked
-- again on the guild channel, and the other characters in the saved records
-- (and how many of them have recipes).
function Comm.others()
    local Share = ns.Share
    local s = Share and Share.store and Share.store()
    local me = Share and Share.selfAuthor and Share.selfAuthor()
    local others, withRecipes = 0, 0
    for a, groups in pairs(s and s.rec or {}) do
        if a ~= me then
            others = others + 1
            for g in pairs(groups) do
                if type(g) == "string" and g:match("^R%d+$") then withRecipes = withRecipes + 1; break end
            end
        end
    end
    return others, withRecipes
end

-- My own 黑箱 stock records (KS*) in the saved records.
function Comm.ownStock()
    local Share = ns.Share
    local me = Share and Share.selfAuthor and Share.selfAuthor()
    local s = Share and Share.store and Share.store()
    local n = 0
    for g in pairs(me and s and s.rec[me] or {}) do if type(g) == "string" and g:sub(1, 2) == "KS" then n = n + 1 end end
    return n
end

function Comm.flowText()
    local st = ns.Share and ns.Share.stats or {}
    local others, withRecipes = Comm.others()
    local off = ns.Share and ns.Share.whisperOff and ns.Share.whisperOff()
    return string.format(ns.Themes.tr("收下的紀錄（這次登入）：配方 %d、其他 %d｜黑箱庫存 送出 %d 筆／收下 %d 筆（我保管的 %d 筆）｜密語送出 %d 則（找不到玩家 %d）、收到密語資料 %d 則、沒收到改問公會 %d 筆%s｜存檔裡別的角色 %d 位（有配方 %d 位）"),
        st.inRecipe or 0, st.inOther or 0, st.outStock or 0, st.inStock or 0, Comm.ownStock(),
        st.whispered or 0, st.notFound or 0,
        st.whisperIn or 0, st.reasked or 0, off and "（已改走公會頻道）" or "", others, withRecipes)
end

-- How a sender string is written, without the name itself.
function Comm.senderShape(sender)
    sender = str(sender)
    local short, realm = sender:match("^([^-]+)-(.+)$")
    -- GF-001-D16: whether the server writes 「名字 姓氏」 with the space.
    if not short then return "只有名字（沒有伺服器）" .. (sender:find("%s") and "｜名字含空白" or "") end
    local yes = function(v) return v and "是" or "否" end
    return string.format("名字-伺服器｜伺服器含空白：%s｜伺服器和本角色相同：%s",
        yes(realm:find("%s") ~= nil), yes(realmKey(realm) == realmKey(ns.realm())))
end

Comm.PROBE_WAIT = 5
local probe -- { token, at, r, heardAt, sender }
function Comm.probeState() return probe end

-- A probe message (ours or someone else's): never data.
function Comm.onProbe(text, sender)
    local token = str(text):match("^probe~(%w+)$")
    if not token then return false end
    if probe and token == probe.token and not probe.heardAt then
        probe.heardAt, probe.sender = ns.now(), str(sender)
    end
    return true
end

function Comm.probeLines()
    local p = probe
    if not p then return { "還沒測試過" } end
    local out = {}
    out[#out + 1] = "送出測試訊息：" .. Comm.sendResultText(p.r)
    out[#out + 1] = "自己的回音：" .. (p.heardAt and "有聽到" or string.format("沒聽到（等了 %d 秒）", Comm.PROBE_WAIT))
    if p.heardAt then
        out[#out + 1] = "寄件人格式：" .. Comm.senderShape(p.sender)
        out[#out + 1] = "這個寄件人對得到名冊：" .. (rosterMember(p.sender) and "是" or "否")
            .. "｜認得是自己：" .. (isSelf(p.sender) and "是" or "否")
    end
    local n, withGuid, bare = rosterCounts()
    out[#out + 1] = string.format("名冊 %d 人：名字不含伺服器 %d 人、有 GUID %d 人", n, bare, withGuid)
    for line in Comm.rxText():gmatch("[^\n]+") do out[#out + 1] = line end
    return out
end

-- /gftk probe share: one GUILD message now, the report a few seconds later.
function Comm.probeShare()
    if probe and not probe.done then ns.say("分享測試：上一次還在等回音，請稍候。"); return false end
    if not Comm.available() then ns.say("分享測試：這個客戶端沒有 C_ChatInfo.SendAddonMessage。"); return false end
    if ns.guildState() ~= "guild" then ns.say("分享測試：這個角色沒有加入公會，不送。"); return false end
    Comm.register()
    msgCounter = msgCounter + 1
    local token = string.format("%x%x", math.floor(ns.now()) % 0x100000, msgCounter % 0x100)
    probe = { token = token, at = ns.now() }
    probe.r = Comm.noteSend(Comm.PREFIX, ns.call(C_ChatInfo.SendAddonMessage, Comm.PREFIX, "probe~" .. token, "GUILD"))
    ns.say(string.format("分享測試：已送出一則測試訊息，%d 秒後回報。", Comm.PROBE_WAIT))
    ns.after(Comm.PROBE_WAIT, function()
        probe.done = true
        local lines = Comm.probeLines()
        for _, l in ipairs(lines) do ns.say("分享測試｜" .. l) end
        if ns.Probe and ns.Probe.showCopy then pcall(ns.Probe.showCopy, "分享測試（/gftk probe share）\n" .. table.concat(lines, "\n")) end
    end)
    return true
end
