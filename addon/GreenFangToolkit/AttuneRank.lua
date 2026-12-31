-- AttuneRank (GF-053-C, owner 2026-12-27 「由會長選哪個公會階級以上可以標記」):
-- who may mark other members' 龍火護符 besides the guild master and the
-- 審核幹部. The guild master picks a guild rank from the live roster; every
-- member at that rank or above (rankIndex <= the pick) may mark others. The
-- default is the 0.16.65 rule: only the guild master and the 審核幹部. This
-- is only for 龍火護符 marks; 臨時黑箱's reviewer list is untouched.
--
-- The setting, in its own GFTKS group (author = the guild master; GUILD
-- only, local = true, quick, guard):
--   ATS  1;<epoch b36>;<leaderA>;<rank>;<rank name>
--        rank "-" with an empty name = the default; else the rank index
--        (1..20) and that rank's name when it was picked (cleaned, at most
--        48 bytes). epoch = server seconds of the pick.
-- Only the current guild master's record (by the live roster) counts, and
-- only when <leaderA> is its author. Which copy is newer is Share's t (a
-- forged copy under the guild master's id is written over by their own
-- computer, guard = true); this computer also keeps the last one in force
-- (with its t), so a stale copy that comes back later never replaces it.
-- A new guild master who has not picked yet: the default (the narrow side;
-- the last master's wider pick is not carried over to someone who never
-- chose it). The roster not loaded, the guild master unknown: the default.
--
-- Rank numbers move when the guild reorders, adds or deletes ranks, so the
-- name goes too. In force:
--   the roster's rank at that index has that name     -> that index (ok)
--   the name is at other indexes (moved)              -> the smallest of
--       them and the picked index: a subset of both readings (moved)
--   the name is nowhere in the roster (renamed, gone) -> the default (missing)
-- The guild master sees 「階級名稱或順序變了，請重新選」 until they pick again.
--
-- Whose marks count is worked out from the roster as it is now (no history):
-- demoted, left or not readable -> their marks on others stop counting;
-- promoted back -> they count again, the same as a setting made narrow and
-- wide again. The marks themselves are never deleted (GF-053-C notes §2).
-- Saved: GreenFangToolkitDB.attune.rank = { [guild key] = { leader, epoch,
-- rank (nil = default), name, t } } (the setting last in force here).

local _, ns = ...
local str = ns.str

local R = {}
ns.AttuneRank = R
local function S() return ns.Share end
local function B() return ns.Bank end
local function At() return ns.Attune end

R.GROUP = "ATS"
R.MAX_VALUE = 128
R.NAME_BYTES = 48
R.MAX_RANK = 20
local N_ = ns.N_ -- GF-070-A: marked for scripts/i18n_check.py; English at Locale.init
R.DEFAULT_TEXT = N_("只有會長和審核幹部")
R.LABEL = N_("誰可以標記別人")
R.CHANGED = N_("階級名稱或順序變了，請重新選")
R.RESULT = { ok = N_("已更新誰可以標記別人"), same = N_("沒有改變"), ["no-authority"] = N_("只有會長可以改"),
    roster = N_("名冊還沒載入"), bad = N_("沒有這個階級"), wait = N_("時間不對，過一會再改") }
R.STATE_TEXT = { ok = "", default = "", none = N_("新會長還沒設定"), roster = N_("名冊還沒載入"),
    moved = N_("階級順序變了"), missing = N_("找不到設定的階級") }
ns.Locale.register(R, { "DEFAULT_TEXT", "LABEL", "CHANGED" })
ns.Locale.register(R.RESULT); ns.Locale.register(R.STATE_TEXT)

local stats = { chosen = 0, rejected = 0, denied = 0, builds = 0 }
R.stats = stats

---------------------------------------------------------------------------
-- Codec (pure)
---------------------------------------------------------------------------

local function goodA(a) return type(a) == "string" and a ~= "" and #a <= 40 and a:match("^[%w%-]+$") ~= nil end

-- Cut at R.NAME_BYTES without splitting a UTF-8 character.
local function cut(s, max)
    if #s <= max then return s end
    local i = max
    while i > 0 do
        local b = s:byte(i + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return s:sub(1, i)
end
-- A rank name as it goes on the wire and as it is compared: no control
-- characters, none of ; , ~ | \ (field and message separators), no ASCII
-- spaces at the ends, at most R.NAME_BYTES bytes. Full-width characters
-- (and the full-width space) stay.
function R.cleanName(s)
    -- Bytes 0-31 and 127 only: %c would also take UTF-8 bytes in some C locales.
    s = str(s):gsub("[%z\1-\31\127]", ""):gsub("[;,~|\\]", "")
    s = s:gsub("^ +", ""):gsub(" +$", "")
    return cut(s, R.NAME_BYTES)
end

local function goodTime(t)
    return type(t) == "number" and t >= S().EPOCH and t <= S().serverNow() + S().FUTURE
end

-- s = { epoch, leader, rank (nil = default), name }
function R.encode(s)
    if type(s) ~= "table" or not goodTime(s.epoch) or not goodA(s.leader) then return nil end
    local rank, name = "-", ""
    if s.rank ~= nil then
        if type(s.rank) ~= "number" or s.rank < 1 or s.rank > R.MAX_RANK or s.rank % 1 ~= 0 then return nil end
        name = R.cleanName(s.name)
        if name == "" then return nil end
        rank = tostring(s.rank)
    end
    local v = table.concat({ "1", S().b36(math.floor(s.epoch)), s.leader, rank, name }, ";")
    if #v > R.MAX_VALUE then return nil end
    return v
end

function R.decode(v)
    if type(v) ~= "string" or #v > R.MAX_VALUE then return nil end
    local ep, leader, rank, name = v:match("^1;([0-9a-z]+);([%w%-]+);([%-0-9]+);(.*)$")
    local epoch = ep and S().unb36(ep)
    if not epoch or not goodTime(epoch) or not goodA(leader) then return nil end
    if rank == "-" then
        if name ~= "" then return nil end
        return { epoch = epoch, leader = leader }
    end
    local n = rank:match("^[1-9]%d?$") and tonumber(rank)
    if not n or n > R.MAX_RANK then return nil end
    if name == "" or R.cleanName(name) ~= name then return nil end
    return { epoch = epoch, leader = leader, rank = n, name = name }
end

---------------------------------------------------------------------------
-- The setting in force
---------------------------------------------------------------------------

local function saved(create)
    if not ns.db then return nil end
    local d = ns.db.attune
    if type(d) ~= "table" then
        if not create then return nil end
        d = { v = 1 }; ns.db.attune = d
    end
    local key = ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey()
    if not key then return nil end
    if type(d.rank) ~= "table" then
        if not create then return nil end
        d.rank = {}
    end
    local L = d.rank[key]
    if L ~= nil and (type(L) ~= "table" or not goodA(L.leader) or type(L.epoch) ~= "number" or type(L.t) ~= "number"
        or (L.rank ~= nil and (type(L.rank) ~= "number" or type(L.name) ~= "string"))) then
        d.rank[key] = nil; L = nil -- damaged: as if none
    end
    return L, d.rank, key
end

-- The current guild master's setting, or nil and why: "roster" (the guild
-- master cannot be told), "none" (they have not picked: the default).
function R.setting()
    local leaderA = B().rosterLeader()
    if not leaderA then return nil, "roster" end
    local L, all, key = saved(false)
    local rec = S().get(leaderA, R.GROUP)
    local s = rec and R.decode(rec.v)
    if s and s.leader == leaderA and (not L or L.leader ~= leaderA or rec.t >= L.t) then
        if not (L and L.leader == leaderA and L.t == rec.t and L.epoch == s.epoch) then
            local _, a2, k2 = saved(true)
            all, key = a2, k2
            if all then
                L = { leader = leaderA, epoch = s.epoch, rank = s.rank, name = s.name, t = rec.t }
                all[key] = L
            end
        end
    end
    if L and L.leader == leaderA then return L end
    return nil, "none"
end

-- The roster's ranks: { [index] = { names = { [name] = true }, list = { names }, n = members } }.
local function rosterRanks(snap)
    local out = {}
    for _, m in ipairs(snap and snap.members or {}) do
        local i = ns.num(m.rankIndex)
        if i and i >= 0 then
            local r = out[i]
            if not r then r = { names = {}, list = {}, n = 0 }; out[i] = r end
            r.n = r.n + 1
            local name = R.cleanName(m.guildRank)
            if name ~= "" and not r.names[name] then r.names[name] = true; r.list[#r.list + 1] = name end
        end
    end
    return out
end
R.rosterRanks = rosterRanks

-- { floor = rank index or nil (the default), state, setting, ranks }; cached.
local memo = {}
function R.rule()
    local leaderA = B().rosterLeader()
    local snap = ns.Roster and ns.Roster.current()
    local L = saved(false)
    local rec = leaderA and S().get(leaderA, R.GROUP)
    local key = table.concat({ tostring(S().version), tostring(ns.Roster and ns.Roster.version), str(leaderA),
        tostring(rec and rec.t), tostring(rec and rec.h), tostring(L and L.t), tostring(snap) }, "|")
    if memo.key == key then return memo.out end
    stats.builds = stats.builds + 1
    local out = { state = "default" }
    local s, why = R.setting()
    out.setting = s
    if not snap then
        out.state = "roster"
    elseif not s then
        out.state = why == "roster" and "roster" or "none"
    elseif s.rank ~= nil then
        local ranks = rosterRanks(snap)
        out.ranks = ranks
        local at = ranks[s.rank]
        if at and at.names[s.name] then
            out.floor, out.state = s.rank, "ok"
        else
            local low
            for i, r in pairs(ranks) do
                if i >= 1 and r.names[s.name] and (not low or i < low) then low = i end
            end
            if low then out.floor, out.state = math.min(low, s.rank), "moved"
            else out.state = "missing" end
        end
    end
    -- A memo key from a copy saved just now is the next call's key.
    L = saved(false)
    memo = { key = table.concat({ tostring(S().version), tostring(ns.Roster and ns.Roster.version), str(leaderA),
        tostring(rec and rec.t), tostring(rec and rec.h), tostring(L and L.t), tostring(snap) }, "|"), out = out }
    return out
end
function R.resetCache() memo = {} end

-- For Attune's merge cache: changes whenever whose marks count may change.
function R.key()
    local r = R.rule()
    return tostring(r.floor) .. ":" .. r.state .. ":" .. tostring(r.setting and r.setting.epoch)
end

-- May author a mark others by their rank now? Only on the roster as it is
-- now, with a rank index read from it.
function R.allows(a)
    if a == nil then return false end
    local r = R.rule()
    if not r.floor then return false end
    local m = S().memberFor(a)
    local i = m and ns.num(m.rankIndex)
    return i ~= nil and i >= 0 and i <= r.floor
end

-- How many roster characters may mark others now: the guild master, the
-- enabled 審核幹部 on the roster, and the ranks the setting takes in.
function R.count()
    local snap = ns.Roster and ns.Roster.current()
    if not snap then return 0 end
    local leaderA = B().rosterLeader()
    local r = R.rule()
    local n = 0
    for _, m in ipairs(snap.members) do
        local a = S().authorOf(m.guid)
        if a then
            local i = ns.num(m.rankIndex)
            if a == leaderA or (r.floor and i and i >= 0 and i <= r.floor) or (B().isOfficer(a)) == true then n = n + 1 end
        end
    end
    return n
end

---------------------------------------------------------------------------
-- The guild master picks
---------------------------------------------------------------------------

-- The picks, from the roster as it is now: the default first, then every
-- rank below the guild master in order. A name more than one rank uses gets
-- its place added.
function R.options()
    local list = { { value = nil, text = R.DEFAULT_TEXT } }
    local snap = ns.Roster and ns.Roster.current()
    if not snap then return list end
    local ranks = rosterRanks(snap)
    local idx, uses = {}, {}
    for i, r in pairs(ranks) do
        if i >= 1 and i <= R.MAX_RANK and #r.list > 0 then
            idx[#idx + 1] = i
            for _, name in ipairs(r.list) do uses[name] = (uses[name] or 0) + 1 end
        end
    end
    table.sort(idx)
    for _, i in ipairs(idx) do
        local name = ranks[i].list[1]
        local text = ns.Lf("%s以上", name)
        if uses[name] > 1 then text = text .. ns.Lf("（第 %d 階）", i + 1) end
        list[#list + 1] = { value = i, text = text, name = name }
    end
    return list
end

function R.textFor(s)
    if not s or s.rank == nil then return R.DEFAULT_TEXT end
    return ns.Lf("%s以上", s.name)
end

local function publish(L)
    local v = R.encode(L)
    if not v then return "bad" end
    local r = S().ownRecord(R.GROUP, v, true)
    local rec = S().get(L.leader, R.GROUP)
    if rec and rec.v == v then
        L.t = rec.t
        local _, all, key = saved(true)
        if all then all[key] = L end
    end
    return r
end

-- rank = nil (the default) or a rank index from R.options(). Returns a
-- R.RESULT key. Takes effect at once here; the guild gets it within seconds.
function R.choose(rank)
    if not B().canManage() then stats.denied = stats.denied + 1; return "no-authority" end
    local snap = ns.Roster and ns.Roster.current()
    if not snap then return "roster" end
    local name
    if rank ~= nil then
        local r = rosterRanks(snap)[rank]
        if type(rank) ~= "number" or rank < 1 or rank > R.MAX_RANK or not r or #r.list == 0 then return "bad" end
        name = r.list[1]
    end
    local cur = R.rule()
    local s = cur.setting
    if s and s.rank == rank and (rank == nil or (s.name == name and cur.state == "ok")) then return "same" end
    if not s and rank == nil then return "same" end
    local now = math.floor(S().serverNow())
    local epoch = math.max(now, (s and s.epoch or 0) + 1)
    if epoch > now + S().FUTURE then return "wait" end
    local me = S().selfAuthor()
    local L = { leader = me, epoch = epoch, rank = rank, name = name, t = 0 }
    local r = publish(L)
    if r ~= "stored" and r ~= "same" then return r == "bad" and "bad" or "wait" end
    stats.chosen = stats.chosen + 1
    memo = {}
    At().changed()
    return "ok"
end

---------------------------------------------------------------------------
-- The share group
---------------------------------------------------------------------------

-- Mine, while I am guild master and the setting in force is mine (guard).
function R.ownValue()
    if not B().canManage() then return nil end
    local s = R.setting()
    local me = S().selfAuthor()
    if not s or s.leader ~= me then return nil end
    return R.encode(s)
end

ns.Share.registerGroup({
    name = "ATTUNE_RANK",
    quick = true, -- picked by hand: out within about a second
    ["local"] = true,
    guard = true, -- a copy under the guild master's id from somebody else is written over
    match = function(g) return g == R.GROUP end,
    encode = function(_, v) return type(v) == "string" and v or nil end,
    decode = function(_, v)
        local d = R.decode(v)
        if not d then stats.rejected = stats.rejected + 1 end
        return d
    end,
    ownValue = function() return R.ownValue() end,
})

local sig = {}
ns.Share.onUpdate(function(a)
    if a == nil then return end
    local rec = S().get(a, R.GROUP)
    local h = rec and tostring(rec.h) or ""
    if (sig[a] or "") == h then return end
    sig[a] = h
    At().changed()
end)

---------------------------------------------------------------------------
-- GF-061-A (owner D-038 「都在名冊那邊進行」): the 龍火護符 window is gone;
-- the guild master picks from the roster's right-click menu (UI.lua:
-- 誰可以標記別人 opens R.menuItems as a second menu). Everybody else sees
-- the setting in force in R.summary (the help words, the diag line).
---------------------------------------------------------------------------

R.CURRENT = N_("（目前）")
ns.Locale.register(R, { "CURRENT" })
R.lastResult = nil -- the last pick's R.RESULT key (tests)

-- The setting in force, in words, with 「（階級順序變了）」 when it moved / is gone.
function R.summary()
    local r = R.rule()
    local t = R.textFor(r.setting)
    if r.state == "moved" or r.state == "missing" then t = t .. ns.Lf("（%s）", R.STATE_TEXT[r.state]) end
    return t
end

-- The second menu: a gold line (the setting, how many characters it takes
-- in; 請重新選 when the ranks changed), then every choice; the one in force
-- says （目前）. Only for who may change it (Bank.canManage); else {}.
-- done(result key) after a pick (the roster says it in the chat frame).
function R.menuItems(done)
    if not B().canManage() then return {} end
    local r = R.rule()
    local s = r.setting
    local head = ns.Lf("%s：%s", R.LABEL, R.textFor(s)) .. ns.Lf("，目前包含 %d 個角色", R.count())
    local items = { { text = head, header = true } }
    if r.state == "moved" or r.state == "missing" then items[#items + 1] = { text = R.CHANGED, header = true } end
    local cur = s and s.rank or nil
    for _, o in ipairs(R.options()) do
        local v = o.value
        local text = o.text
        if v == cur and not (r.state == "moved" or r.state == "missing") then text = text .. R.CURRENT end
        items[#items + 1] = { text = text, key = "atrank-" .. tostring(v or "default"), fn = function()
            local res = R.choose(v)
            R.lastResult = res
            if done then done(res) end
        end }
    end
    return items
end

-- 同步與診斷: one line, no names (of people or ranks).
function R.diagText()
    if ns.guildState() ~= "guild" then return "不在公會" end
    local r = R.rule()
    local s = r.setting
    local what = (s and s.rank) and string.format("第 %d 階以上（編號 %d）", s.rank + 1, s.rank) or "只有會長和審核幹部（預設）"
    local state = ({ ok = "對得上", default = "預設", none = "新會長還沒設定，用預設", roster = "名冊還沒載入，用預設",
        moved = "階級順序變了，暫用較嚴的編號 " .. tostring(r.floor), missing = "找不到設定的階級，暫用預設" })[r.state] or r.state
    At().stateOf(nil) -- the merge (and its 不採用 count) is up to date
    return string.format("誰可以標記別人：%s｜%s｜包含 %d 個角色｜不採用的標記 %d｜改過 %d 次、格式不合 %d",
        what, state, R.count(), At().stats.ignored or 0, stats.chosen, stats.rejected)
end
