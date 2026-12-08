-- RaidPlan (GF-028-C; D-027 addendum 2026-12-06, research
-- docs/research/GF-028-A_raid-management.md §6.2 P2-2, §8.4.2, §10.5 point 5):
-- 團隊組成規劃, a plan of the raid made beforehand. No raid, no ticket needed.
--   * a plan: size 10 / 20 / 40, seats 1..size (seat i is in group ceil(i/5)),
--     each person with a role (坦／補／輸出), and a bench (候補)
--   * people come from a raid ticket's sign-ups (Raid.roster) and from the
--     guild roster (anyone, with or without the toolkit)
--   * templates (範本): save, apply, rename, delete (and bring the last one back)
--   * apply to the raid (一鍵分組): out of combat, leader or assistant only;
--     the groups before are kept and can be put back; one person per step,
--     a pause, the raid roster read again before the next step; when it did
--     not follow, stop and say so (Guilds Forever RaidLead, Gargul
--     RaidGroups). Behind a setting that stays OFF until SetRaidSubgroup is
--     tested in game (the probe 探測 > 隊伍邀請 > 移動目標)
--   * publish (發布): only when the leader presses. On its own ledger prefix
--     GFTKR (older clients never register it: nothing reaches them, their
--     ledger digests are untouched). A member sees only their own line (group
--     and role); the leader sees the whole plan. A plan tied to a raid ticket
--     is taken only when its author leads that ticket. Withdraw = publish
--     again without it.
-- Names: 「名字 姓氏」 shown, keyed by the author id (GUID) when known, by the
-- lower-case name otherwise (same rules as Raid.lua, GF-028-B).
-- Undo (§11.4; every flow): see RaidPlan.UNDO_TEXT and the PR / MANUAL.
-- Nothing here needs GF Sync or the website.

local _, ns = ...
local str = ns.str

local P = {}
ns.RaidPlan = P

local function Raid() return ns.Raid end
local function Data() return ns.AdventureData end
local function S() return ns.Share end

P.SIZES = { 10, 20, 40 }
P.GROUP = 5
P.MAX_PLANS = 10      -- kept on this computer
P.MAX_TEMPLATES = 20
P.MAX_UNDO = 30
P.NAME_MAX = 20       -- characters of a plan or template name
P.MAX_BENCH = 20      -- 40 seats + 20 on the bench = the 60 rows a published plan may carry
P.ROLES = { "t", "h", "d" }
P.ROLE_NAME = { t = "坦", h = "補", d = "輸出" }

local function now() return S().serverNow() end
local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end
P.copy = copy

-- One short line, at most NAME_MAX characters (no control characters, no "|").
function P.cleanName(s)
    s = ns.cleanText(str(s), P.NAME_MAX * 4):gsub("|", "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    local out, n, i = {}, 0, 1
    while i <= #s and n < P.NAME_MAX do
        local b = s:byte(i)
        local len = b < 0x80 and 1 or b < 0xE0 and 2 or b < 0xF0 and 3 or 4
        out[#out + 1] = s:sub(i, i + len - 1)
        n, i = n + 1, i + len
    end
    return table.concat(out)
end

---------------------------------------------------------------------------
-- Storage: GreenFangToolkitDB.raidPlan[guildKey] = { plans, order, templates, backup, nextId }
---------------------------------------------------------------------------

function P.store()
    local db = ns.db
    if not db then return nil end
    local key = ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey() or "none"
    key = key or "none"
    if type(db.raidPlan) ~= "table" then db.raidPlan = {} end
    local s = db.raidPlan[key]
    if type(s) ~= "table" then s = {}; db.raidPlan[key] = s end
    if type(s.plans) ~= "table" then s.plans = {} end
    if type(s.order) ~= "table" then s.order = {} end
    if type(s.templates) ~= "table" then s.templates = {} end
    s.nextId = tonumber(s.nextId) or 1
    return s
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

-- The key a person is compared by: the author id when known, else the name.
function P.keyOf(m)
    if type(m) ~= "table" then return nil end
    if m.a and m.a ~= "" then return "a:" .. m.a end
    return "n:" .. Raid().nameKey(m.name)
end

-- A person from the guild roster (a roster member table).
function P.fromRoster(m, role)
    local a = m.guid and S().authorOf(m.guid) or nil
    return { a = a, name = ns.shortName(m.name), class = str(m.classToken), role = role or "d" }
end

-- Look the class and name up again (a guild member's class and name change rarely).
function P.refresh(m)
    if m.a then
        local mm = S().memberFor(m.a)
        if mm then m.name = ns.shortName(mm.name); m.class = str(mm.classToken) end
    end
    return m
end

function P.online(m)
    if m.a then
        if m.a == S().selfAuthor() then return true end
        local mm = S().memberFor(m.a)
        return mm ~= nil and mm.online == true
    end
    return false
end

-- Guild members whose name contains text (case ignored), at most n.
function P.searchRoster(text, n)
    local snap = ns.Roster and ns.Roster.current and ns.Roster.current()
    local out = {}
    text = ns.keyName(str(text):gsub("^%s+", ""):gsub("%s+$", ""))
    if not snap or text == "" then return out end
    for _, m in ipairs(snap.members) do
        local short = ns.shortName(m.name)
        if ns.keyName(short):find(text, 1, true) then
            out[#out + 1] = m
            if #out >= (n or 12) then break end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Plans
---------------------------------------------------------------------------

local function validSize(n)
    for _, s in ipairs(P.SIZES) do if s == n then return true end end
    return false
end
P.validSize = validSize

function P.groups(plan) return math.floor(plan.size / P.GROUP) end
function P.groupOf(i) return math.floor((i - 1) / P.GROUP) + 1 end

function P.list()
    local s = P.store()
    local out = {}
    if not s then return out end
    for _, id in ipairs(s.order) do if s.plans[id] then out[#out + 1] = s.plans[id] end end
    return out
end
function P.get(id) local s = P.store(); return s and s.plans[id] or nil end

-- A new plan: opts = { size, name, dest, ticket }. Returns the plan.
function P.new(opts)
    local s = P.store()
    if not s then return nil end
    opts = opts or {}
    local size = validSize(opts.size) and opts.size or 40
    local id = "p" .. s.nextId
    s.nextId = s.nextId + 1
    local plan = { id = id, name = P.cleanName(opts.name or ""), size = size, dest = opts.dest, ticket = opts.ticket,
        seats = {}, bench = {}, at = now() }
    if plan.name == "" then plan.name = "規劃 " .. (s.nextId - 1) end
    s.plans[id] = plan
    table.insert(s.order, 1, id)
    P.trim(s)
    return plan
end

-- GF-031-A (GF-REVIEW-13 R13-23): more than MAX_PLANS: the oldest plan that is not
-- published goes first; a plan I published is withdrawn before it goes; one
-- another character of this account published stays (only that character can
-- withdraw it), even if that leaves more than MAX_PLANS for a while.
function P.trim(s)
    s = s or P.store()
    if not s then return end
    local i = #s.order
    local function drop(k)
        local id = table.remove(s.order, k)
        s.plans[id] = nil
        P.undo[id] = nil
    end
    -- Not published first (oldest at the end of order).
    for k = #s.order, 1, -1 do
        if #s.order <= P.MAX_PLANS then return end
        local plan = s.plans[s.order[k]]
        if not (plan and plan.pub) then drop(k) end
    end
    while #s.order > P.MAX_PLANS and i >= 1 do
        i = math.min(i, #s.order)
        local plan = s.plans[s.order[i]]
        if plan and P.pubMine(plan) and P.withdraw(plan) then drop(i) end
        i = i - 1
    end
end

-- Delete a plan (the window asks first). Its published copy is withdrawn too.
function P.delete(id)
    local s = P.store()
    if not (s and s.plans[id]) then return false end
    local plan = s.plans[id]
    if plan.pub then P.withdraw(plan) end
    s.plans[id] = nil
    for i = #s.order, 1, -1 do if s.order[i] == id then table.remove(s.order, i) end end
    P.undo[id] = nil
    return true
end

-- Where a person is: "s", i (seat) or "b", i (bench) or nil.
function P.find(plan, key)
    for i = 1, plan.size do
        local m = plan.seats[i]
        if m and P.keyOf(m) == key then return "s", i end
    end
    for i, m in ipairs(plan.bench) do if P.keyOf(m) == key then return "b", i end end
    return nil
end

function P.firstFree(plan)
    for i = 1, plan.size do if not plan.seats[i] then return i end end
    return nil
end

-- The counts: { have = { t, h, d }, seated, bench, classes = { { token, n } } }.
function P.counts(plan)
    local out = { have = { t = 0, h = 0, d = 0 }, seated = 0, bench = #plan.bench, classes = {} }
    local count = {}
    for i = 1, plan.size do
        local m = plan.seats[i]
        if m then
            out.seated = out.seated + 1
            local r = out.have[m.role] and m.role or "d"
            out.have[r] = out.have[r] + 1
            if m.class and m.class ~= "" then count[m.class] = (count[m.class] or 0) + 1 end
        end
    end
    local R = Raid()
    for _, token in ipairs(R.CLASS_ORDER) do
        if count[token] then out.classes[#out.classes + 1] = { token = token, n = count[token] } end
    end
    for token, n in pairs(count) do
        if not R.CLASS_SHORT[token] then out.classes[#out.classes + 1] = { token = token, n = n } end
    end
    return out
end

-- 「坦 2　補 4　輸出 14　已排 20/20　候補 3」
function P.countText(plan)
    local c = P.counts(plan)
    return string.format("坦 %d　補 %d　輸出 %d　已排 %d/%d　候補 %d", c.have.t, c.have.h, c.have.d, c.seated, plan.size,
        c.bench)
end
function P.classText(plan) return Raid().classText(P.counts(plan)) end

---------------------------------------------------------------------------
-- Edits (each can be undone: 復原, the last MAX_UNDO, this session)
---------------------------------------------------------------------------

P.undo = {} -- [planId] = { snapshots }
local function snapshot(plan)
    return { size = plan.size, seats = copy(plan.seats), bench = copy(plan.bench) }
end
local function remember(plan)
    local st = P.undo[plan.id] or {}
    P.undo[plan.id] = st
    st[#st + 1] = snapshot(plan)
    while #st > P.MAX_UNDO do table.remove(st, 1) end
    plan.at = now()
end
function P.canUndo(plan) return plan ~= nil and P.undo[plan.id] ~= nil and #P.undo[plan.id] > 0 end
function P.undoLast(plan)
    local st = plan and P.undo[plan.id]
    if not st or #st == 0 then return false end
    local s = table.remove(st)
    plan.size, plan.seats, plan.bench = s.size, s.seats, s.bench
    plan.at = now()
    return true
end

-- Add a person: the first free seat, else the bench. Nothing when already there.
function P.add(plan, m, toBench)
    if not (plan and m and m.name and m.name ~= "") then return nil end
    local key = P.keyOf(m)
    local where = P.find(plan, key)
    if where then return where end
    local i = not toBench and P.firstFree(plan)
    if not i and #plan.bench >= P.MAX_BENCH then return nil, "bench" end
    remember(plan)
    if i then plan.seats[i] = m; return "s", i end
    plan.bench[#plan.bench + 1] = m
    return "b", #plan.bench
end
function P.benchFull(plan) return #plan.bench >= P.MAX_BENCH end

-- The sign-ups of a raid ticket: seated people take the free seats in role
-- order (tanks, healers, damage), the ticket's waiting list goes on the bench.
-- People already in the plan stay where they are. Returns how many came in.
function P.importTicket(plan, v)
    if not (plan and v) then return 0 end
    local r = Raid().roster(v)
    local n = 0
    local function person(p, role)
        -- GF-031-A (R13-36): tk = the ticket they came from (taken out again when they leave it).
        return { a = p.a, name = p.name, class = p.class, role = role or p.main or p.role or "d", tk = v.id }
    end
    local seated, bench = {}, {}
    if r.leader then seated[#seated + 1] = person(r.leader, "d") end
    for _, role in ipairs(P.ROLES) do
        for _, p in ipairs(r.cols[role]) do seated[#seated + 1] = person(p, role) end
    end
    for _, p in ipairs(r.bench) do bench[#bench + 1] = person(p, p.main) end
    local fresh = {}
    for _, m in ipairs(seated) do if not P.find(plan, P.keyOf(m)) then fresh[#fresh + 1] = { m, false } end end
    for _, m in ipairs(bench) do if not P.find(plan, P.keyOf(m)) then fresh[#fresh + 1] = { m, true } end end
    -- GF-031-A (GF-REVIEW-13 R13-36): people this ticket brought in before who are no
    -- longer on it (withdrew, kicked, refused) leave the plan; people added by hand stay.
    local onTicket = {}
    for _, m in ipairs(seated) do onTicket[P.keyOf(m)] = true end
    for _, m in ipairs(bench) do onTicket[P.keyOf(m)] = true end
    local gone = {}
    for i = 1, plan.size do
        local m = plan.seats[i]
        if m and m.tk == v.id and not onTicket[P.keyOf(m)] then gone[#gone + 1] = { "s", i } end
    end
    for i, m in ipairs(plan.bench) do
        if m.tk == v.id and not onTicket[P.keyOf(m)] then gone[#gone + 1] = { "b", i } end
    end
    local moved = plan.ticket ~= v.id or (v.dungeon and plan.dest ~= v.dungeon)
    if #fresh == 0 and #gone == 0 then
        if moved then remember(plan); plan.ticket, plan.dest = v.id, v.dungeon or plan.dest end
        return 0, 0
    end
    remember(plan)
    for k = #gone, 1, -1 do
        local ref = gone[k]
        if ref[1] == "s" then plan.seats[ref[2]] = nil else table.remove(plan.bench, ref[2]) end
    end
    for _, it in ipairs(fresh) do
        local i = not it[2] and P.firstFree(plan)
        if i then
            plan.seats[i] = it[1]; n = n + 1
        elseif #plan.bench < P.MAX_BENCH then
            plan.bench[#plan.bench + 1] = it[1]; n = n + 1
        end
    end
    -- GF-031-A (R13-36): the plan follows the ticket imported last (was: the first one).
    plan.ticket, plan.dest = v.id, v.dungeon or plan.dest
    return n, #gone
end

-- ref = { "s", i } or { "b", i }
local function at(plan, ref)
    if ref[1] == "s" then return plan.seats[ref[2]] end
    return plan.bench[ref[2]]
end

-- Move the person at from to to: an empty seat takes them, a taken seat swaps,
-- to = { "b" } puts them on the bench. Returns true when something moved.
function P.move(plan, from, to)
    local m = at(plan, from)
    if not m then return false end
    if from[1] == to[1] and from[2] == to[2] then return false end
    if to[1] == "s" and (to[2] < 1 or to[2] > plan.size) then return false end
    if to[1] == "b" and from[1] == "s" and #plan.bench >= P.MAX_BENCH then return false, "bench" end
    remember(plan)
    if to[1] == "b" then
        if from[1] == "b" then return true end
        plan.seats[from[2]] = nil
        plan.bench[#plan.bench + 1] = m
        return true
    end
    local other = plan.seats[to[2]]
    plan.seats[to[2]] = m
    if from[1] == "s" then
        plan.seats[from[2]] = other
    else
        if other then plan.bench[from[2]] = other else table.remove(plan.bench, from[2]) end
    end
    return true
end

function P.setRole(plan, ref, role)
    local m = at(plan, ref)
    if not (m and P.ROLE_NAME[role]) or m.role == role then return false end
    remember(plan)
    m.role = role
    return true
end

function P.remove(plan, ref)
    local m = at(plan, ref)
    if not m then return false end
    remember(plan)
    if ref[1] == "s" then plan.seats[ref[2]] = nil else table.remove(plan.bench, ref[2]) end
    return true
end

-- 10 / 20 / 40: seats past the new size go to the bench (in seat order). The
-- bench may then be over MAX_BENCH: 發布 says so (P.rows) until some leave.
function P.setSize(plan, size)
    if not validSize(size) or plan.size == size then return false end
    remember(plan)
    for i = size + 1, 40 do
        if plan.seats[i] then plan.bench[#plan.bench + 1] = plan.seats[i]; plan.seats[i] = nil end
    end
    plan.size = size
    return true
end

function P.rename(plan, name)
    name = P.cleanName(name)
    if name == "" then return false end
    plan.name = name
    return true
end

---------------------------------------------------------------------------
-- Templates (範本): size, seats and bench of a plan under a name
---------------------------------------------------------------------------

function P.templates() local s = P.store(); return s and s.templates or {} end
function P.findTemplate(name)
    for i, t in ipairs(P.templates()) do if t.name == name then return i, t end end
    return nil
end

-- Save under name; the same name is replaced (the window asks first).
function P.saveTemplate(plan, name)
    name = P.cleanName(name)
    if name == "" or not plan then return nil, "name" end
    local list = P.templates()
    local t = { name = name, size = plan.size, seats = copy(plan.seats), bench = copy(plan.bench), at = now() }
    local i = P.findTemplate(name)
    if i then list[i] = t; return i, "replaced" end
    if #list >= P.MAX_TEMPLATES then return nil, "full" end
    list[#list + 1] = t
    return #list, "new"
end

-- Apply a template to a plan: its size, seats and bench (復原 brings the plan back).
function P.applyTemplate(plan, i)
    local t = P.templates()[i]
    if not (plan and t) then return false end
    remember(plan)
    plan.size = validSize(t.size) and t.size or plan.size
    plan.seats, plan.bench = copy(t.seats), copy(t.bench)
    for _, m in pairs(plan.seats) do P.refresh(m) end
    for _, m in ipairs(plan.bench) do P.refresh(m) end
    return true
end

function P.renameTemplate(i, name)
    local t = P.templates()[i]
    name = P.cleanName(name)
    if not t or name == "" then return false, "name" end
    local j = P.findTemplate(name)
    if j and j ~= i then return false, "taken" end
    t.name = name
    return true
end

-- Delete (the window asks first); 還原刪除 brings the last one back this session.
P.lastDeleted = nil
function P.deleteTemplate(i)
    local list = P.templates()
    local t = list[i]
    if not t then return false end
    table.remove(list, i)
    P.lastDeleted = { t = t, i = i }
    return true
end
function P.restoreTemplate()
    local d = P.lastDeleted
    if not d then return false end
    local list = P.templates()
    if P.findTemplate(d.t.name) or #list >= P.MAX_TEMPLATES then return false end
    table.insert(list, math.min(d.i, #list + 1), d.t)
    P.lastDeleted = nil
    return true
end

---------------------------------------------------------------------------
-- Apply to the raid (一鍵分組), and put the groups back (還原分組)
---------------------------------------------------------------------------

P.SETTING = "raidGroups" -- moduleSettings("adventure"); OFF until SetRaidSubgroup is tested in game
P.STEP = 0.5             -- seconds between moves, and the wait before the roster is checked
P.TRIES = 3              -- checks of one move before we stop (the roster did not follow)
P.MAX_STEPS = 80

local function settings()
    local F = ns.Framework
    return F and F.moduleSettings and F.moduleSettings("adventure") or {}
end
function P.groupsOn() return settings()[P.SETTING] == true end
function P.setGroupsOn(on) settings()[P.SETTING] = on and true or nil end

local function fn(path)
    local G = ns.GuildAdmin
    if G and G.fn then return G.fn(path) end
    return nil
end

-- The raid now: { n, list = { { i, name, key, sub, rank } }, byKey, me, combat }.
function P.raidNow()
    local st = { list = {}, byKey = {}, count = {} }
    st.raid = ns.call(IsInRaid) == true
    st.n = tonumber((ns.call(GetNumGroupMembers))) or 0
    if not st.raid then return st end
    local myKey = Raid().nameKey(ns.call(UnitName, "player") or "")
    for i = 1, math.min(Raid().RAID_MAX, st.n) do
        local name, rank, sub = ns.call(GetRaidRosterInfo, i)
        if type(name) == "string" and name ~= "" then
            local e = { i = i, name = name, key = Raid().nameKey(name), sub = tonumber(sub) or 1, rank = tonumber(rank) or 0 }
            st.list[#st.list + 1] = e
            st.byKey[e.key] = e
            -- GF-031-A (R13-35): 「名字-姓氏」 is also found as 「名字 姓氏」.
            for _, k in ipairs(Raid().nameKeys(name)) do if not st.byKey[k] then st.byKey[k] = e end end
            st.count[e.sub] = (st.count[e.sub] or 0) + 1
            if e.key == myKey then st.me = e end
            if ns.call(UnitAffectingCombat, "raid" .. i) == true then st.combat = true end
        end
    end
    return st
end

-- The groups the plan wants for the people in the raid: [nameKey] = group.
-- A person is matched by name (the raid roster has no GUIDs we can rely on).
function P.targets(plan, st)
    local out, missing = {}, {}
    for i = 1, plan.size do
        local m = plan.seats[i]
        if m then
            P.refresh(m)
            local key = Raid().nameKey(m.name)
            local e = st.byKey[key]
            if e then out[e.key] = P.groupOf(i) else missing[#missing + 1] = m.name end
        end
    end
    return out, missing
end

P.WHY = {
    off = "一鍵分組還沒開：實機測試通過前是關的。",
    raid = "要在團隊裡才能分組。",
    lead = "要是隊長或助理才能分組。",
    combat = "戰鬥中不能分組（有人在戰鬥中也不行）。",
    busy = "正在分組，請等一下。",
    none = "名單上的人都已經在對的小隊。",
    nobackup = "沒有可還原的分組。",
    api = "這個遊戲版本沒有分組功能。",
}

local job = nil -- the running move: { targets, steps, tries, label, done }
P.backup = nil  -- the groups before the last apply (this session): { at, groups = { [key] = sub } }

function P.busy() return job ~= nil end

function P.whyNot(forRestore)
    if not P.groupsOn() then return "off" end
    if job then return "busy" end
    if not (fn("SetRaidSubgroup")) then return "api" end
    local st = P.raidNow()
    if not st.raid then return "raid" end
    if ns.inCombat() or st.combat then return "combat" end
    local leader = ns.call(UnitIsGroupLeader, "player") == true
    local assist = ns.call(UnitIsGroupAssistant, "player") == true
    if not (leader or assist or (st.me and st.me.rank >= 1)) then return "lead" end
    if forRestore and not P.backup then return "nobackup" end
    return nil, st
end

P.status = nil -- the last result line (the window shows it)
local function say(text)
    P.status = text
    if P.changed then pcall(P.changed) end
end

-- One step: the first person not in their group moves (or swaps when the
-- group is full); then wait, read the roster again, check, go on or stop.
local function stepJob()
    local j = job
    if not j then return end
    if ns.inCombat() then job = nil; say("分組停下：進入戰鬥。已移動 " .. j.moved .. " 人。"); return end
    local st = P.raidNow()
    if not st.raid then job = nil; say("分組停下：不在團隊裡了。"); return end
    if st.combat then job = nil; say("分組停下：有人在戰鬥中。已移動 " .. j.moved .. " 人。"); return end
    -- The last move: did the roster follow?
    if j.expect then
        local e = st.byKey[j.expect.key]
        if not e then
            job = nil; say("分組停下：" .. j.expect.name .. " 不在團隊裡了。已移動 " .. j.moved .. " 人。"); return
        end
        if e.sub ~= j.expect.sub then
            j.tries = j.tries + 1
            if j.tries >= P.TRIES then
                job = nil
                say("分組停下：名單沒有跟上（" .. j.expect.name .. " 應在第 " .. j.expect.sub .. " 隊，現在第 " .. e.sub
                    .. " 隊）。已移動 " .. j.moved .. " 人；可以再按一次，或在遊戲的團隊視窗手動調整。")
                return
            end
            ns.after(P.STEP, stepJob)
            return
        end
        j.moved, j.expect, j.tries = j.moved + 1, nil, 0
    end
    j.steps = j.steps + 1
    if j.steps > P.MAX_STEPS then job = nil; say("分組停下：步驟太多。已移動 " .. j.moved .. " 人。"); return end
    -- The next one out of place.
    local mover
    for _, e in ipairs(st.list) do
        local want = j.targets[e.key]
        if want and want ~= e.sub then mover = e; break end
    end
    if not mover then
        job = nil
        say(j.label .. "完成：移動 " .. j.moved .. " 人。" .. (j.note or ""))
        return
    end
    local want = j.targets[mover.key]
    if (st.count[want] or 0) < P.GROUP then
        local set = fn("SetRaidSubgroup")
        pcall(set, mover.i, want)
    else
        -- The group is full: swap with someone there who should not be there.
        local other
        for _, e in ipairs(st.list) do
            if e.sub == want and j.targets[e.key] ~= want then other = e; break end
        end
        local swap = fn("SwapRaidSubgroup")
        if not (other and swap) then
            job = nil
            say("分組停下：第 " .. want .. " 隊已滿，找不到可以交換的人。已移動 " .. j.moved .. " 人。")
            return
        end
        pcall(swap, mover.i, other.i)
    end
    j.expect = { key = mover.key, name = mover.name, sub = want }
    ns.after(P.STEP, stepJob)
    say(j.label .. "中（已移動 " .. j.moved .. " 人）")
end

-- 一鍵分組 (the window asks first). Keeps the groups before for 還原分組.
function P.apply(plan)
    local why, st = P.whyNot(false)
    if why then say(P.WHY[why]); return nil, why end
    local targets, missing = P.targets(plan, st)
    local todo = 0
    for key, g in pairs(targets) do if st.byKey[key].sub ~= g then todo = todo + 1 end end
    if todo == 0 then say(P.WHY.none); return nil, "none" end
    local groups = {}
    for _, e in ipairs(st.list) do groups[e.key] = e.sub end
    P.backup = { at = now(), groups = groups, plan = plan.id }
    local note = #missing > 0 and ("不在團隊：" .. table.concat(missing, "、") .. "。") or ""
    job = { targets = targets, steps = 0, tries = 0, moved = 0, label = "分組", note = note }
    stepJob()
    return true
end

-- 還原分組: the groups from before the last 一鍵分組.
function P.restore()
    local why, st = P.whyNot(true)
    if why then say(P.WHY[why]); return nil, why end
    local targets = {}
    for key, g in pairs(P.backup.groups) do if st.byKey[key] then targets[key] = g end end
    job = { targets = targets, steps = 0, tries = 0, moved = 0, label = "還原分組", note = "" }
    stepJob()
    return true
end

function P.stop()
    if not job then return false end
    local moved = job.moved
    job = nil
    say("分組已停止。已移動 " .. moved .. " 人。")
    return true
end

---------------------------------------------------------------------------
-- Publish (發布) on GFTKR: record (author = me, group "P") = my published plans
---------------------------------------------------------------------------
-- Value: plans joined by "/"; one plan = fields joined by ",":
--   id=<id>,n=<name>,sz=<size>,tk=<ticket>,ds=<dest>,t=<published at, b36>,r=<rows>
-- rows joined by ".": <author>:<group 0-8>:<role>   (group 0 = 候補)
-- Escaping as Ledger.esc (so "," "/" "." ":" "~" never appear inside a value).

P.PREFIX = "GFTKR"
P.MAX_PUBLISHED = 5
P.MAX_ROWS = 60

local function esc(v) return ns.Ledger.esc(v) end
local function unesc(v) return ns.Ledger.unesc(v) end
local function b36(n) return S().b36(n) end
local function unb36(s) return S().unb36(s) end

function P.encodePlan(plan, t)
    local rows = {}
    for i = 1, plan.size do
        local m = plan.seats[i]
        if m and m.a then rows[#rows + 1] = m.a .. ":" .. P.groupOf(i) .. ":" .. (m.role or "d") end
    end
    for _, m in ipairs(plan.bench) do
        if m.a then rows[#rows + 1] = m.a .. ":0:" .. (m.role or "d") end
    end
    local f = { "id=" .. esc(plan.id), "n=" .. esc(plan.name), "sz=" .. plan.size }
    if plan.ticket then f[#f + 1] = "tk=" .. esc(plan.ticket) end
    if plan.dest then f[#f + 1] = "ds=" .. esc(plan.dest) end
    f[#f + 1] = "t=" .. b36(t or now())
    f[#f + 1] = "r=" .. table.concat(rows, ".")
    return table.concat(f, ",")
end

-- nil when anything is wrong (the whole record is refused).
function P.decode(v)
    local out = {}
    v = str(v)
    if v == "" then return out end
    for part in v:gmatch("[^/]+") do
        local p = { rows = {} }
        for field in part:gmatch("[^,]+") do
            local k, val = field:match("^(%w+)=(.*)$")
            if not k then return nil end
            if k == "r" then
                for row in val:gmatch("[^%.]+") do
                    local a, g, role = row:match("^([^:]+):(%d):([thd])$")
                    if not a or a:find("[~%.]") then return nil end
                    p.rows[#p.rows + 1] = { a = a, g = tonumber(g), role = role }
                    if #p.rows > P.MAX_ROWS then return nil end
                end
            elseif k == "sz" then p.size = tonumber(val)
            elseif k == "t" then p.t = unb36(val)
            elseif k == "id" then p.id = unesc(val)
            elseif k == "n" then p.name = P.cleanName(unesc(val))
            elseif k == "tk" then p.ticket = unesc(val)
            elseif k == "ds" then p.dest = unesc(val)
            end
        end
        if not (p.id and validSize(p.size) and p.t) then return nil end
        for _, r in ipairs(p.rows) do if r.g > p.size / P.GROUP then return nil end end
        out[#out + 1] = p
        if #out > P.MAX_PUBLISHED then return nil end
    end
    return out
end

local function validAuthor(a)
    return type(a) == "string" and a ~= "" and not a:find("[~%.:]") and S().memberFor(a) ~= nil
end
local function validValue(_, g, v)
    if g ~= "P" or #v > 8000 then return false end
    return P.decode(v) ~= nil
end

-- GF-031-A (GF-REVIEW-13 R13-36): the ledger is full (maxRecords): the record of
-- someone who left the guild goes first, else the oldest one of someone else.
-- Never mine. (Before, a full ledger refused every new author.)
local function evict(led, s)
    local me = S().selfAuthor()
    local roster = ns.Roster and ns.Roster.current and ns.Roster.current()
    local pick, pickT
    for a, recs in pairs(s.rec) do
        if a ~= me then
            local gone = roster and S().memberFor(a) == nil
            local t = recs.P and recs.P.t or 0
            if gone then pick = a; break end
            if not pickT or t < pickT or (t == pickT and a < pick) then pick, pickT = a, t end
        end
    end
    if not pick then return false end
    led:drop(pick, "P")
    return true
end

P.ledger = ns.Ledger.new({
    id = "raidplan", prefix = P.PREFIX, burst = 2, refill = 0.5, loginDelay = 40, maxRecords = 400,
    validAuthor = validAuthor, validGroup = function(g) return g == "P" end,
    validValue = validValue, selfAuthor = function() return S().selfAuthor() end,
    changeDelay = 1, evict = evict,
    onChange = function() P.version = (P.version or 0) + 1; if P.changed then pcall(P.changed) end end,
})

-- My record again from my plans with pub set.
-- The rows a published plan carries (people with an author id; guild members always have one).
function P.rows(plan)
    local n = 0
    for i = 1, plan.size do if plan.seats[i] and plan.seats[i].a then n = n + 1 end end
    for _, m in ipairs(plan.bench) do if m.a then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- GF-031-A (GF-REVIEW-13 R13-23): whose published plan. The plans are kept per
-- guild in the save file, which every character of the account shares, but a
-- published plan is in one character's record. plan.pubBy = the author that
-- published it. A plan published before this version has none: the character
-- whose record carries it takes it (P.reconcile); until then, or when no record
-- of mine has it, it is "?" (unknown: only a character that finds it in its own
-- record, or publishes it again, takes it). Older versions ignore pubBy.
---------------------------------------------------------------------------

function P.pubMine(plan)
    local me = S().selfAuthor()
    return plan ~= nil and plan.pub ~= nil and me ~= nil and plan.pubBy == me
end
-- Published by another character of this account (shown, not changed here).
function P.pubOther(plan)
    return plan ~= nil and plan.pub ~= nil and not P.pubMine(plan) and plan.pubBy ~= "?" and plan.pubBy ~= nil
end

-- My record, split into its plans: { { p = decoded, raw = text } }.
local function myRecord()
    local me = S().selfAuthor()
    local rec = me and P.ledger:get(me, "P")
    if not rec then return {} end
    local list = P.decode(rec.v) or {}
    local out, i = {}, 0
    for raw in str(rec.v):gmatch("[^/]+") do
        i = i + 1
        if list[i] then out[#out + 1] = { p = list[i], raw = raw } end
    end
    return out
end

-- A plan from a published copy (names and classes from the guild roster).
local function fromPublished(p, raw, id, me)
    local plan = { id = id, name = p.name ~= "" and p.name or ("規劃 " .. id), size = p.size, dest = p.dest,
        ticket = p.ticket, seats = {}, bench = {}, at = p.t, pub = p.t, pubV = raw, pubBy = me }
    for _, r in ipairs(p.rows) do
        local mm = S().memberFor(r.a)
        local m = { a = r.a, name = mm and ns.shortName(mm.name) or "?", class = mm and str(mm.classToken) or "",
            role = r.role }
        local placed = false
        if r.g > 0 then
            for i = (r.g - 1) * P.GROUP + 1, r.g * P.GROUP do
                if i <= plan.size and not plan.seats[i] then plan.seats[i] = m; placed = true; break end
            end
        end
        if not placed and #plan.bench < P.MAX_BENCH then plan.bench[#plan.bench + 1] = m end
    end
    return plan
end

-- Once per character and guild a session (and before my record is written):
--   * a published plan with no pubBy that my record carries is mine; one it does not carry is "?"
--   * a "?" plan my record carries is mine
--   * a plan in my record that is not here as mine (it was pushed out of the
--     10 by an older version, or another character of mine took the same
--     plan) comes back as a plan of its own, so it can be seen and withdrawn.
local reconciled = {}
function P.reconcile(force)
    local s = P.store()
    local me = S().selfAuthor()
    if not (s and me) then return 0 end
    local key = (ns.Sync and ns.Sync.guildKey and ns.Sync.guildKey() or "none") .. "|" .. me
    if reconciled[key] and not force then return 0 end
    reconciled[key] = true
    local inRecord = {}
    local recs = myRecord()
    for _, r in ipairs(recs) do inRecord[r.p.id] = r end
    for _, id in ipairs(s.order) do
        local plan = s.plans[id]
        if plan and plan.pub and (plan.pubBy == nil or plan.pubBy == "?") then
            plan.pubBy = inRecord[id] and me or "?"
        end
    end
    local n = 0
    for _, r in ipairs(recs) do
        local plan = s.plans[r.p.id]
        if not (plan and plan.pubBy == me) then
            local id = r.p.id
            if plan then id = "p" .. s.nextId; s.nextId = s.nextId + 1 end
            s.plans[id] = fromPublished(r.p, r.raw, id, me)
            table.insert(s.order, 1, id)
            n = n + 1
        end
    end
    if n > 0 then P.trim(s) end
    return n
end
function P.resetSession() for k in pairs(reconciled) do reconciled[k] = nil end end

-- My record again from the plans I published. All my published plans are one
-- record: a refused value would drop every one of them, so it is checked here
-- and the caller puts plan.pub back when it is refused.
local function writeMine()
    P.reconcile()
    local parts = {}
    for _, plan in ipairs(P.list()) do
        -- pubV: the plan as it was when published (edits since go out only on 更新發布).
        if P.pubMine(plan) then parts[#parts + 1] = plan.pubV or P.encodePlan(plan, plan.pub) end
    end
    local v = table.concat(parts, "/")
    local r = P.ledger:put("P", v)
    return r == "stored" or r == "same", r
end

-- How many plans I (this character) have published.
function P.publishedCount()
    P.reconcile()
    local n = 0
    for _, plan in ipairs(P.list()) do if P.pubMine(plan) then n = n + 1 end end
    return n
end

-- 發布 (the window asks first; the text says who will see what).
function P.publish(plan)
    if not plan then return nil end
    if not S().selfAuthor() then return nil, "self" end
    P.reconcile()
    if P.pubOther(plan) then return nil, "other" end
    if not P.pubMine(plan) and P.publishedCount() >= P.MAX_PUBLISHED then return nil, "full" end
    if P.rows(plan) > P.MAX_ROWS then return nil, "rows" end
    local before, beforeV, beforeBy = plan.pub, plan.pubV, plan.pubBy
    plan.pub = now()
    plan.pubV = P.encodePlan(plan, plan.pub)
    plan.pubBy = S().selfAuthor()
    local ok, r = writeMine()
    if not ok then plan.pub, plan.pubV, plan.pubBy = before, beforeV, beforeBy; return nil, "refused", r end
    return true
end

-- 撤回發布: published again without this plan (newest wins on every client).
-- Only the character that published it (its record carries it).
function P.withdraw(plan)
    if not (plan and plan.pub) then return false end
    P.reconcile()
    if not P.pubMine(plan) then
        if plan.pubBy == "?" then plan.pub, plan.pubV, plan.pubBy = nil, nil, nil; return true end -- in no record of mine
        return false, "other"
    end
    local before, beforeV, beforeBy = plan.pub, plan.pubV, plan.pubBy
    plan.pub, plan.pubV, plan.pubBy = nil, nil, nil
    local ok, r = writeMine()
    if not ok then plan.pub, plan.pubV, plan.pubBy = before, beforeV, beforeBy; return false, "refused", r end
    return true
end

-- GF-031-A (R13-23, R13-36): once a minute (Adventure.maintain): the plans of this
-- character, and the records of people who left the guild (their published
-- plans are no use to anyone now; nobody else needs them sent).
function P.maintain()
    P.reconcile()
    if not (ns.Roster and ns.Roster.current and ns.Roster.current()) then return end
    local me = S().selfAuthor()
    for _, a in ipairs(P.ledger:authors()) do
        if a ~= me and not S().memberFor(a) then P.ledger:drop(a, "P") end
    end
end

P.PUBLISH_WHY = {
    full = "最多同時發布 " .. P.MAX_PUBLISHED .. " 份。",
    self = "現在讀不到自己的角色，等一下再按。",
    rows = "人太多不能發布：排位加候補最多 " .. P.MAX_ROWS .. " 人，請先移掉一些候補。",
    refused = "沒有送出（資料不合規定）；之前發布的不受影響。",
    other = "這份規劃是這個帳號的另一個角色發布的，請用那個角色更新或撤回。", -- GF-031-A (R13-23)
}

-- Changed since published? (the window says 「已發布（有修改未發布）」)
function P.dirty(plan) return plan.pub ~= nil and (plan.at or 0) > plan.pub end

-- Plans of others that name me: { { author, leader name, plan name, group, role, dest, ticket, t } }.
-- A plan tied to a ticket counts only when its author leads that ticket (when
-- the ticket is known here); the author always owns the plan itself.
function P.forMe()
    local out = {}
    local me = S().selfAuthor()
    if not me then return out end
    local store = P.ledger:store(true)
    if not store then return out end
    for a, recs in pairs(store.rec) do
        local rec = recs.P
        if a ~= me and rec then
            local list = P.decode(rec.v) or {}
            for _, p in ipairs(list) do
                local ok = true
                if p.ticket and ns.Adventure and ns.Adventure.get then
                    local v = ns.Adventure.get(p.ticket)
                    if v and v.leader ~= a then ok = false end
                end
                if ok then
                    for _, r in ipairs(p.rows) do
                        if r.a == me then
                            local mm = S().memberFor(a)
                            out[#out + 1] = { author = a, by = mm and ns.shortName(mm.name) or "?", name = p.name,
                                group = r.g, role = r.role, dest = p.dest, ticket = p.ticket, t = p.t, size = p.size }
                        end
                    end
                end
            end
        end
    end
    table.sort(out, function(x, y) return (x.t or 0) > (y.t or 0) end)
    return out
end

-- 「第 3 隊　補」 / 「候補　輸出」
function P.myLine(e)
    local where = e.group == 0 and "候補" or ("第 " .. e.group .. " 隊")
    return where .. "　" .. (P.ROLE_NAME[e.role] or "")
end

P.UNDO_TEXT = {
    edit = "排位、職責、人數的修改都可以按「復原」退回（這次登入內最近 30 步）。",
    template = "套用範本可以「復原」；刪除範本先問，刪掉後這次登入內可以「還原刪除」。",
    publish = "發布可以「撤回發布」；已經看過的人看過了就收不回。",
    apply = "一鍵分組前會存原本的分組，可以「還原分組」（戰鬥外）。",
}

