-- XgRecipes (GF-035-H, docs/contracts/cross-guild.md §7, §14.6, §14.8, lane
-- X6): the artisans' recipes across guilds, on the cross-guild core
-- (CrossGuild.lua, X0) and the fixed recipe list (RecipeListData.lua, D1).
--
--   B  my recipe bitmap on the channel: per profession the list version lv,
--      the profession, one bit per recipe of the fixed list (6 bits a
--      character) and the recipes not on the list (ID differences, base 36).
--      Its heartbeat grows with the channel (the whole channel's recipe
--      traffic at most 0.5 messages a second; 15 minutes up to 450 people);
--      a newly learnt recipe goes within a second. cfg.recipes off: an empty
--      B (the core sends it), and receivers drop their copy.
--   G / g  opening an outside crafter asks him (whisper) for his whole list,
--      the names of his recipes not on the list and his services (taking
--      orders, fees). Not online: the cached or relayed copy, marked.
--   Y / Z  who can make it: one question every 30 s at most; a recipe someone
--      asked within 60 s uses those answers; a crafter answers after 1 to 5
--      seconds unless 10 have answered already.
--   U  an empty cache asks the buckets one by one (the core answers U).
--
-- Everything outside is kept in db.xg (rc.B by the core, rc.g here), never in
-- the guild's records. The guild's own recipe format (R<skill>, ID
-- differences) does not change; the bitmap is only used on the channel.
-- While the cross-guild switch is off nothing here sends, listens or shows:
-- the recipe page is as in 0.16.53 (tests/addon/gf035h_tests.lua).
-- NOT checked in game: offline tests only.

local _, ns = ...
local str = ns.str

local XR = {}
ns.XgRecipes = XR

local function XG() return ns.CrossGuild end
local function S() return ns.Share end
local function L() return ns.RecipeList end
local function b36(n) return ns.Share.b36(n) end
local function unb36(s) return ns.Share.unb36(s) end

-- 64 symbols for 6 bits, none of them escaped by XG.esc.
XR.ALPHA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
XR.KEEP = 14 * 86400        -- contract §7.5
XR.MAX_AUTHORS = 1000
XR.EXTRA_MAX = 300          -- recipes not on the list in one profession
XR.TARGET_RATE = 0.5        -- the whole channel's B, messages a second (§2.7)
XR.MIN_INTERVAL = 900       -- the B heartbeat with few people
XR.PEOPLE_WINDOW = 1800     -- who counts as being on the channel
XR.ASK_GAP = 30             -- Y: one question every 30 s (§7.3)
XR.ASK_REUSE = 60           -- the same recipe asked within 60 s: its answers
XR.Z_MIN, XR.Z_MAX, XR.Z_ENOUGH = 1, 5, 10
XR.ANSWER_KEEP = 600        -- a Z answer counts this long
XR.G_GAP = 60               -- G: the same crafter asked at most once a minute
XR.G_REPLY_GAP = 60         -- g: the same asker answered at most once a minute
XR.G_WAIT = 120             -- a g is taken only this long after my G
XR.G_MAX_BYTES = 600        -- a g whisper: three parts at most
XR.NAMES_MAX = 300
XR.BUCKET_GAP = 61          -- the bucket walk: one bucket a minute (the core allows one)
XR.FRESH = 600              -- 「剛回 Z 或 g」 counts as online this long

local mem
local function resetMem()
    mem = { lastAsk = nil, yHeard = {}, qRc = {}, myQ = {}, zCount = {}, answers = {}, answered = {},
        asked = {}, replied = {}, walk = nil, walkGen = 0 }
end
resetMem()
XR.version = 0
function XR.mem() return mem end
function XR.resetSession() mem.walkGen = (mem.walkGen or 0) + 1; resetMem() end

local function bump() XR.version = XR.version + 1 end

-- The switch is on (and not stopped for this session).
function XR.enabled()
    local X = XG()
    return X ~= nil and X.active() == true
end

---------------------------------------------------------------------------
-- The bitmap (pure)
---------------------------------------------------------------------------

-- One profession's item of B: "lv;skill;bitmap;extras".
function XR.encodeSkill(skill, ids, lv)
    local RL = L()
    skill = tonumber(skill)
    local n = RL.size(skill)
    local chars, seen, extra = {}, {}, {}
    local maxc = 0
    for _, id in ipairs(ids or {}) do
        id = tonumber(id)
        if id then
            local i = RL.index(skill, id)
            if i and i <= n then
                if not seen[i] then
                    seen[i] = true
                    local c = math.floor((i - 1) / 6) + 1
                    chars[c] = (chars[c] or 0) + 2 ^ ((i - 1) % 6)
                    if c > maxc then maxc = c end
                end
            else
                extra[#extra + 1] = id
            end
        end
    end
    local out = {}
    for c = 1, maxc do
        local v = chars[c] or 0
        out[c] = XR.ALPHA:sub(v + 1, v + 1)
    end
    return string.format("%d;%d;%s;%s", lv or RL.version, skill, table.concat(out), ns.Share.encodeIDs(extra)), #extra
end

-- An item of B (or g) as { l = lv, s = skill, b = bitmap, x = extras }; nil
-- when it is not one.
function XR.decodeItem(s)
    local lv, skill, bm, ex = str(s):match("^(%d+);(%d+);([%w%+/]*);([0-9a-z%.]*)$")
    lv, skill = tonumber(lv), tonumber(skill)
    if not (lv and skill and ns.Recipes and ns.Recipes.CRAFTS[skill]) then return nil end
    if lv < 1 or #bm > 200 then return nil end
    local ids = ns.Share.decodeIDs(ex)
    if not ids or #ids > XR.EXTRA_MAX then return nil end
    return { l = lv, s = skill, b = bm, x = ex }
end

-- The recipe IDs of a decoded item (sorted). The sender's list version: its
-- first n[lv] places only; a newer sender's extra places are not known here
-- and are skipped (contract §14.8). Cached by the item's text.
local idCache = setmetatable({}, { __mode = "v" })
function XR.idsOf(rec)
    if type(rec) ~= "table" then return {} end
    local key = string.format("%s;%s;%s;%s", tostring(rec.l), tostring(rec.s), str(rec.b), str(rec.x))
    local hit = idCache[key]
    if hit then return hit end
    local RL = L()
    local skill, lv = tonumber(rec.s), tonumber(rec.l) or 1
    local n = (lv <= RL.version) and RL.size(skill, lv) or RL.size(skill)
    local ids, seen = {}, {}
    local bm = str(rec.b)
    for c = 1, #bm do
        local p = XR.ALPHA:find(bm:sub(c, c), 1, true)
        local v = p and (p - 1) or 0
        for bit = 0, 5 do
            if v % 2 == 1 then
                local i = (c - 1) * 6 + bit + 1
                local id = i <= n and RL.idAt(skill, i) or nil
                if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
            end
            v = math.floor(v / 2)
        end
    end
    for _, id in ipairs(ns.Share.decodeIDs(str(rec.x)) or {}) do
        if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    table.sort(ids)
    idCache[key] = ids
    return ids
end

---------------------------------------------------------------------------
-- Mine
---------------------------------------------------------------------------

-- My recipes per profession, as the guild layer keeps them (R<skill>).
function XR.mine()
    local out = {}
    local Sh = S()
    local a = Sh and Sh.selfAuthor()
    if not (a and Sh.store and Sh.store()) or not ns.Recipes then return out end
    for skill in pairs(ns.Recipes.CRAFTS) do
        local ids = Sh.decoded(a, "R" .. skill)
        if type(ids) == "table" and #ids > 0 then out[skill] = ids end
    end
    return out
end

local function sortedSkills(t)
    local list = {}
    for skill in pairs(t) do list[#list + 1] = skill end
    table.sort(list)
    return list
end

-- B's items: one per profession I have recipes in.
function XR.items(onlySkill)
    local mine = XR.mine()
    local out = {}
    for _, skill in ipairs(sortedSkills(mine)) do
        if not onlySkill or onlySkill == skill then out[#out + 1] = (XR.encodeSkill(skill, mine[skill])) end
    end
    return out
end

-- H's recipe summary: "profession:count:hash,…" (contract §4, §14.1).
function XR.helloText()
    local mine = XR.mine()
    local t = {}
    for _, skill in ipairs(sortedSkills(mine)) do
        t[#t + 1] = string.format("%d:%d:%s", skill, #mine[skill], ns.Share.hash((XR.encodeSkill(skill, mine[skill]))))
    end
    return table.concat(t, ",")
end

-- A profession of mine that has this recipe (or makes this item), or nil.
function XR.knows(rc, it)
    local mine = XR.mine()
    for _, skill in ipairs(sortedSkills(mine)) do
        for _, id in ipairs(mine[skill]) do
            if rc and id == rc then return skill, id end
        end
    end
    if not rc and it and ns.Prices and ns.Prices.cachedReagents then
        for _, skill in ipairs(sortedSkills(mine)) do
            for _, id in ipairs(mine[skill]) do
                local r = ns.Prices.cachedReagents(id)
                if type(r) == "table" and r.output == it then return skill, id end
            end
        end
    end
    return nil
end

-- Learnt something (Recipes.scan stored a new list): B within a second.
function XR.mineChanged()
    if not XR.enabled() then return false end
    return XG().changed("B")
end

---------------------------------------------------------------------------
-- The B heartbeat grows with the channel (contract §2.7)
---------------------------------------------------------------------------

function XR.people()
    local x = XG() and XG().store(false)
    local n, now = 1, ns.now()
    for _, w in pairs((x and x.who) or {}) do
        if type(w) == "table" and now - (w.at or 0) < XR.PEOPLE_WINDOW then n = n + 1 end
    end
    return n
end

-- Seconds between my B heartbeats: everyone's B together at most
-- TARGET_RATE a second (n people, each B in parts messages).
function XR.interval()
    local parts = 1
    local X = XG()
    if X and X.snapshotText then
        local okCall, text = pcall(X.snapshotText, "B")
        if okCall and type(text) == "string" then parts = math.max(1, #(X.cut(text, "ffff") or { 1 })) end
    end
    return math.max(XR.MIN_INTERVAL, math.ceil(XR.people() * parts / XR.TARGET_RATE))
end

---------------------------------------------------------------------------
-- Receiving B (the core stores it in db.xg.rc.B)
---------------------------------------------------------------------------

local function store(create)
    local X = XG()
    local x = X and X.store(create)
    if not x then return nil end
    if create and type(x.rc.g) ~= "table" then x.rc.g = {} end
    return x
end

function XR.redraw()
    local R = ns.Recipes
    if not (R and R.refresh and ns.Framework and ns.Framework.isModuleShown("recipes")) then return end
    ns.coalesce("xg-recipes-page", 1, function()
        if ns.Framework.isModuleShown("recipes") then R.refresh() end
    end)
end

local function onData(author, msg)
    bump()
    if not msg.relayed then
        -- An empty B (cfg.recipes off there): his whole list goes, the full copy too.
        local x = store(false)
        local e = x and x.rc.B and x.rc.B[author]
        if e and next(e.items or {}) == nil and x.rc.g then x.rc.g[author] = nil end
    end
    XR.redraw()
end

---------------------------------------------------------------------------
-- G / g: the whole list from the crafter himself (contract §7.2)
---------------------------------------------------------------------------

-- My services for g: "s<skill>:<taking orders 1/0>:<fee b36>:<含料 1/0>" and
-- "r<recipe b36>:<fee b36>:<含料 1/0>", "," between.
function XR.svcText(skills)
    local O = ns.Orders
    local a = S() and S().selfAuthor()
    if not (O and a and O.services) then return "" end
    local okCall, sv = pcall(O.services, a)
    if not okCall or type(sv) ~= "table" then return "" end
    local guid = ns.Data and ns.Data.player().guid
    local t = {}
    local want = {}
    for _, skill in ipairs(skills) do
        want[skill] = true
        local fee, mats = O.feeOf(sv, skill, nil)
        t[#t + 1] = string.format("s%d:%d:%s:%d", skill, O.isActive(guid, skill) and 1 or 0,
            fee ~= nil and b36(fee) or "", mats and 1 or 0)
    end
    local recipes = {}
    for rid, fee in pairs(sv.recipeFees or {}) do
        local skill = (sv.recipeSkill or {})[rid]
        if tonumber(rid) and fee ~= nil and (not skill or want[skill]) then recipes[#recipes + 1] = tonumber(rid) end
    end
    table.sort(recipes)
    for _, rid in ipairs(recipes) do
        t[#t + 1] = string.format("r%s:%s:%d", b36(rid), b36(sv.recipeFees[rid]), (sv.recipeMats or {})[rid] and 1 or 0)
    end
    return table.concat(t, ",")
end

function XR.parseSvc(s)
    local out = { s = {}, r = {} }
    local n = 0
    for _, e in ipairs(XG().split(str(s), ",")) do
        n = n + 1
        if n > XR.NAMES_MAX then break end
        local sk, a, fee, m = e:match("^s(%d+):([01]):([0-9a-z]*):([01])$")
        if sk then
            out.s[tonumber(sk)] = { a = a == "1", fee = fee ~= "" and unb36(fee) or nil, m = m == "1" }
        else
            local rid, rfee, rm = e:match("^r([0-9a-z]+):([0-9a-z]+):([01])$")
            if rid and unb36(rid) then out.r[unb36(rid)] = { fee = unb36(rfee), m = rm == "1" } end
        end
    end
    return out
end

-- Ask an outside crafter for his whole list (on opening him).
function XR.open(author, skill)
    if not (XR.enabled() and author) then return false, "off" end
    local X = XG()
    if X.isMe(author) or X.sameGuild(author) then return false, "guild" end
    local now = ns.now()
    if mem.asked[author] and now - mem.asked[author] < XR.G_GAP then return false, "wait" end
    if not X.lastHeard(author) then return false, "unheard" end
    mem.asked[author] = now
    return X.send("G", { skill and tostring(skill) or "" }, { to = author, whisper = true, prio = "recipe" })
end

local function namesText(ids, room)
    local t, used = {}, 0
    for _, id in ipairs(ids) do
        local name = ns.Recipes and ns.Recipes.knownName and ns.Recipes.knownName(id)
        if name then
            local e = b36(id) .. "=" .. XG().esc(name)
            if used + #e + 1 > room then break end
            t[#t + 1] = e
            used = used + #e + 1
        end
    end
    return table.concat(t, ",")
end

-- The g fields for a G (the profession asked, or all).
function XR.replyFields(skill)
    local mine = XR.mine()
    local items, skills, extra = {}, {}, {}
    for _, sk in ipairs(sortedSkills(mine)) do
        if not skill or skill == sk then
            items[#items + 1] = (XR.encodeSkill(sk, mine[sk]))
            skills[#skills + 1] = sk
            for _, id in ipairs(mine[sk]) do
                local i = L().index(sk, id)
                if not i then extra[#extra + 1] = id end
            end
        end
    end
    local it, svc = table.concat(items, "^"), XR.svcText(skills)
    local room = XR.G_MAX_BYTES - #it - #svc - 40
    return { it, svc, room > 0 and namesText(extra, room) or "" }
end

local function onG(msg)
    if not XG().get("recipes") then return false, "recipes-off" end
    if not msg.to then return false, "no-to" end
    if msg.class == "g" then return false, "same-guild" end
    local now = ns.now()
    if mem.replied[msg.author] and now - mem.replied[msg.author] < XR.G_REPLY_GAP then return false, "wait" end
    local skill = tonumber(msg.fields[1] or "")
    local fields = XR.replyFields(skill)
    if fields[1] == "" then return false, "nothing" end
    mem.replied[msg.author] = now
    XG().send("g", fields, { to = msg.author, whisper = true, prio = "recipe" })
    return true, "ok"
end

local function onReply(msg)
    if not msg.to then return false, "no-to" end
    local now = ns.now()
    local a = msg.author
    if not (mem.asked[a] and now - mem.asked[a] < XR.G_WAIT) then return false, "unasked" end
    if msg.class == "g" then return false, "same-guild" end
    local items = {}
    for _, s in ipairs(XG().split(msg.fields[1] or "", "^")) do
        local rec = XR.decodeItem(s)
        if rec then items[rec.s] = rec end
    end
    local names, n = {}, 0
    for _, e in ipairs(XG().split(msg.fields[3] or "", ",")) do
        local id, name = e:match("^([0-9a-z]+)=(.+)$")
        id = id and unb36(id)
        if id and n < XR.NAMES_MAX then
            n = n + 1
            names[id] = ns.cleanText(XG().unesc(name), 80)
        end
    end
    local x = store(true)
    x.rc.g[a] = { at = now, items = items, svc = XR.parseSvc(msg.fields[2] or ""), names = names }
    mem.answered[a] = now
    bump()
    XR.redraw()
    return true, "ok"
end

---------------------------------------------------------------------------
-- Y / Z: who can make it (contract §7.3)
---------------------------------------------------------------------------

-- Ask the channel who can make recipe rc (or item it). Returns true, or
-- false and why ("off", "reuse": someone asked within 60 s, "wait").
function XR.ask(rc, it)
    if not XR.enabled() then return false, "off" end
    rc, it = tonumber(rc), tonumber(it)
    if not (rc or it) then return false, "bad" end
    local now = ns.now()
    local k = rc or ("i" .. it)
    if mem.yHeard[k] and now - mem.yHeard[k] < XR.ASK_REUSE then return false, "reuse" end
    if mem.lastAsk and now - mem.lastAsk < XR.ASK_GAP then return false, "wait" end
    mem.lastAsk, mem.yHeard[k] = now, now
    local qid = b36(XG().random(1, 0xFFFFFF))
    mem.myQ[qid] = rc
    if rc then mem.qRc[qid] = rc end
    return XG().send("Y", { qid, rc and b36(rc) or "", it and b36(it) or "" }, { prio = "recipe" })
end

local function onY(msg)
    local qid = msg.fields[1] or ""
    if not qid:match("^[0-9a-z]+$") or #qid > 8 then return false, "malformed" end
    local rc, it = unb36(msg.fields[2] or ""), unb36(msg.fields[3] or "")
    if not (rc or it) then return false, "malformed" end
    local now = ns.now()
    mem.yHeard[rc or ("i" .. it)] = now
    if rc then mem.qRc[qid] = rc end
    mem.zCount[qid] = mem.zCount[qid] or 0
    if msg.class == "g" then return true, "guild" end -- they have my recipes from the guild
    if not XG().get("recipes") then return true, "recipes-off" end
    local skill, id = XR.knows(rc, it)
    if not skill then return true, "cannot" end
    local asker, gen = msg.author, mem.walkGen
    ns.after(XG().random(XR.Z_MIN, XR.Z_MAX), function()
        if gen ~= mem.walkGen or not XR.enabled() or not XG().get("recipes") then return end
        if (mem.zCount[qid] or 0) >= XR.Z_ENOUGH then return end
        local O, guid = ns.Orders, ns.Data.player().guid
        local fee = O and O.feeFor(guid, skill, id) or nil
        local active = O and O.isActive(guid, skill) or false
        XG().send("Z", { XG().esc(asker), qid, b36(id), active and "1" or "0", fee ~= nil and b36(fee) or "" },
            { prio = "recipe" })
    end)
    return true, "ok"
end

-- Z goes to the whole channel (not "@asker": the others count the answers
-- and reuse them within 60 s); the asker is its first field.
local function onZ(msg)
    local qid = msg.fields[2] or ""
    if qid == "" then return false, "malformed" end
    mem.zCount[qid] = (mem.zCount[qid] or 0) + 1
    local rc = unb36(msg.fields[3] or "") or mem.qRc[qid]
    if not rc then return true, "unknown" end
    if msg.class == "g" then return true, "guild" end
    local list = mem.answers[rc] or {}
    mem.answers[rc] = list
    list[msg.author] = { at = ns.now(), a = msg.fields[4] == "1", fee = unb36(msg.fields[5] or "") }
    mem.answered[msg.author] = ns.now()
    bump()
    XR.redraw()
    return true, "ok"
end

---------------------------------------------------------------------------
-- Buckets (contract §7.4): an empty cache asks bucket after bucket
---------------------------------------------------------------------------

function XR.cacheCount()
    local x = store(false)
    local n = 0
    for _, e in pairs((x and x.rc.B) or {}) do
        if next(e.items or {}) ~= nil then n = n + 1 end
    end
    return n
end

-- Buckets still missing: those of people whose H said they have recipes
-- (a summary) but whose B is not here. Sorted.
function XR.missingBuckets()
    local X = XG()
    local x = store(false)
    if not x then return {} end
    local have, set = x.rc.B or {}, {}
    for k, w in pairs(x.who or {}) do
        local e = have[k]
        if type(w) == "table" and w.rs and w.rs ~= "" and not (e and next(e.items or {}) ~= nil)
            and not X.sameGuild(k) and not X.isMe(k) and not X.isBlack(k) then
            set[X.bucketOf(k)] = true
        end
    end
    local list = {}
    for b in pairs(set) do list[#list + 1] = b end
    table.sort(list)
    return list
end

-- An empty cache when the channel is joined: wait for the answers to the
-- core's Q (WALK_DELAY), then ask, one a minute, the buckets of the crafters
-- heard (their H carried a recipe summary) whose B is still missing; at most
-- U_BUCKETS asks. Nobody missing: nothing is sent.
XR.WALK_DELAY = 30
function XR.startWalk()
    if mem.walk or not XR.enabled() or XR.cacheCount() > 0 then return false end
    mem.walk = 0
    local gen = mem.walkGen
    local function step()
        if gen ~= mem.walkGen or not XR.enabled() or mem.walk == nil or mem.walk >= XG().U_BUCKETS then return end
        mem.tried = mem.tried or {}
        local k
        for _, b in ipairs(XR.missingBuckets()) do if not mem.tried[b] then k = b; break end end
        if k == nil then return end -- nobody missing (or every such bucket asked once): done
        mem.tried[k] = true
        XG().requestBucket(k) -- refused when someone asked it within 10 minutes: their answers count
        mem.walk = mem.walk + 1
        ns.after(XR.BUCKET_GAP, step)
    end
    ns.after(XR.WALK_DELAY, step)
    return true
end

---------------------------------------------------------------------------
-- What the page shows: every outside crafter per profession and recipe
---------------------------------------------------------------------------

local cache = {}

-- A recipe's skill when only its ID is known (a Z of someone else's question).
function XR.skillOf(rc)
    for _, skill in ipairs(L().skills()) do
        if L().index(skill, rc) then return skill end
    end
    return ns.Recipes and ns.Recipes.skillOfRecipe and ns.Recipes.skillOfRecipe(rc) or nil
end

function XR.isOnline(author)
    local t = mem.answered[author]
    if t and ns.now() - t < XR.FRESH then return true end
    return XG().online(author) == true
end

-- { [skill] = { recipes = { [id] = { member… } } } }; member = { name, key,
-- outside = true, online, relayed, by, at, full, z }. Rebuilt when data came
-- in, or once a minute (who is online).
function XR.outside()
    local stamp = XR.version .. ":" .. math.floor(ns.now() / 60)
    if cache.stamp == stamp then return cache.out end
    local X = XG()
    local out, byAuthor = {}, {}
    for _, it in ipairs(X.items("B", { filter = true })) do
        if not X.isMe(it.author) then
            local e = byAuthor[it.author]
            if not e then
                e = { author = it.author, relayed = it.relayed, by = it.byShort, byKey = it.by, at = it.at, recs = {} }
                byAuthor[it.author] = e
            end
            e.recs[tonumber(it.id)] = it.rec
        end
    end
    local x = store(false)
    for a, g in pairs((x and x.rc.g) or {}) do
        if type(g) == "table" and X.passes(a) and not X.isMe(a) and not X.sameGuild(a) then
            local e = byAuthor[a]
            if not e or e.relayed or (g.at or 0) >= (e.at or 0) then
                e = { author = a, at = g.at, recs = {} }
                for skill, rec in pairs(g.items or {}) do e.recs[tonumber(skill)] = rec end
                byAuthor[a] = e
            end
            e.full = g
        end
    end
    local function memberOf(e, skill)
        e.m = e.m or {}
        local m = e.m[skill]
        if not m then
            m = { name = X.short(e.author), key = e.author, outside = true, relayed = e.relayed == true, by = e.by, byKey = e.byKey,
                at = e.at, full = e.full, online = (not e.relayed) and XR.isOnline(e.author) or false }
            e.m[skill] = m
        end
        return m
    end
    local function add(skill, id, m)
        local p = out[skill]
        if not p then p = { recipes = {} }; out[skill] = p end
        local list = p.recipes[id]
        if not list then list = {}; p.recipes[id] = list end
        for _, o in ipairs(list) do if o.key == m.key then return end end
        list[#list + 1] = m
    end
    for _, e in pairs(byAuthor) do
        for skill, rec in pairs(e.recs) do
            local m = memberOf(e, skill)
            for _, id in ipairs(XR.idsOf(rec)) do add(skill, id, m) end
        end
    end
    -- Who answered 「我會做」 lately (they may not have a B here yet).
    local now = ns.now()
    for rc, list in pairs(mem.answers) do
        local skill = XR.skillOf(rc)
        for a, z in pairs(list) do
            if skill and now - z.at < XR.ANSWER_KEEP and X.passes(a) and not X.isMe(a) and not X.sameGuild(a) then
                local e = byAuthor[a] or { author = a, at = z.at, recs = {} }
                byAuthor[a] = e
                local m = memberOf(e, skill)
                m.relayed, m.by, m.byKey, m.online = false, nil, nil, true
                m.z = m.z or {}
                m.z[rc] = z
                add(skill, rc, m)
            end
        end
    end
    cache = { stamp = stamp, out = out }
    return out
end

-- Contract §7.6: online (just answered Z or g, or heard in 5 minutes), then
-- last heard (newest first), then relayed.
function XR.rank(m)
    if m.relayed then return 2 end
    if m.online then return 0 end
    return 1
end
function XR.sortMembers(list)
    table.sort(list, function(a, b)
        local ra, rb = XR.rank(a), XR.rank(b)
        if ra ~= rb then return ra < rb end
        if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
        return tostring(a.key) < tostring(b.key)
    end)
    return list
end

-- Taking orders / fee of an outside crafter for a recipe (from his g or Z).
function XR.isActive(m, skill)
    if m.z then for _, z in pairs(m.z) do if z.a then return true end end end
    local s = m.full and m.full.svc and m.full.svc.s and m.full.svc.s[tonumber(skill)]
    return s ~= nil and s.a == true
end
function XR.feeOf(m, skill, id)
    local z = m.z and m.z[id]
    if z and z.fee ~= nil then return z.fee, nil end
    local svc = m.full and m.full.svc
    if svc then
        local r = svc.r and svc.r[id]
        if r then return r.fee, r.m end
        local s = svc.s and svc.s[tonumber(skill)]
        if s and s.fee ~= nil then return s.fee, s.m end
    end
    return nil, nil
end

-- The name of a recipe: the client's, else the crafter's (g), else 「配方 #id」.
function XR.recipeName(id, members)
    local R = ns.Recipes
    local known = R and R.knownName and R.knownName(id)
    if known then return known end
    for _, m in ipairs(members or {}) do
        local n = m.full and m.full.names and m.full.names[id]
        if n and n ~= "" then return n end
    end
    return R and R.name(id) or ("配方 #" .. tostring(id))
end

-- The scope filter of the page (D-031 B): "g" only the guild, "a" all, "x"
-- only outside. Saved in db.xg.cfg.rcScope.
XR.SCOPES = {
    { value = "g", text = "只看公會" },
    { value = "a", text = "全部" },
    { value = "x", text = "只看外面" },
}
function XR.scope()
    local v = XG() and XG().get("rcScope")
    if v == "g" or v == "x" then return v end
    return "a"
end
function XR.setScope(v)
    if v ~= "g" and v ~= "x" then v = "a" end
    XG().set("rcScope", v)
    bump()
    return v
end

local function mineSets()
    local out = {}
    for skill, ids in pairs(XR.mine()) do
        local set = {}
        for _, id in ipairs(ids) do set[id] = true end
        out[skill] = set
    end
    return out
end

-- Professions with outside recipes (the page's 專業 list, when not only the guild).
function XR.skills()
    if not XR.enabled() or XR.scope() == "g" then return {} end
    return sortedSkills(XR.outside())
end

-- The page's rows with the outside crafters added (after the guild's, in the
-- §7.6 order), or only the outside ones ("x"). rows as Recipes.rowsFor made
-- them; the same opts. Unchanged while the switch is off or the scope is "g".
function XR.mergeRows(rows, skills, query, opts, onlyGuid)
    if not XR.enabled() or onlyGuid then return rows end
    local scope = XR.scope()
    if scope == "g" then return rows end
    opts = opts or {}
    if opts.who == "none" then return rows end
    local R = ns.Recipes
    local out = XR.outside()
    local q = ns.keyName(query or "")
    local use = q ~= "" and R.parseUse and R.parseUse(query) or nil
    local mine = mineSets()
    local result, byKey = {}, {}
    if scope == "a" then
        for _, r in ipairs(rows) do result[#result + 1] = r; byKey[r.skill .. ":" .. r.id] = r end
    end
    for _, skill in ipairs(skills or {}) do
        local p = out[skill]
        for id, members in pairs(p and p.recipes or {}) do
            local name = XR.recipeName(id, members)
            local nameMatch = q == "" or ns.keyName(name):find(q, 1, true) ~= nil
                or (use ~= nil and R.usageMatch(id, name, use)) -- GF-036-A: 用途搜尋
            local list = {}
            for _, m in ipairs(members) do
                local keep = (nameMatch or R.crafterKey(m.name):find(q, 1, true) ~= nil)
                    and (not opts.online or m.online)
                    and (not opts.active or XR.isActive(m, skill))
                if keep then list[#list + 1] = m end
            end
            if #list > 0 then
                XR.sortMembers(list)
                local k = skill .. ":" .. id
                local row = byKey[k]
                if row then
                    for _, m in ipairs(list) do row.crafters[#row.crafters + 1] = m end
                    row.xg = true
                else
                    local isMine = (mine[skill] and mine[skill][id]) or false
                    if opts.who ~= "mine" or isMine then
                        row = { id = id, name = name, crafters = list, mine = isMine, skill = skill, xg = true,
                            byName = (not nameMatch) or nil }
                        if not opts.fee or R.feeMatches(R.rowFee(row), opts.fee) then
                            result[#result + 1] = row
                            byKey[k] = row
                        end
                    end
                end
            end
        end
    end
    table.sort(result, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        if a.id ~= b.id then return a.id < b.id end
        return a.skill < b.skill
    end)
    return result
end

---------------------------------------------------------------------------
-- One outside crafter in the detail pane
---------------------------------------------------------------------------

-- 「3 小時前」 from a local time (db.xg keeps ns.now()).
function XR.agoText(t)
    if type(t) ~= "number" then return "時間不明" end
    local d = ns.now() - t
    if d < 60 then return "剛剛" end
    if d < 3600 then return math.floor(d / 60) .. " 分鐘前" end
    if d < 86400 then return math.floor(d / 3600) .. " 小時前" end
    return math.floor(d / 86400) .. " 天前"
end

-- The words after the name: the fee when known, and where the list is from
-- (contract §7.2: 「最後聽到：○ 前」 or 「轉述」).
function XR.sourceText(m)
    if m.relayed then return "轉述" .. (m.by and ("（" .. m.by .. "）") or "") end
    if m.online then return "在線" end
    return "最後聽到：" .. XR.agoText(m.at)
end
function XR.memberLine(m, skill, id)
    local fee, mats = XR.feeOf(m, skill, id)
    local feeText = fee ~= nil and ns.OrdersUI and ns.OrdersUI.feeText(fee, mats == true) or nil
    return (feeText and (feeText .. "、") or "") .. XR.sourceText(m)
end

-- The output item of a recipe when the cache knows it (never asks).
local function outputOf(id)
    local r = ns.Prices and ns.Prices.cachedReagents and ns.Prices.cachedReagents(id)
    return type(r) == "table" and r.output or nil
end

-- An order across guilds: to crafter m (an outside member), or to everyone
-- who can make it (m nil). Opens X3's Orders.openNew when it is there; this
-- branch does not have it yet, so the existing order window opens (to the
-- guild's crafters, not designated to an outside one) — see the notes.
function XR.order(data, m)
    if not data then return nil end
    local O = ns.Orders
    if O and type(O.openNew) == "function" then
        return O.openNew({ rc = data.id, it = outputOf(data.id), sk = data.skill, cf = m and m.key or nil, scope = "x" })
    end
    local guild = {}
    for _, c in ipairs(data.crafters or {}) do if not c.outside then guild[#guild + 1] = c end end
    return ns.OrdersUI.openOrder({ recipe = data.id, skill = data.skill, crafters = guild })
end

---------------------------------------------------------------------------
-- Diagnostics (contract §14.8): how much of my recipes the list covers.
---------------------------------------------------------------------------

function XR.coverage()
    local on, off, names = 0, 0, {}
    local mine = XR.mine()
    for _, skill in ipairs(sortedSkills(mine)) do
        for _, id in ipairs(mine[skill]) do
            if L().index(skill, id) then on = on + 1
            else
                off = off + 1
                if #names < 5 then names[#names + 1] = ns.Recipes.name(id) end
            end
        end
    end
    return on, off, names
end
function XR.diagText()
    if not L() then return "配方清單：未載入" end
    local on, off, names = XR.coverage()
    return string.format("配方清單 v%d：清單上 %d 個、清單外 %d 個", L().version, on, off)
        .. (#names > 0 and ("（" .. table.concat(names, "、") .. "）") or "")
end

---------------------------------------------------------------------------
-- Registering with the core (nothing happens while the switch is off)
---------------------------------------------------------------------------

function XR.register()
    local X = XG()
    if not X then return false end
    local defB = {
        snapshot = function() return XR.items() end,
        parse = function(s)
            local rec = XR.decodeItem(s)
            if not rec then return nil end
            return tostring(rec.s), rec, ns.now() + XR.KEEP
        end,
        onData = onData,
        prio = "recipe", relay = true, store = "rc", maxAuthors = XR.MAX_AUTHORS, keep = XR.KEEP,
        hello = function() return XR.helloText() end,
    }
    -- The heartbeat is read by the core each minute: it follows the channel's size.
    setmetatable(defB, { __index = function(_, k) if k == "interval" then return XR.interval() end end })
    X.register("B", defB)
    X.register("G", { whisper = true, prio = "recipe", onMessage = onG })
    X.register("g", { whisper = true, prio = "recipe", onMessage = onReply })
    X.register("Y", { prio = "recipe", onMessage = onY })
    X.register("Z", { prio = "recipe", onMessage = onZ })
    X.on("state", function(s) if s == "ok" then XR.startWalk() end end)
    X.on("cfg", function(k)
        bump()
        if k == "on" or k == "recipes" or k == "filter" then XR.redraw() end
    end)
    return true
end
XR.register()
