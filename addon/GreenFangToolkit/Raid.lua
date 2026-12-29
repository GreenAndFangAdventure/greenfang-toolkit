-- Raid (GF-028-B; research docs/research/GF-028-A_raid-management.md §11):
-- 團本冒險業務, phase 1A. The raid destinations are lines of AdventureData
-- (category "raid"); a raid ticket is an ordinary adventure ticket. This file:
--   * Raid.roster(v)   the leader's roster screen (RaidUI.lua): 坦／補／輸出
--                      columns with class colours, the bench (候補), counts
--   * Raid.invite*     one-click invite + convert to raid (§10.5 point 5:
--                      「名-姓」 names, convert once the first person joined,
--                      only invites the system line confirmed count). Behind a
--                      setting that stays OFF until the in-game probe P3 passes
--   * Raid.chatLocked  the in-combat message queue (§6.1 P1-7 with the §11.3 P2
--                      fallback): Share.canSend says no between ENCOUNTER_START
--                      and ENCOUNTER_END, or while the client's chat lockdown is
--                      on inside an instance; queued messages go afterwards
-- Undo (§11.4): a game invitation cannot be taken back (it expires; the game's
-- own menu can remove a person); a raid cannot turn back into a party (disband
-- and regroup with 5 or fewer). Both are said before the first press. The queue
-- only delays sending.
-- Nothing here needs GF Sync or the website (only the owner has GF Sync).

local _, ns = ...

local Raid = {}
ns.Raid = Raid

local function A() return ns.Adventure end
local function Data() return ns.AdventureData end
local function str(v) return ns.str(v) end

Raid.ROLES = { "t", "h", "d" }
Raid.ROLE_NAME = { t = "坦", h = "補", d = "輸出" }
-- The class words of the game (short) for the class count line.
Raid.CLASS_SHORT = { WARRIOR = "戰", PALADIN = "騎", HUNTER = "獵", ROGUE = "盜", PRIEST = "牧", SHAMAN = "薩",
    MAGE = "法", WARLOCK = "術", DRUID = "德" }
Raid.CLASS_ORDER = { "WARRIOR", "PALADIN", "DRUID", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "HUNTER", "ROGUE" }

function Raid.isRaid(v)
    return type(v) == "table" and v.dungeon ~= nil and Data().category(v.dungeon) == "raid"
end

-- The feature's name: 「團本」 + the 冒險業務 entry name (F.NAMES; no theme
-- hardcoded here).
function Raid.featureName()
    local F = ns.Framework
    local entry = F and F.NAMES and F.NAMES.entry and F.NAMES.entry.adventure or "冒險業務"
    return Data().CATEGORY_NAME.raid .. entry
end

---------------------------------------------------------------------------
-- #3 the roster
---------------------------------------------------------------------------

function Raid.person(a)
    local mm = A().member(a)
    return { a = a, name = mm and ns.shortName(mm.name) or "?", full = mm and mm.name or nil,
        class = mm and str(mm.classToken) or "", level = mm and mm.level or nil,
        online = A().isOnline(a) and true or false }
end

-- { cols = { t = {...}, h, d }, need, have, bench, pending, classes = { { token, n } }, total, leader }
-- The leader takes a column when they took a seat (v.leaderRole), else stands apart.
function Raid.roster(v)
    local out = { cols = { t = {}, h = {}, d = {} }, need = {}, have = { t = 0, h = 0, d = 0 }, bench = {}, pending = {},
        classes = {}, total = 0 }
    local roles = v.roles or {}
    for _, r in ipairs(Raid.ROLES) do out.need[r] = roles[r] or 0 end
    local count = {}
    local function add(p, role)
        role = out.cols[role] and role or "d"
        p.role = role
        local col = out.cols[role]
        col[#col + 1] = p
        out.have[role] = out.have[role] + 1
        out.total = out.total + 1
        if p.class ~= "" then count[p.class] = (count[p.class] or 0) + 1 end
    end
    if v.leader then
        local p = Raid.person(v.leader)
        p.leader = true
        if v.leaderRole and out.cols[v.leaderRole] then add(p, v.leaderRole) else out.leader = p end
    end
    for _, m in ipairs(v.members or {}) do
        local p = Raid.person(m.a)
        p.at, p.refilled, p.main = m.at, m.refilled, m.main
        p.alt = m.main ~= nil and m.main ~= m.role -- seated on the second role
        p.added, p.addedAt = m.added, m.addedAt -- GF-056-A: 團長加的
        p.mgr = m.mgr -- GF-060-A: the 團本管理者 who added them
        add(p, m.role)
    end
    for _, list in ipairs({ { v.waitlist, out.bench }, { v.pending, out.pending } }) do
        for _, m in ipairs(list[1] or {}) do
            local p = Raid.person(m.a)
            p.at, p.main, p.late = m.at, m.main, m.late
            p.added, p.addedAt, p.held = m.added, m.addedAt, m.held -- GF-056-A
            p.mgr = m.mgr -- GF-060-A
            list[2][#list[2] + 1] = p
        end
    end
    for _, token in ipairs(Raid.CLASS_ORDER) do
        if count[token] then out.classes[#out.classes + 1] = { token = token, n = count[token] } end
    end
    for token, n in pairs(count) do
        if not Raid.CLASS_SHORT[token] then out.classes[#out.classes + 1] = { token = token, n = n } end
    end
    return out
end

-- 「坦 2/2　補 2/3　輸出 4/5」
function Raid.countText(r)
    local parts = {}
    for _, role in ipairs(Raid.ROLES) do
        parts[#parts + 1] = string.format("%s %d/%d", Raid.ROLE_NAME[role], r.have[role], r.need[role])
    end
    return table.concat(parts, "　")
end

-- 「職業：戰 3、牧 2…」
function Raid.classText(r)
    if #r.classes == 0 then return "職業：（還沒有人）" end
    local parts = {}
    for _, c in ipairs(r.classes) do
        local w = Raid.CLASS_SHORT[c.token]
            or (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[c.token]) or c.token
        parts[#parts + 1] = w .. " " .. c.n
    end
    return "職業：" .. table.concat(parts, "、")
end

---------------------------------------------------------------------------
-- #4 one-click invite + convert to raid (§10.5 point 5)
---------------------------------------------------------------------------

Raid.SETTING = "raidInvite" -- ns.Framework.moduleSettings("adventure")[...]; off until P3 passes
Raid.CONFIRM_WAIT = 5       -- seconds: an invitation the system line did not confirm by then is not counted
Raid.PENDING_TTL = 120      -- seconds an unanswered invitation holds a place (the game's own lasts about as long)
Raid.PARTY_MAX, Raid.RAID_MAX = 5, 40

local function settings()
    local F = ns.Framework
    return F and F.moduleSettings and F.moduleSettings("adventure") or {}
end
function Raid.inviteOn() return settings()[Raid.SETTING] == true end
function Raid.setInviteOn(on) settings()[Raid.SETTING] = on and true or nil end

-- 「名字 姓氏」 (or 「名字 姓氏-伺服器」) -> 「名字-姓氏」; a name without a surname stays.
function Raid.inviteName(full)
    local bare = ns.shortName(full)
    bare = bare:gsub("^%s+", ""):gsub("%s+$", "")
    return (bare:gsub(" ", "-"))
end
-- The key a name is compared by: 「名字 姓氏」 lower case, from any of the three forms.
function Raid.nameKey(n)
    n = ns.shortName(n):gsub("^%s+", ""):gsub("%s+$", "")
    return ns.keyName((n:gsub("-", " ")))
end
-- GF-031-A (GF-REVIEW-13 R13-35): a name written 「名字-姓氏」 (the form the
-- invitation uses, which a system line may echo) cannot be told from
-- 「名字-伺服器」 by itself, and nameKey cuts it to 「名字」 (shared by everyone
-- with that first name). The keys to try, most exact first: 「名字 姓氏」 from
-- 「名字-姓氏[-伺服器]」, then nameKey. A name with a space has only nameKey.
function Raid.nameKeys(n)
    local s = ns.str(n):gsub("^%s+", ""):gsub("%s+$", "")
    local primary = Raid.nameKey(s)
    if s:find(" ", 1, true) then return { primary } end
    local first, second = s:match("^([^-]+)-([^-]+)")
    if not first then return { primary } end
    local withSurname = ns.keyName(first .. " " .. second)
    if withSurname == primary then return { primary } end
    return { withSurname, primary }
end

local function fn(path)
    local G = ns.GuildAdmin
    if G and G.fn then return G.fn(path) end
    return nil
end
local function inviteFn() return fn("C_PartyInfo.InviteUnit") or fn("InviteUnit") end
local function convertFn() return fn("C_PartyInfo.ConvertToRaid") or fn("ConvertToRaid") end

-- { n, raid, lead, names = { [key] = true } } of my group now.
function Raid.group()
    local g = { names = {} }
    g.raid = ns.call(IsInRaid) == true
    local inGroup = ns.call(IsInGroup)
    g.n = tonumber((ns.call(GetNumGroupMembers))) or 0
    if g.n == 0 and inGroup == true then g.n = 1 end
    g.lead = g.n <= 1 or ns.call(UnitIsGroupLeader, "player") == true
    if g.raid then
        for i = 1, math.min(Raid.RAID_MAX, g.n) do
            local name = ns.call(GetRaidRosterInfo, i)
            if type(name) == "string" and name ~= "" then
                for _, k in ipairs(Raid.nameKeys(name)) do g.names[k] = true end -- GF-031-A (R13-35)
            end
        end
    else
        for i = 1, 4 do
            local u = "party" .. i
            if ns.call(UnitExists, u) == true then
                local name = type(GetUnitName) == "function" and ns.call(GetUnitName, u, true) or nil
                if type(name) ~= "string" or name == "" then name = ns.call(UnitName, u) end
                if type(name) == "string" and name ~= "" then
                    for _, k in ipairs(Raid.nameKeys(name)) do g.names[k] = true end -- GF-031-A (R13-35)
                end
            end
        end
    end
    return g
end

-- Invitations this session: [key] = { name, at, confirmed, answer }. One leader, one raid at a time.
local sent = {}
Raid.state = { ticket = nil, wantRaid = false, last = nil }
function Raid.sent() return sent end
function Raid.resetSession()
    for k in pairs(sent) do sent[k] = nil end
    Raid.state = { ticket = nil, wantRaid = false, last = nil }
end

local function pending(t)
    local n = 0
    for _, s in pairs(sent) do
        if not s.answer and t - s.at <= Raid.PENDING_TTL and (s.confirmed or t - s.at <= Raid.CONFIRM_WAIT) then n = n + 1 end
    end
    return n
end
Raid.pendingCount = function() return pending(ns.now()) end

-- Why one-click invite cannot run now (nil = it can).
Raid.WHY = { off = "一鍵邀請還沒開（等實機測試通過）", leader = "只有開單的團長能邀請",
    notraid = "這不是團本單", combat = "戰鬥中不能邀請", lead = "你在別人的隊伍裡，不是隊長",
    noapi = "這個用戶端沒有邀請的功能", none = "沒有要邀請的人（已入座、在線、不在隊伍裡）",
    full = "隊伍滿了，等前面的人進隊或轉成團隊" }
function Raid.whyNot(v)
    if not Raid.inviteOn() then return "off" end
    if not Raid.isRaid(v) then return "notraid" end
    if v.leader ~= (ns.Share and ns.Share.selfAuthor()) then return "leader" end
    if ns.inCombat() then return "combat" end
    if not inviteFn() then return "noapi" end
    if not Raid.group().lead then return "lead" end
    return nil
end

-- Who to invite, in roster order (t, h, d; by signup time): online, seated, not me,
-- not in my group yet, no invitation still waiting.
function Raid.toInvite(v, g, t)
    local out = {}
    local my = ns.Share and ns.Share.selfAuthor()
    local r = Raid.roster(v)
    for _, role in ipairs(Raid.ROLES) do
        for _, p in ipairs(r.cols[role]) do
            if p.a ~= my and p.online and p.full then
                local key = Raid.nameKey(p.full)
                local s = sent[key]
                local waiting = s and not s.answer and t - s.at <= Raid.PENDING_TTL
                    and (s.confirmed or t - s.at <= Raid.CONFIRM_WAIT)
                if not g.names[key] and not waiting then out[#out + 1] = { key = key, name = Raid.inviteName(p.full), p = p } end
            end
        end
    end
    return out
end

-- The text asked before the first invitation of a ticket (§11.4).
function Raid.askText(v, n)
    local total = 1 + #(v.members or {})
    return string.format("邀請 %d 位已入座、在線的團員？\n遊戲邀請送出後收不回，對方不理會會自己過期；進隊後可以用遊戲的選單請他離開。%s",
        n, total > Raid.PARTY_MAX and "\n超過 5 人：第一位進隊後會自動轉成團隊。轉成團隊後不能轉回小隊（要回小隊只能解散重組）。" or "")
end

-- One press: invite up to the group's room (unanswered invitations take room).
-- Returns sent, why (or nil), and the list.
function Raid.inviteAll(v)
    local why = Raid.whyNot(v)
    if why then return 0, why end
    local t = ns.now()
    local g = Raid.group()
    local list = Raid.toInvite(v, g, t)
    if #list == 0 then return 0, "none" end
    local cap = g.raid and Raid.RAID_MAX or Raid.PARTY_MAX
    local room = cap - math.max(1, g.n) - pending(t)
    if room <= 0 then return 0, "full" end
    local invite = inviteFn()
    Raid.state.ticket = v.id
    Raid.state.wantRaid = (1 + #(v.members or {})) > Raid.PARTY_MAX
    local n, out = 0, {}
    for _, it in ipairs(list) do
        if n >= room then break end
        local ok = pcall(invite, it.name)
        if ok then
            sent[it.key] = { name = it.name, at = t }
            n = n + 1
            out[#out + 1] = it
        end
    end
    Raid.state.last = { at = t, n = n, left = #list - n }
    if Raid.changed then Raid.changed() end
    return n, nil, out
end

-- The game's answer lines: confirmed, declined, already in a group.
Raid.SYS_KEYS = { ERR_INVITE_PLAYER_S = "confirmed", ERR_DECLINE_GROUP_S = "declined",
    ERR_ALREADY_IN_GROUP_S = "busy", ERR_BAD_PLAYER_NAME_S = "notfound" }
local sysPats
local function litPat(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
function Raid.formatPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local out, i = { "^" }, 1
    while true do
        local a, b, kind = fmt:find("%%%d*%$?([sd])", i)
        if not a then break end
        out[#out + 1] = litPat(fmt:sub(i, a - 1))
        out[#out + 1] = kind == "d" and "(%-?%d+)" or "(.-)"
        i = b + 1
    end
    out[#out + 1] = litPat(fmt:sub(i)) .. "$"
    return table.concat(out)
end
function Raid.resetPatterns() sysPats = nil end
local function patterns()
    if sysPats then return sysPats end
    sysPats = {}
    for key, what in pairs(Raid.SYS_KEYS) do
        local p = Raid.formatPattern(rawget(_G, key))
        if p then sysPats[#sysPats + 1] = { pat = p, what = what } end
    end
    return sysPats
end

function Raid.onSystem(text)
    if type(text) ~= "string" or not next(sent) then return nil end
    for _, p in ipairs(patterns()) do
        local name = text:match(p.pat)
        if name then
            -- GF-031-A (R13-35): 「名字-姓氏」 finds 「名字 姓氏」 first, not everyone called 「名字」.
            local s
            for _, k in ipairs(Raid.nameKeys(name)) do if sent[k] then s = sent[k]; break end end
            if not s then return nil end
            if p.what == "confirmed" then s.confirmed = true else s.answer = p.what end
            if Raid.changed then Raid.changed() end
            return p.what
        end
    end
    return nil
end

-- Someone joined: the first one in turns the party into a raid when the ticket needs it.
function Raid.onRoster()
    local g = Raid.group()
    for key, s in pairs(sent) do
        if g.names[key] then s.answer = "joined" end
    end
    local st = Raid.state
    if st.wantRaid and not g.raid and g.n >= 2 and g.lead and not ns.inCombat() and Raid.inviteOn() then
        local convert = convertFn()
        if convert and pcall(convert) then
            st.wantRaid = false
            st.converted = ns.now()
        end
    end
    if Raid.changed then Raid.changed() end
end

-- The manual 轉團隊 (also the way when automatic converting fails in game).
function Raid.canConvert()
    local g = Raid.group()
    return not g.raid and g.n >= 2 and g.lead and convertFn() ~= nil and not ns.inCombat()
end
function Raid.convert()
    if not Raid.canConvert() then return false end
    local ok = pcall(convertFn())
    if ok then Raid.state.wantRaid = false; Raid.state.converted = ns.now() end
    if Raid.changed then Raid.changed() end
    return ok
end

-- One line for the roster screen: what the last press did.
function Raid.statusText()
    local last = Raid.state.last
    if not last then return nil end
    local c, d = 0, {}
    for _, s in pairs(sent) do
        if s.at >= last.at then
            if s.confirmed and not s.answer then c = c + 1 end
            if s.answer == "declined" or s.answer == "busy" or s.answer == "notfound" then d[#d + 1] = s.name end
        end
    end
    local text = string.format("上次邀請 %d 位，遊戲確認 %d 位", last.n, c)
    if last.left > 0 then text = text .. string.format("；還有 %d 位，等有空位再按一次", last.left) end
    if #d > 0 then text = text .. "；沒邀成：" .. table.concat(d, "、") .. "（可以再按一次）" end
    if Raid.state.converted then text = text .. "；已轉成團隊" end
    return text
end

---------------------------------------------------------------------------
-- #20 the in-combat message queue gate
---------------------------------------------------------------------------

Raid.ENCOUNTER_MAX = 20 * 60 -- a lost ENCOUNTER_END stops holding messages after this
Raid.encounter = nil          -- { id, at } between ENCOUNTER_START and ENCOUNTER_END

-- true, why while messages must wait: a boss fight (the P2 fallback, always on),
-- or the client's chat lockdown inside an instance (outside, Forever's answers
-- are not trusted: Comm.lua's restricted()).
function Raid.chatLocked()
    local e = Raid.encounter
    if e then
        if ns.now() - e.at < Raid.ENCOUNTER_MAX then return true, "encounter" end
        Raid.encounter = nil
    end
    if ns.call(IsInInstance) == true and C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        if ns.call(C_ChatInfo.InChatMessagingLockdown) == true then return true, "lockdown" end
    end
    return false
end

function Raid.onEvent(event, a1)
    if event == "ENCOUNTER_START" then
        Raid.encounter = { id = a1, at = ns.now() }
    elseif event == "ENCOUNTER_END" or event == "PLAYER_ENTERING_WORLD" then
        Raid.encounter = nil
    elseif event == "CHAT_MSG_SYSTEM" then
        Raid.onSystem(a1)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if next(sent) or Raid.state.wantRaid then ns.coalesce("gftk-raid-roster", 0.3, Raid.onRoster) end
    end
end

do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_ENTERING_WORLD", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, ...) pcall(Raid.onEvent, event, ...) end)
    Raid.frame = f
end
