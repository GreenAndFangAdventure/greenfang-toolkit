-- Recipes (GF-001-D10 phase 2, D-013/D-014): reads this character's learned
-- recipes from its own profession window, shares them as R<skillLineID>
-- records (Share.lua), and shows the guild's recipes on the 「配方」 page.
--
-- Reading (docs/research/recipe-sharing-design.md §0, §2a, §3d; GuildForge on
-- Forever): C_TradeSkillUI.GetAllRecipeIDs() lists learned AND unlearned
-- recipes, so only info.learned counts; the list loads after the window
-- opens (read again at 2 s and 5 s); window filters can hide recipes, so a
-- smaller subset never replaces the saved list (GF-047-A: except recipes the
-- window lists as not learned); someone else's window (linked / guild /
-- guild member / NPC) is never read.

local _, ns = ...
local str = ns.str
local Share = ns.Share

local Recipes = {}
ns.Recipes = Recipes

-- Professions that have recipes (mining = its smelting window).
Recipes.CRAFTS = { [164] = true, [165] = true, [197] = true, [202] = true, [171] = true,
    [333] = true, [185] = true, [129] = true, [186] = true }
Recipes.READ_AGAIN = { 2, 5 }

-- Professions whose window had a filter on this session, so the saved list
-- was kept (GF-001-D19: no chat message; shown in 「同步與診斷」).
local skippedFiltered = {}

local function T() return C_TradeSkillUI end

-- Whose window is open (GF-047-A): "own", or why it is not read: "linked",
-- "guild", "guildMember", "npc" (Blizzard's Professions.InLocalCraftingMode
-- counts these four as not mine), "changing" (the game is switching windows:
-- flags and list may belong to different ones; Blizzard's window waits too),
-- "loading", "none".
local FOREIGN = { { "IsTradeSkillLinked", "linked" }, { "IsTradeSkillGuild", "guild" },
    { "IsTradeSkillGuildMember", "guildMember" }, { "IsNPCCrafting", "npc" }, { "IsDataSourceChanging", "changing" } }
--
-- GF-057-A (owner's save 2026-12-27: a member with enchanting 12/75 shared
-- 132 enchanting recipes, up to 附魔武器 - 十字軍): two more checks, so that
-- only a window that is really mine is read even when the flags above say
-- nothing:
--   "closed"    the window was closed (TRADE_SKILL_CLOSE). The reads 2 s and
--               5 s after opening used to run anyway, on whatever the client
--               still held. Blizzard's window reads only while it is shown.
--   "notMine"   I do not have that profession at all (my GetProfessions).
--   "otherRank" the window's skill level is not mine: someone else's window
--               (a linked profession shows the linker's level and recipes).
-- Both only when my own profession list is readable; else as before.
Recipes.RANK_SLACK = 2
Recipes.windowOpen = nil -- nil = no window event seen yet (then the flags alone decide)
local rankNote -- { window = level, mine = rank } of the last "otherRank"

function Recipes.windowShown(shown) Recipes.windowOpen = shown and true or false end

-- nil when the window may be mine; else "notMine" / "otherRank".
function Recipes.ownCheck()
    local t = T()
    if type(t) ~= "table" or type(t.GetBaseProfessionInfo) ~= "function" then return nil end
    local info = ns.call(t.GetBaseProfessionInfo)
    local skill = type(info) == "table" and ns.num(info.professionID) or nil
    if not (skill and Recipes.CRAFTS[skill]) then return nil end
    local Data = ns.Data
    local mine = Data and Data.ownProfessionsDetailed and Data.ownProfessionsDetailed()
    if type(mine) ~= "table" or #mine == 0 then return nil end
    local found, rank, unsure = false, nil, (Data.unreadableProfessions or 0) > 0
    for _, p in ipairs(mine) do
        local id = tonumber(p.skillLineID)
        if id == nil then unsure = true end
        if id == skill then found, rank = true, tonumber(p.rank) end
    end
    if not found then return (not unsure) and "notMine" or nil end
    local level = ns.num(info.skillLevel)
    if rank and rank > 0 and level and level > 0 then
        local mod = ns.num(info.skillModifier) or 0
        if math.abs(level - rank) > Recipes.RANK_SLACK and math.abs(level + mod - rank) > Recipes.RANK_SLACK then
            rankNote = { window = level, mine = rank }
            return "otherRank"
        end
    end
    return nil
end

function Recipes.windowKind()
    local t = T()
    if type(t) ~= "table" then return "none" end
    for _, f in ipairs(FOREIGN) do
        if type(t[f[1]]) == "function" and ns.call(t[f[1]]) == true then return f[2] end
    end
    if type(t.IsTradeSkillReady) == "function" and ns.call(t.IsTradeSkillReady) == false then return "loading" end
    if Recipes.windowOpen == false then return "closed" end -- GF-057-A
    return Recipes.ownCheck() or "own"
end

-- True only for this character's own profession window.
function Recipes.isOwnWindow() return Recipes.windowKind() == "own" end

-- skillLineID of the open window, or nil.
function Recipes.openSkillLine()
    local t = T()
    if type(t) ~= "table" or type(t.GetBaseProfessionInfo) ~= "function" then return nil end
    local info = ns.call(t.GetBaseProfessionInfo)
    local id = type(info) == "table" and ns.num(info.professionID) or nil
    if id and Recipes.CRAFTS[id] then return id end
    return nil
end

---------------------------------------------------------------------------
-- Which profession a recipe belongs to (GF-001-D21)
---------------------------------------------------------------------------
-- 0.9.5 in game: with 專業 = 烹飪 the page listed first aid and smelting
-- recipes too. GetAllRecipeIDs() in the open window also returns recipes of
-- the character's other professions, and every learned one was stored under
-- the open profession. Each recipe is now checked, when reading the window
-- and when building the page (records shared by 0.9.0 to 0.9.5 carry the
-- mixed lists). Unknown (the client does not say) = keep.

local recipeSkillCache = {}

local function craftOf(...)
    for i = 1, select("#", ...) do
        local id = ns.num((select(i, ...)))
        if id and Recipes.CRAFTS[id] then return id end
    end
    return nil
end

-- skillLineID of a recipe, or nil when the client does not say.
function Recipes.skillOfRecipe(id)
    local cached = recipeSkillCache[id]
    if cached then return cached end
    local t = T()
    if type(t) ~= "table" then return nil end
    local skill
    if type(t.GetProfessionInfoByRecipeID) == "function" then
        local info = ns.call(t.GetProfessionInfoByRecipeID, id)
        if type(info) == "table" then skill = craftOf(info.parentProfessionID, info.professionID) end
    end
    if not skill and type(t.GetTradeSkillLineForRecipe) == "function" then
        local ok, a, _, c = pcall(t.GetTradeSkillLineForRecipe, id)
        if ok then skill = craftOf(c, a) end
    end
    if skill then recipeSkillCache[id] = skill end
    return skill
end

-- true / false when the client can tell whether recipe id is in skill; nil
-- when it cannot.
function Recipes.inSkill(id, skill)
    local known = Recipes.skillOfRecipe(id)
    if known then return known == skill end
    local t = T()
    if type(t) == "table" and type(t.IsRecipeInSkillLine) == "function" then
        local r = ns.call(t.IsRecipeInSkillLine, id, skill)
        if type(r) == "boolean" then return r end
    end
    return nil
end

-- Can this client tell at all? (Checked once per index build.)
function Recipes.canTellSkill()
    local t = T()
    return type(t) == "table" and (type(t.GetProfessionInfoByRecipeID) == "function"
        or type(t.GetTradeSkillLineForRecipe) == "function" or type(t.IsRecipeInSkillLine) == "function")
end

-- ids without the ones the client says belong to another profession.
function Recipes.onlySkill(ids, skill)
    if not Recipes.canTellSkill() then return ids end
    local out = {}
    for _, id in ipairs(ids) do
        if Recipes.inSkill(id, skill) ~= false then out[#out + 1] = id end
    end
    return out
end

-- Learned recipe IDs in the open window (sorted), or nil when not readable;
-- then how many the window lists and the set it lists as NOT learned (GF-047-A).
function Recipes.readOpen()
    local t = T()
    if type(t) ~= "table" or type(t.GetAllRecipeIDs) ~= "function" or type(t.GetRecipeInfo) ~= "function" then
        return nil
    end
    local all = ns.call(t.GetAllRecipeIDs)
    if type(all) ~= "table" then return nil end
    local ids, unlearned = {}, {}
    for _, id in ipairs(all) do
        local info = ns.call(t.GetRecipeInfo, id)
        local rid = type(info) == "table" and (ns.num(info.recipeID) or ns.num(id)) or nil
        if rid and info.learned == true then ids[#ids + 1] = rid
        elseif rid and info.learned == false then unlearned[rid] = true end
    end
    for _, id in ipairs(ids) do unlearned[id] = nil end
    table.sort(ids)
    return ids, #all, unlearned
end

local function isSubset(small, big)
    local set = {}
    for _, id in ipairs(big) do set[id] = true end
    for _, id in ipairs(small) do if not set[id] then return false end end
    return true
end

---------------------------------------------------------------------------
-- GF-047-A: recipes leave the list again
---------------------------------------------------------------------------
-- Before, the saved list only ever grew, so a wrong entry stayed for good.
-- Now a saved recipe that my own window lists with learned = false is taken
-- out, but only after the window said so for DROP_AFTER seconds without a
-- break (the reads are at 0, 2 and 5 s; a half-loaded list must not remove
-- anything). A recipe the window does not list at all stays, as before. The
-- members get the shorter list like any other change; a recipe the game calls
-- learned later is added again at the next read.
Recipes.DROP_AFTER, Recipes.DROP_GAP = 4, 4
local doubts = {}   -- [skill] = { last = time, first = { [id] = time } }
local readNotes = {} -- [skill] = the last read of my own window (this session only)
local foreignNote   -- { kind, at }: the last window that was not mine

local function confirmDrops(skill, saved, unlearned)
    local now = ns.now()
    local d = doubts[skill]
    if not d or now - d.last > Recipes.DROP_GAP or now < d.last then d = { first = {} } end
    doubts[skill] = d
    d.last = now
    local keep, dropped = {}, {}
    for _, id in ipairs(saved) do
        if not unlearned[id] then d.first[id] = nil; keep[#keep + 1] = id
        else
            d.first[id] = d.first[id] or now
            local list = now - d.first[id] >= Recipes.DROP_AFTER and dropped or keep
            list[#list + 1] = id
        end
    end
    return keep, dropped
end

local function noteForeign(kind)
    if kind == "linked" or kind == "guild" or kind == "guildMember" or kind == "npc" or kind == "notMine" then
        foreignNote = { kind = kind, at = ns.now() }
    elseif kind == "otherRank" then -- GF-057-A
        foreignNote = { kind = kind, at = ns.now(), window = rankNote and rankNote.window, mine = rankNote and rankNote.mine }
    end
end

local reagentPass = {} -- [skill] = the list cacheOwn last went over (this session)

-- Read the open window now. Returns a result string (tests, diagnostics):
-- "stored", "same", "filtered", "not-own", "unknown", "empty", "combat", "no-api".
function Recipes.scan()
    if ns.inCombat() then return "combat" end
    local kind = Recipes.windowKind()
    if kind ~= "own" then noteForeign(kind); return "not-own" end
    local skill = Recipes.openSkillLine()
    if not skill then return "unknown" end
    local ids, listed, unlearned = Recipes.readOpen()
    if not ids then return "no-api" end
    local note = readNotes[skill] or { removed = {} }
    readNotes[skill] = note
    note.at, note.listed, note.learned, note.unlearned = ns.now(), listed, #ids, unlearned
    note.has = {}
    for _, id in ipairs(ids) do note.has[id] = true; note.removed[id] = nil end
    if #ids == 0 then return "empty" end -- not loaded yet
    ids = Recipes.onlySkill(ids, skill) -- D21: not the other professions' recipes
    if #ids == 0 then return "empty" end
    local a = Share.selfAuthor()
    if not a or not Share.store() then return "unknown" end
    local g = "R" .. skill
    local old = Share.get(a, g)
    local oldIDs = old and Share.decodeValue(g, old.v) or nil
    -- A list saved by 0.9.5 or older may hold other professions' recipes.
    local savedCount = oldIDs and #oldIDs or 0
    if oldIDs then oldIDs = Recipes.onlySkill(oldIDs, skill) end
    local dropped = {}
    if oldIDs then oldIDs, dropped = confirmDrops(skill, oldIDs, unlearned) end -- GF-047-A
    for _, id in ipairs(dropped) do note.removed[id] = true end
    if oldIDs and #ids < #oldIDs and isSubset(ids, oldIDs) then
        for _, id in ipairs(oldIDs) do -- only a recipe the window does not list means a filter
            if not note.has[id] and not unlearned[id] then skippedFiltered[skill] = true; break end
        end
        -- Keep the saved list, but without the mixed-in (and the removed) recipes.
        if #oldIDs < savedCount then
            local kept = Share.ownRecord(g, Share.encodeValue(g, oldIDs))
            if kept == "stored" and #dropped > 0 and ns.XgRecipes then ns.XgRecipes.mineChanged() end
        end
        return "filtered"
    end
    if oldIDs then
        -- Recipes are not forgotten: keep the union (a filter may hide some).
        local set = {}
        for _, id in ipairs(oldIDs) do set[id] = true end
        for _, id in ipairs(ids) do set[id] = true end
        ids = {}
        for id in pairs(set) do ids[#ids + 1] = id end
    end
    local value = Share.encodeValue(g, ids)
    local r = Share.ownRecord(g, value)
    -- GF-035-H: a new recipe goes to the cross-guild channel within a second (only while that is on).
    if r == "stored" and ns.XgRecipes then ns.XgRecipes.mineChanged() end
    -- GF-006-B (R-8.5): remember the reagent lists of our own recipes.
    -- GF-FIX-C (review low-16): once per list and session; a scan that
    -- found the same list does not start another pass over it.
    if ns.Prices and reagentPass[skill] ~= value then
        reagentPass[skill] = value
        ns.Prices.cacheOwn(ids)
    end
    return r
end

-- GF-047-A 「同步與診斷」: what my own windows said this session against what I
-- share. Only this character's recipes. One screenshot answers 「我沒學過，為什麼
-- 說我會」: "沒學過 0 筆" = the game itself reports every shared recipe as learned.
Recipes.READ_NAMES = 5
Recipes.FOREIGN_TEXT = { linked = "別人連結的專業", guild = "公會的專業", guildMember = "會友的專業", npc = "NPC 的專業",
    notMine = "我沒有學的專業", otherRank = "等級和我不同的專業（應該是別人的）" } -- GF-057-A: the last two
local function namesText(ids)
    local names = {}
    for i = 1, math.min(#ids, Recipes.READ_NAMES) do names[i] = Recipes.name(ids[i]) end
    return table.concat(names, "、") .. (#ids > Recipes.READ_NAMES and " 等" or "")
end
function Recipes.readText()
    local a = Share.selfAuthor()
    local skills, seen = {}, {}
    local function add(id)
        if id and Recipes.CRAFTS[id] and not seen[id] then seen[id] = true; skills[#skills + 1] = id end
    end
    for _, p in ipairs(ns.Data.ownProfessionsDetailed() or {}) do add(tonumber(p.skillLineID)) end
    for skill in pairs(readNotes) do add(skill) end
    table.sort(skills)
    local out = {}
    for _, skill in ipairs(skills) do
        local shared = a and Share.decoded(a, "R" .. skill) or {}
        local n = readNotes[skill]
        local label = ns.Data.skillName(nil, skill) or ("專業 " .. skill)
        if not n then
            out[#out + 1] = string.format("%s：請先打開專業視窗（開著約 5 秒），再按「更新」｜我分享 %d 筆", label, #shared)
        else
            local unknown, absent, removed = {}, 0, {}
            for _, id in ipairs(shared) do
                if n.unlearned[id] then unknown[#unknown + 1] = id
                elseif not n.has[id] then absent = absent + 1 end
            end
            for id in pairs(n.removed) do removed[#removed + 1] = id end
            table.sort(removed)
            local s = string.format("%s：%s讀的，自己的專業視窗，遊戲列出 %d 筆，學過 %d 筆｜我分享 %d 筆｜其中遊戲說沒學過 %d 筆",
                label, Recipes.agoText(n.at - ns.now() + Share.serverNow()), n.listed, n.learned, #shared, #unknown)
            if #unknown > 0 then s = s .. "：" .. namesText(unknown) .. "（專業視窗開著約 5 秒就會拿掉）" end
            if absent > 0 then s = s .. string.format("｜視窗沒列出 %d 筆（先留著）", absent) end
            if #removed > 0 then s = s .. string.format("｜這次登入拿掉 %d 筆：%s", #removed, namesText(removed)) end
            out[#out + 1] = s
        end
    end
    if #out == 0 then out[1] = "這個角色沒有會做東西的專業" end
    if foreignNote then
        local s = string.format("%s打開的是%s，沒有讀進來", Recipes.agoText(foreignNote.at - ns.now() + Share.serverNow()),
            Recipes.FOREIGN_TEXT[foreignNote.kind])
        if foreignNote.window and foreignNote.mine then
            s = s .. string.format("（視窗 %d 點，我 %d 點）", foreignNote.window, foreignNote.mine)
        end
        out[#out + 1] = s
    end
    return table.concat(out, "\n")
end

-- Names of the professions skipped because of a window filter (sorted).
function Recipes.skippedFiltered()
    local list = {}
    for skill in pairs(skippedFiltered) do list[#list + 1] = skill end
    table.sort(list)
    for i, skill in ipairs(list) do list[i] = ns.Data.skillName(nil, skill) or ("專業 " .. skill) end
    return list
end

-- GF-FIX-C: run fn now, unless it ran less than gap seconds ago; calls in
-- that gap make one more run at its end (with the state of then). The first
-- of a burst is never delayed and the last is at most gap late.
local held = {} -- [key] = false (held) / true (held, run again at the end)
function Recipes.soon(key, gap, fn)
    if held[key] ~= nil then held[key] = true; return false end
    held[key] = false
    ns.after(gap, function() -- first: an error in fn must not hold the key for good
        local again = held[key]
        held[key] = nil
        if again then Recipes.soon(key, gap, fn) end
    end)
    fn()
    return true
end

-- GF-FIX-C (review mid-27): TRADE_SKILL_SHOW / LIST_UPDATE / DATA_SOURCE_CHANGED
-- come in bursts (opening, crafting, typing in the window). The first one
-- reads at once, as before (the data shows right away); the ones within
-- SCAN_GAP after it make one more read at the end of the gap, not one each.
Recipes.SCAN_GAP = 0.3
Recipes.scanReads = 0 -- full reads started by window events (diagnostics, tests)
local readTimers = {}
local function scanNow()
    if not Recipes.isOwnWindow() then return end
    Recipes.scanReads = Recipes.scanReads + 1
    Recipes.scan()
end
function Recipes.scanSoon()
    if not Recipes.isOwnWindow() then
        local kind = Recipes.windowKind()
        noteForeign(kind)
        if kind ~= "changing" then return end -- changing: the later reads look again
    end
    local skill = Recipes.openSkillLine() or 0
    Recipes.soon("scan", Recipes.SCAN_GAP, scanNow)
    for _, delay in ipairs(Recipes.READ_AGAIN) do
        local key = skill .. ":" .. delay
        if not readTimers[key] then
            readTimers[key] = true
            ns.after(delay, function() readTimers[key] = nil; Recipes.scan() end)
        end
    end
end

---------------------------------------------------------------------------
-- The guild's recipes (pure over Share's store; covered by offline tests)
---------------------------------------------------------------------------

local nameCache = {}
function Recipes.name(id)
    if nameCache[id] then return nameCache[id] end
    local CS = ns.ClassServices
    if CS and CS.isService(id) then return CS.name(id) end -- GF-041-A (not cached: the item name may load later)
    local name
    if C_Spell and type(C_Spell.GetSpellName) == "function" then name = ns.call(C_Spell.GetSpellName, id) end
    name = str(name)
    if name == "" then return "配方 #" .. tostring(id) end -- not cached: the client may learn it later
    nameCache[id] = name
    return name
end

-- The client's name for a recipe, or nil while it does not know it.
function Recipes.knownName(id)
    local CS = ns.ClassServices
    if CS and CS.isService(id) then return CS.name(id) end -- GF-041-A
    local name = Recipes.name(id)
    if nameCache[id] then return name end
    return nil
end

-- Icon of a recipe (GF-001-D21): the crafted item's icon, else the one the
-- profession window gives, else the recipe spell's. nil when the client
-- knows none yet (not cached then: item data may arrive later).
local iconCache = {}
function Recipes.icon(id)
    local cached = iconCache[id]
    if cached then return cached end
    local CS = ns.ClassServices
    if CS and CS.isService(id) then return CS.icon(id) end -- GF-041-A
    local icon
    local t = T()
    if type(t) == "table" and type(t.GetRecipeSchematic) == "function" then
        local sc = ns.call(t.GetRecipeSchematic, id, false)
        local item = type(sc) == "table" and ns.num(sc.outputItemID) or nil
        if item then
            if C_Item and type(C_Item.GetItemIconByID) == "function" then icon = ns.call(C_Item.GetItemIconByID, item) end
            if not icon and type(GetItemIcon) == "function" then icon = ns.call(GetItemIcon, item) end
        end
    end
    if not icon and type(t) == "table" and type(t.GetRecipeInfo) == "function" then
        local info = ns.call(t.GetRecipeInfo, id)
        icon = type(info) == "table" and info.icon or nil
    end
    if not icon and C_Spell and type(C_Spell.GetSpellTexture) == "function" then
        icon = ns.call(C_Spell.GetSpellTexture, id)
    end
    if type(icon) ~= "number" and type(icon) ~= "string" then icon = nil end
    if icon == "" or icon == 0 then icon = nil end
    if icon then iconCache[id] = icon end
    return icon
end

-- Put the recipe's icon on tex, or the profession's; hidden when neither.
function Recipes.setIcon(tex, id, skill)
    for _, path in ipairs({ Recipes.icon(id) or false, ns.Icons.professionIcon(skill) or false }) do
        if path and ns.Icons.set(tex, path) then
            tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            tex:Show()
            return path
        end
    end
    tex:Hide()
    return nil
end

-- "3 天前" / "5 小時前" / "12 分鐘前" / "剛剛" from a server time.
function Recipes.agoText(t)
    if type(t) ~= "number" then return "時間不明" end
    local d = Share.serverNow() - t
    if d < 60 then return "剛剛" end
    if d < 3600 then return math.floor(d / 60) .. " 分鐘前" end
    if d < 86400 then return math.floor(d / 3600) .. " 小時前" end
    return math.floor(d / 86400) .. " 天前"
end

-- Recipe record of a roster member for one profession: { ids, t, relayed } or nil.
function Recipes.of(guid, skill)
    local a = guid and Share.authorOf(guid)
    local rec = a and Share.get(a, "R" .. skill)
    if not rec then return nil end
    local ids = Share.decoded(a, "R" .. skill)
    if not ids then return nil end
    return { ids = ids, t = rec.t, relayed = not rec.fromAuthor and a ~= Share.selfAuthor() }
end

-- Everything known, per profession:
--   { [skill] = { crafters = { member... }, recipes = { [id] = { member... } } } }
-- member = { name, guid, online, t, relayed, self }
-- Built once per change of the shared data or the roster (GF-001-D11: a guild
-- of 115 with 300 recipes each is about 100 000 entries; 1,000 members about
-- 900 000). Members are visited online first, then by name, so every crafter
-- list is already in that order. GF-001-D14 (EVAL-1000 §3.5): the page builds
-- it over several frames (Recipes.STEP entries each), showing 整理中 only
-- the first time; afterwards the last finished index stays on screen while a
-- new one is built.
Recipes.STEP = 8000
local indexCache = {}
local building -- { version, roster, snap, ordered, pos, out, selfGuid }
-- GF-FIX-C (review high-3): the index is keyed on Share.version and
-- Roster.version (the roster's content), not on the snapshot object: a
-- roster scan that found nothing new keeps it, any real change rebuilds it.
Recipes.builds = 0 -- index builds started (diagnostics, tests)

local function startBuild(snap)
    local ordered = {}
    for _, m in ipairs(snap.members) do ordered[#ordered + 1] = { m = m, key = ns.keyName(m.name) } end
    table.sort(ordered, function(x, y)
        if (x.m.online == true) ~= (y.m.online == true) then return x.m.online == true end
        return x.key < y.key
    end)
    Recipes.builds = Recipes.builds + 1
    return { version = Share.version, roster = ns.Roster.version, snap = snap, ordered = ordered, pos = 1, out = {},
        selfGuid = ns.Data.player().guid, check = Recipes.canTellSkill() }
end

-- Work on the build until about budget entries were added. True when done.
local function work(b, budget)
    local done = 0
    while b.pos <= #b.ordered do
        local m = b.ordered[b.pos].m
        b.pos = b.pos + 1
        local a = m.guid and Share.authorOf(m.guid)
        local recs = a and Share.records(a)
        local function add(skill, ids, rec)
            local p = b.out[skill] or { crafters = {}, recipes = {}, idsOf = {} }
            b.out[skill] = p
            local who = { name = m.name, guid = m.guid, online = m.online == true, t = rec.t,
                relayed = not rec.fromAuthor and m.guid ~= b.selfGuid, self = m.guid == b.selfGuid }
            p.crafters[#p.crafters + 1] = who
            if m.guid then p.idsOf[m.guid] = ids end -- GF-006-E: the same list, no copy
            for _, id in ipairs(ids) do
                local list = p.recipes[id]
                if not list then list = {}; p.recipes[id] = list end
                list[#list + 1] = who
            end
            done = done + #ids
        end
        local CS = ns.ClassServices
        for g, rec in pairs(recs or {}) do
            local skill = tonumber(g:match("^R(%d+)$"))
            local ids = skill and Share.decoded(a, g)
            if ids and b.check then ids = Recipes.onlySkill(ids, skill) end -- D21
            if ids and #ids > 0 then add(skill, ids, rec) end
            -- GF-041-A: class services (盜賊開鎖, 法師卷軸) as recipes of their own "professions".
            if CS and g == CS.GROUP then
                for cskill, cids in pairs(CS.expand(Share.decoded(a, g))) do add(cskill, cids, rec) end
            end
        end
        if budget and done >= budget then return b.pos > #b.ordered end
    end
    return true
end

local function isFresh()
    return indexCache.out and indexCache.version == Share.version and indexCache.roster == ns.Roster.version
end

-- The whole index now (tests and callers that need it at once).
function Recipes.index()
    local snap = ns.Roster.current()
    if not snap then return {} end
    if isFresh() then return indexCache.out end
    local b = startBuild(snap)
    work(b, nil)
    indexCache = { version = b.version, roster = b.roster, out = b.out, at = ns.now(), steps = 1 }
    return b.out
end

-- The index for the page: the current one, or the last finished one while a
-- new one is built in steps (onDone runs when it is ready). nil only before
-- the first index is ready. A small guild is done in the first step, at once.
-- A big one is rebuilt at most every REBUILD_GAP seconds while data flows in,
-- and a build in progress is finished even if more data arrives meanwhile.
Recipes.REBUILD_GAP = 5
Recipes.steps = 0 -- frames used by step builds (diagnostics, tests)
local chainRunning = false

local function stepOnce()
    local b = building
    if not b then return true end
    Recipes.steps = Recipes.steps + 1
    b.steps = (b.steps or 0) + 1
    if not work(b, Recipes.STEP) then return false end
    building = nil
    indexCache = { version = b.version, roster = b.roster, out = b.out, at = ns.now(), steps = b.steps }
    return true
end

function Recipes.indexSoon(onDone)
    local snap = ns.Roster.current()
    if not snap then return {} end
    if isFresh() then return indexCache.out end
    if chainRunning then return indexCache.out end
    if indexCache.out and (indexCache.steps or 1) > 1 and ns.now() - (indexCache.at or 0) < Recipes.REBUILD_GAP then
        if onDone then ns.coalesce("recipes-rebuild", Recipes.REBUILD_GAP, onDone) end
        return indexCache.out
    end
    building = startBuild(snap)
    if stepOnce() then return indexCache.out end
    chainRunning = true
    local function step()
        if stepOnce() then
            chainRunning = false
            if onDone then onDone() end
        else
            ns.after(0, step)
        end
    end
    ns.after(0, step)
    return indexCache.out
end
function Recipes.isBuilding() return building ~= nil end
-- GF-009-10: the last finished index, never built here (nil before the first).
function Recipes.lastIndex() return indexCache.out end

-- Rows for one profession: { { id, name, crafters } }, filtered and sorted by name.
-- opts (GF-001-D19): online = only crafters who are online; who = "mine"
-- (only recipes I know) or "others" (only other members).
-- GF-002-E: active = only crafters taking orders (R-4.2); fee = "free" / "set"
-- / "max:<copper>" on the fee the row shows (Recipes.feeMatches).
-- GF-FIX-C (review mid-28): a recipe name is lower-cased once, and a row
-- the search leaves out is dropped before its crafters are sorted.
local searchKeys = {}
local function searchKey(name)
    local k = searchKeys[name]
    if not k then k = ns.keyName(name); searchKeys[name] = k end
    return k
end
-- GF-006-E (owner: 「下單配方應該也要有人名可以搜尋與篩選」): 搜尋 also
-- matches the crafters' short names (ns.shortName, any part, any case). The
-- names that match are found once per profession and query over the
-- profession's crafters (at most one entry per member), cached on that
-- profession's index table: a new index (shared data or roster changed)
-- starts a new cache. A recipe whose name does not match is kept when one of
-- those crafters knows it, and then lists only them.
local nameHits = setmetatable({}, { __mode = "k" })
function Recipes.crafterKey(name)
    local k = searchKeys["" .. tostring(name)]
    if not k then k = ns.keyName(ns.shortName(name)); searchKeys["" .. tostring(name)] = k end
    return k
end
-- The reverse lookup: crafter GUID -> { [recipe id] = true }. The index
-- build keeps each crafter's id list (p.idsOf, the list it already had); a
-- set is made from it for a crafter the first time one is asked for, and
-- kept until that profession's index is replaced.
local idSets = setmetatable({}, { __mode = "k" })
Recipes.reverseBuilds = 0 -- id sets made (tests)
function Recipes.idsOf(p, guid)
    local c = idSets[p]
    if not c then c = {}; idSets[p] = c end
    local set = c[guid]
    if set then return set end
    set = {}
    local list = p.idsOf and p.idsOf[guid]
    if list then
        for _, id in ipairs(list) do set[id] = true end
    else -- an index without idsOf: look through it once for this crafter
        for id, who in pairs(p.recipes) do
            for _, m in ipairs(who) do if m.guid == guid then set[id] = true; break end end
        end
    end
    c[guid] = set
    Recipes.reverseBuilds = Recipes.reverseBuilds + 1
    return set
end
function Recipes.nameHits(p, q)
    local c = nameHits[p]
    if not c then c = {}; nameHits[p] = c end
    local hits = c[q]
    if hits then return hits end
    hits = { n = 0, guid = {}, ids = {} }
    for _, m in ipairs(p.crafters) do
        if m.guid and Recipes.crafterKey(m.name):find(q, 1, true) then
            hits.guid[m.guid] = true; hits.n = hits.n + 1
            for id in pairs(Recipes.idsOf(p, m.guid)) do hits.ids[id] = true end
        end
    end
    c[q] = hits
    return hits
end

function Recipes.rows(index, skill, query, onlyGuid, opts)
    local p = index[skill]
    local rows = {}
    if not p then return rows end
    opts = opts or {}
    if opts.who == "none" then return rows end
    local q = ns.keyName(query)
    local hits = q ~= "" and Recipes.nameHits(p, q) or nil
    local byName = hits and hits.n > 0 and hits.guid or nil
    local onlyIds = onlyGuid and Recipes.idsOf(p, onlyGuid) or nil
    local use = q ~= "" and Recipes.parseUse(query) or nil -- GF-036-A: 用途搜尋 (added after the name search)
    for id, who in pairs(p.recipes) do
        if not onlyIds or onlyIds[id] then
        local name = Recipes.name(id)
        local nameMatch = q == "" or searchKey(name):find(q, 1, true)
        if not nameMatch and use and Recipes.usageMatch(id, name, use) then nameMatch = true end
        if nameMatch or (byName and hits.ids[id]) then
            local list, mine = {}, false
            for _, m in ipairs(who) do
                if m.self then mine = true end
                local keep = (nameMatch or byName[m.guid])
                    and (not onlyGuid or m.guid == onlyGuid)
                    and (not opts.online or m.online)
                    and (opts.who ~= "others" or not m.self)
                    and (not opts.active or (ns.Orders and ns.Orders.isActive(m.guid, skill)))
                if keep then list[#list + 1] = m end
            end
            if #list > 0 and (opts.who ~= "mine" or mine) then
                -- GF-006-B (R-4.2): active crafters first (active+online, active, online, others).
                if ns.Orders and #list > 1 then ns.Orders.sortCrafters(list, skill) end
                local row = { id = id, name = name, crafters = list, mine = mine, skill = skill, -- online first
                    byName = not nameMatch or nil } -- GF-006-E: found by a crafter's name
                if not opts.fee or Recipes.feeMatches(Recipes.rowFee(row), opts.fee) then rows[#rows + 1] = row end
            end
        end
        end
    end
    table.sort(rows, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return rows
end

-- GF-002-E: the fee a row shows (OrdersUI.rowFee): nil = nobody filled one in.
-- GF-006-F: the second value: that fee includes the materials (含料).
function Recipes.rowFee(row)
    if not (ns.OrdersUI and ns.OrdersUI.rowFee) then return nil end
    return ns.OrdersUI.rowFee(row, row.crafters)
end
function Recipes.feeMatches(fee, filter)
    if not filter then return true end
    if filter == "free" then return fee == 0 end
    if filter == "set" then return fee ~= nil end
    local max = tonumber(tostring(filter):match("^max:(%d+)$"))
    if max then return fee ~= nil and fee <= max end
    return true
end
Recipes.FEE_OPTIONS = {
    { value = nil, text = "工錢不限" },
    { value = "free", text = "免費" },
    { value = "set", text = "有填工錢" },
    { value = "max:10000", text = "1 金以內" },
    { value = "max:50000", text = "5 金以內" },
}
-- GF-UI-H (owner: 金額一律用金／銀／銅圖示): the amounts with the game's coin
-- icon, e.g. 「1[金] 以內」 (the plain words stay in FEE_PLAIN for the tests).
Recipes.FEE_PLAIN = {}
for _, o in ipairs(Recipes.FEE_OPTIONS) do
    local max = o.value and tonumber(tostring(o.value):match("^max:(%d+)$"))
    if max then
        Recipes.FEE_PLAIN[o.value] = o.text
        o.text = ns.Theme.coinText(max) .. " 以內"
    end
end

-- Rows of several professions in one list, by name (GF-001-D22).
function Recipes.rowsFor(index, skills, query, onlyGuid, opts)
    local out = {}
    for _, skill in ipairs(skills) do
        for _, r in ipairs(Recipes.rows(index, skill, query, onlyGuid, opts)) do out[#out + 1] = r end
    end
    if #skills > 1 then
        table.sort(out, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
    end
    return out
end

-- GF-006-H (owner 0.16.36: three names did not fit, the third became 「、…」):
-- the first crafter (taking orders and online first: the list is sorted so)
-- and 「等 N 人」 (N = everyone, the first included); one crafter: the name
-- alone. The whole list is in the detail pane. GF-006-B (R-4.2): a gold
-- hammer in front of a crafter who is taking orders.
function Recipes.crafterText(list, skill)
    local first = list and list[1]
    if not first then return "" end
    local hammer = ns.Orders and skill and ns.Orders.isActive(first.guid, skill)
    local text = (hammer and (ns.OrdersUI.tex("hammer", 16) .. " ") or "") .. ns.shortName(first.name)
    -- GF-036-A: a star before a crafter I starred (one or two: the pane shows which).
    local stars = Recipes.stars and Recipes.stars(first) or 0
    if stars > 0 then text = Recipes.starText(stars) .. text end
    if #list > 1 then text = text .. string.format(Recipes.MORE_TEXT, #list) end
    return text
end
Recipes.MORE_TEXT = " 等 %d 人"

-- Online crafters other than this character (online first already).
function Recipes.onlineCrafters(list)
    local out = {}
    for _, m in ipairs(list or {}) do
        if m.online and not m.self then out[#out + 1] = m end
    end
    return out
end

-- First online crafter other than this character, or nil.
function Recipes.onlineCrafter(list)
    return Recipes.onlineCrafters(list)[1]
end

---------------------------------------------------------------------------
-- GF-036-A (D-033, owner: 「可以搜尋玩家名字、配方名字，或配方用途（例如手套加敏、
-- 上身加力量）；配方和玩家可以加⭐設最愛，效率好的玩家⭐⭐」).
--
-- 用途搜尋: a query made only of known words for a slot (手套, 上身…) or a
-- stat (敏捷, 加力…; 「加」 and spaces in between are fine) also finds the
-- recipes whose crafted item is for that slot and has that stat. The search
-- by recipe name and crafter name is as before; this only adds rows. Each
-- word counts when the recipe's own name says it (附魔手套 - 敏捷 has no item)
-- or the item does: its slot from GetItemInfoInstant (no server trip), its
-- stats from GetItemStats on the item's link. The crafted item is the one
-- Recipes.icon uses (GetRecipeSchematic().outputItemID). An item the client
-- has no data for yet does not count; it is asked for (Widgets.requestItem)
-- and the page is drawn again when it arrives. NOT checked in the Forever
-- client: GetRecipeSchematic for recipes I do not know, and the GetItemStats
-- keys of this client (docs/research/GF-036-A_notes.md).
--
-- 個人最愛: a star on a recipe; one or two stars on a crafter (a member by
-- GUID, someone outside the guild by 「x:」 and the author key, as pickId).
-- Saved only on this computer, in GreenFangToolkitDB.settings.modules.recipes.fav
-- (GF Sync never reads settings); never in sync, Share or the cross-guild
-- channel, so nobody else sees it. Used to sort (starred first) and by
-- 「只看最愛」. A second click takes a recipe's star back; a crafter goes
-- none -> one -> two -> none. 「清除最愛」 clears all and can be taken back
-- for 5 seconds (as the black list's 復原).
---------------------------------------------------------------------------

-- Concepts: words (what the player types; longest first wins), names (what
-- a recipe's own name may say instead), inv (slots) or stat (GetItemStats keys).
Recipes.USE_WORDS = {
    { key = "head", words = { "頭盔", "頭部", "帽子", "頭", "帽" }, names = { "頭盔", "頭飾", "帽" }, inv = { "INVTYPE_HEAD" } },
    { key = "neck", words = { "項鍊", "頸部", "頸" }, names = { "項鍊", "護符" }, inv = { "INVTYPE_NECK" } },
    { key = "shoulder", words = { "護肩", "肩膀", "肩部", "肩" }, names = { "護肩", "肩" }, inv = { "INVTYPE_SHOULDER" } },
    { key = "back", words = { "披風", "斗篷", "背部", "背" }, names = { "披風", "斗篷" }, inv = { "INVTYPE_CLOAK" } },
    { key = "chest", words = { "上身", "胸甲", "胸部", "上衣", "衣服", "長袍", "外衣", "胸" },
        names = { "胸甲", "外衣", "長袍", "上衣", "胸" }, inv = { "INVTYPE_CHEST", "INVTYPE_ROBE" } },
    { key = "shirt", words = { "襯衣", "襯衫" }, names = { "襯衣", "襯衫" }, inv = { "INVTYPE_BODY" } },
    { key = "wrist", words = { "護腕", "手腕", "腕" }, names = { "護腕" }, inv = { "INVTYPE_WRIST" } },
    { key = "hand", words = { "手套", "手部", "手" }, names = { "手套" }, inv = { "INVTYPE_HAND" } },
    { key = "waist", words = { "腰帶", "腰部", "腰" }, names = { "腰帶" }, inv = { "INVTYPE_WAIST" } },
    { key = "legs", words = { "護腿", "腿部", "褲子", "下身", "褲", "腿" }, names = { "護腿", "褲" }, inv = { "INVTYPE_LEGS" } },
    { key = "feet", words = { "靴子", "鞋子", "腳部", "靴", "鞋", "腳" }, names = { "靴", "鞋" }, inv = { "INVTYPE_FEET" } },
    { key = "finger", words = { "戒指", "手指" }, names = { "戒指" }, inv = { "INVTYPE_FINGER" } },
    { key = "trinket", words = { "飾品" }, names = { "飾品" }, inv = { "INVTYPE_TRINKET" } },
    { key = "shield", words = { "盾牌", "盾" }, names = { "盾" }, inv = { "INVTYPE_SHIELD" } },
    { key = "twohand", words = { "雙手武器", "雙手" }, names = { "雙手" }, inv = { "INVTYPE_2HWEAPON" } },
    { key = "offhand", words = { "副手" }, names = { "副手" }, inv = { "INVTYPE_HOLDABLE", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD" } },
    { key = "weapon", words = { "武器" }, names = { "武器" },
        inv = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND" } },
    { key = "ranged", words = { "遠程", "弓", "槍", "弩" }, names = { "弓", "弩" },
        inv = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN" } },
    { key = "agi", words = { "敏捷", "敏" }, names = { "敏捷" }, stat = { "ITEM_MOD_AGILITY_SHORT" } },
    { key = "str", words = { "力量", "力" }, names = { "力量" }, stat = { "ITEM_MOD_STRENGTH_SHORT" } },
    { key = "sta", words = { "耐力", "耐" }, names = { "耐力" }, stat = { "ITEM_MOD_STAMINA_SHORT" } },
    { key = "int", words = { "智力", "智" }, names = { "智力" }, stat = { "ITEM_MOD_INTELLECT_SHORT" } },
    { key = "spi", words = { "精神", "精" }, names = { "精神" }, stat = { "ITEM_MOD_SPIRIT_SHORT" } },
    { key = "armor", words = { "護甲" }, names = { "護甲" }, stat = { "RESISTANCE0_NAME" } },
    { key = "ap", words = { "攻擊強度", "攻強" }, names = { "攻擊強度" }, stat = { "ITEM_MOD_ATTACK_POWER_SHORT" } },
    { key = "fire", words = { "火焰抗性", "火抗" }, names = { "火焰抗性" }, stat = { "RESISTANCE2_NAME" } },
    { key = "nature", words = { "自然抗性", "自然抗" }, names = { "自然抗性" }, stat = { "RESISTANCE3_NAME" } },
    { key = "frost", words = { "冰霜抗性", "冰抗" }, names = { "冰霜抗性" }, stat = { "RESISTANCE4_NAME" } },
    { key = "shadow", words = { "暗影抗性", "暗抗" }, names = { "暗影抗性" }, stat = { "RESISTANCE5_NAME" } },
    { key = "arcane", words = { "秘法抗性", "秘抗" }, names = { "秘法抗性" }, stat = { "RESISTANCE6_NAME" } },
}
-- Between the words: nothing that changes the meaning (「手套 加敏」「上身+力量」).
Recipes.USE_FILLERS = { " ", "　", "加", "的", "+", "＋", ",", "，", "、", "/" }
local useWordList -- { { w, concept } } longest first (made once)
local function wordList()
    if useWordList then return useWordList end
    useWordList = {}
    for _, c in ipairs(Recipes.USE_WORDS) do
        c.invSet = {}
        for _, v in ipairs(c.inv or {}) do c.invSet[v] = true end
        for _, w in ipairs(c.words) do useWordList[#useWordList + 1] = { w = w, c = c } end
    end
    for _, f in ipairs(Recipes.USE_FILLERS) do useWordList[#useWordList + 1] = { w = f } end
    table.sort(useWordList, function(a, b)
        if #a.w ~= #b.w then return #a.w > #b.w end
        return a.w < b.w
    end)
    return useWordList
end
-- The concepts of a query, or nil when it is not made only of known words
-- (then only the name search applies, as before).
local useParsed = {}
function Recipes.parseUse(query)
    local s = str(query)
    if s == "" then return nil end
    local hit = useParsed[s]
    if hit ~= nil then return hit or nil end
    local list, seen, i = {}, {}, 1
    local words = wordList()
    while i <= #s do
        local found
        for _, e in ipairs(words) do
            if s:sub(i, i + #e.w - 1) == e.w then found = e; break end
        end
        if not found then useParsed[s] = false; return nil end
        if found.c and not seen[found.c] then seen[found.c] = true; list[#list + 1] = found.c end
        i = i + #found.w
    end
    if #list == 0 then useParsed[s] = false; return nil end
    useParsed[s] = list
    return list
end

-- The crafted item of a recipe (false: the client gives none, e.g. 附魔).
local productOf = {}
function Recipes.product(id)
    local v = productOf[id]
    if v ~= nil then return v or nil end
    local t = T()
    local item
    if type(t) == "table" and type(t.GetRecipeSchematic) == "function" then
        local sc = ns.call(t.GetRecipeSchematic, id, false)
        item = type(sc) == "table" and ns.num(sc.outputItemID) or nil
        if item and item <= 0 then item = nil end
    end
    if not item and ns.Prices and ns.Prices.cachedReagents then -- what an order form learnt before
        local r = ns.Prices.cachedReagents(id)
        item = r and ns.num(r.output) or nil
    end
    productOf[id] = item or false
    return item
end

-- What the client knows of an item: { loc = "INVTYPE_HAND" or "", stats = {…} or nil }.
-- stats nil = not known yet (asked for; the page is drawn again when it comes).
local itemFacts = {}
local waitingItems = {} -- [itemID] = true: asked for by 用途搜尋
Recipes.useWaiting = waitingItems
Recipes.USE_ASK_MAX, Recipes.USE_ASK_WINDOW = 150, 10
local askWindow = { at = 0, n = 0 }
local function instantLoc(item)
    -- Forever has C_Item.GetItemInfoInstant only (no global; GF-009-13 fix).
    if type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" then
        local okCall, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, item)
        if okCall and type(loc) == "string" then return loc end
    end
    return nil
end
function Recipes.itemFacts(item)
    local f = itemFacts[item]
    if f and f.stats then return f end
    f = f or {}
    if not f.loc then f.loc = instantLoc(item) end
    local link
    local name, l, _, _, _, _, _, _, loc = ns.itemInfo(item) -- C_Item first (Core.lua)
    if type(name) == "string" and name ~= "" then
        link = type(l) == "string" and l or nil
        if not f.loc and type(loc) == "string" then f.loc = loc end
    end
    if link then
        local fnStats = (type(C_Item) == "table" and type(C_Item.GetItemStats) == "function" and C_Item.GetItemStats)
            or (type(GetItemStats) == "function" and GetItemStats) or nil
        local okCall, stats = false, nil
        if fnStats then okCall, stats = pcall(fnStats, link) end
        f.stats = (okCall and type(stats) == "table") and stats or {}
        waitingItems[item] = nil
    elseif ns.Widgets and ns.Widgets.requestItem then
        -- At most USE_ASK_MAX items per USE_ASK_WINDOW seconds (「加敏」 alone could
        -- ask for every crafted item at once); the rest on a later redraw.
        local now = ns.now()
        if now - askWindow.at >= Recipes.USE_ASK_WINDOW then askWindow.at, askWindow.n = now, 0 end
        if waitingItems[item] or askWindow.n < Recipes.USE_ASK_MAX then
            if not waitingItems[item] then askWindow.n = askWindow.n + 1 end
            if ns.Widgets.requestItem(item) ~= false then waitingItems[item] = true end
        end
    end
    itemFacts[item] = f
    return f
end

local function nameSays(c, name)
    for _, n in ipairs(c.names or {}) do
        if name:find(n, 1, true) then return true end
    end
    return false
end
-- Does recipe id (its name) fit every concept? (false while the item is not known)
function Recipes.usageMatch(id, name, concepts)
    if not concepts then return false end
    name = str(name)
    local facts
    for _, c in ipairs(concepts) do
        if not nameSays(c, name) then
            local item = Recipes.product(id)
            if not item then return false end
            facts = facts or Recipes.itemFacts(item)
            if c.inv then
                if not (facts.loc and c.invSet[facts.loc]) then return false end
            else
                local stats = facts.stats
                if not stats then return false end
                local has = false
                for _, k in ipairs(c.stat) do
                    if (tonumber(stats[k]) or 0) > 0 then has = true; break end
                end
                if not has then return false end
            end
        end
    end
    return true
end

-- An item 用途搜尋 waited for arrived: draw the page again (at most every USE_REDRAW seconds).
Recipes.USE_REDRAW = 0.5
function Recipes.useItemArrived(itemID)
    local id = tonumber(itemID)
    if not (id and waitingItems[id]) then return false end
    waitingItems[id] = nil
    if itemFacts[id] then itemFacts[id].stats = nil end
    ns.coalesce("recipes-use", Recipes.USE_REDRAW, function()
        if ns.Framework.isModuleShown("recipes") and Recipes.refresh then Recipes.refresh() end
    end)
    return true
end
-- (Widgets.lua loads after this file: hooked when the page is built.)
local useHooked = false
function Recipes.hookUse()
    if useHooked or not (ns.Widgets and ns.Widgets.onItemAnswer) then return useHooked end
    ns.Widgets.onItemAnswer(function(id) Recipes.useItemArrived(id) end)
    useHooked = true
    return true
end
function Recipes.resetUse() -- tests
    productOf, itemFacts, useParsed = {}, {}, {}
    for k in pairs(waitingItems) do waitingItems[k] = nil end
    askWindow.at, askWindow.n = 0, 0
end

---------------------------------------------------------------------------
-- GF-040-A (owner 2026-12-12: 「物品屬性沒有可選與篩選」, both pages): 部位 and
-- 屬性 menus. The same concepts and item check as 用途搜尋 (USE_WORDS,
-- itemFacts): a menu choice is one concept. Used here (the crafted item; the
-- recipe's own name counts too, as in 用途搜尋) and by 調貨看板 (SupplyUI:
-- the listed item only). Screen state only: 「全部」 is no filter.
---------------------------------------------------------------------------

-- The menus' items (concept keys of USE_WORDS) and their words.
Recipes.ATTR_MENU = {
    slot = { { "head", "頭部" }, { "neck", "頸部" }, { "shoulder", "肩部" }, { "back", "背部" }, { "chest", "胸部" },
        { "shirt", "襯衣" }, { "wrist", "手腕" }, { "hand", "手部" }, { "waist", "腰部" }, { "legs", "腿部" },
        { "feet", "腳部" }, { "finger", "戒指" }, { "trinket", "飾品" }, { "shield", "盾牌" }, { "twohand", "雙手武器" },
        { "offhand", "副手" }, { "weapon", "武器" }, { "ranged", "遠程" } },
    stat = { { "str", "力量" }, { "agi", "敏捷" }, { "sta", "耐力" }, { "int", "智力" }, { "spi", "精神" },
        { "armor", "護甲" }, { "ap", "攻擊強度" }, { "fire", "火焰抗性" }, { "nature", "自然抗性" },
        { "frost", "冰霜抗性" }, { "shadow", "暗影抗性" }, { "arcane", "秘法抗性" } },
}
Recipes.ATTR_ALL = "全部"
Recipes.ATTR_LABEL = { slot = "部位", stat = "屬性" }
-- The concept of a USE_WORDS key (nil: unknown key).
function Recipes.concept(key)
    if not key then return nil end
    wordList() -- makes invSet
    for _, c in ipairs(Recipes.USE_WORDS) do if c.key == key then return c end end
    return nil
end
-- The choices of a menu: 全部 (nil) first.
local attrOptions = {}
function Recipes.attrOptions(kind)
    if attrOptions[kind] then return attrOptions[kind] end
    local list = { { value = nil, text = Recipes.ATTR_ALL } }
    for _, e in ipairs(Recipes.ATTR_MENU[kind] or {}) do list[#list + 1] = { value = e[1], text = e[2] } end
    attrOptions[kind] = list
    return list
end
-- The chosen concepts (slot first), or nil when both are 全部.
function Recipes.attrConcepts(slot, stat)
    local list = {}
    local a, b = Recipes.concept(slot), Recipes.concept(stat)
    if a then list[#list + 1] = a end
    if b then list[#list + 1] = b end
    return #list > 0 and list or nil
end
-- Does an item fit a concept? true / false, or nil while the client does not
-- know the item yet (it is asked for: Recipes.itemFacts).
function Recipes.itemFits(item, c)
    local facts = Recipes.itemFacts(item)
    if c.inv then
        if facts.loc == nil then return nil end
        return c.invSet[facts.loc] == true
    end
    if facts.loc == "" then return false end -- not something worn (材料, 藥水): no stats
    local stats = facts.stats
    if not stats then return nil end
    for _, k in ipairs(c.stat) do
        if (tonumber(stats[k]) or 0) > 0 then return true end
    end
    return false
end
-- An item and every concept: true / false / nil (not known yet).
function Recipes.itemFitsAll(item, concepts)
    if not concepts then return true end
    if not item then return false end
    local unknown = false
    for _, c in ipairs(concepts) do
        local v = Recipes.itemFits(item, c)
        if v == false then return false end
        if v == nil then unknown = true end
    end
    if unknown then return nil end
    return true
end
-- The rows whose crafted item fits the menus (the recipe's name counts too,
-- as in 用途搜尋). A row whose item is not known yet is left out; it comes
-- back when the item arrives (Recipes.useItemArrived draws the page again).
function Recipes.applyAttr(rows, slot, stat)
    local cs = Recipes.attrConcepts(slot, stat)
    if not cs then return rows end
    local out = {}
    for _, r in ipairs(rows) do
        if Recipes.usageMatch(r.id, r.name, cs) then out[#out + 1] = r end
    end
    return out
end

-- 個人最愛 ------------------------------------------------------------------
Recipes.FAV_UNDO = 5
Recipes.STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
Recipes.FAV_TEXT = {
    only = "只看最愛", clear = "清除最愛", undo = "復原",
    clearTip = { "清除最愛", "清除這台電腦上所有配方與工匠的星星；5 秒內按「復原」可以拿回來。最愛只存在這台電腦，別人看不到。" },
    undoTip = { "復原", "拿回剛剛清除的最愛（5 秒內）" },
    recipeOn = "最愛配方：再按一次取消", recipeOff = "加入最愛配方（只存在這台電腦，別人看不到）",
    menuAdd = "加入最愛", menuRemove = "移出最愛", -- GF-048-A: the row's right-click menu
    crafter = { [0] = "加一顆星（只存在這台電腦，別人看不到）", [1] = "一顆星：再按變兩顆星", [2] = "兩顆星：再按取消" },
}
local favMem = {} -- the last 「清除最愛」 (5 seconds)
Recipes.favMem = favMem
function Recipes.favStore(create)
    local s = ns.Framework.moduleSettings("recipes")
    local f = s.fav
    if type(f) ~= "table" then
        if not create then return nil end
        f = {}
        s.fav = f
    end
    if type(f.r) ~= "table" then f.r = {} end
    if type(f.c) ~= "table" then f.c = {} end
    return f
end
local function crafterKey(m)
    if type(m) == "table" then return Recipes.pickId(m) end
    return m
end
function Recipes.isFav(id)
    local f = Recipes.favStore(false)
    return (f and id and f.r[tonumber(id) or id]) and true or false
end
function Recipes.toggleFav(id)
    id = tonumber(id) or id
    if not id then return false end
    local f = Recipes.favStore(true)
    if f.r[id] then f.r[id] = nil else f.r[id] = true end
    favMem.last = nil
    return f.r[id] == true
end
function Recipes.stars(m)
    local k = crafterKey(m)
    local f = k and Recipes.favStore(false)
    local v = f and tonumber(f.c[k]) or 0
    if v ~= 1 and v ~= 2 then return 0 end
    return v
end
-- none -> 1 -> 2 -> none.
function Recipes.cycleStars(m)
    local k = crafterKey(m)
    if not k then return 0 end
    local f = Recipes.favStore(true)
    local v = (Recipes.stars(k) + 1) % 3
    f.c[k] = v > 0 and v or nil
    favMem.last = nil
    return v
end
function Recipes.favCount()
    local f = Recipes.favStore(false)
    local n = 0
    if f then
        for _ in pairs(f.r) do n = n + 1 end
        for _ in pairs(f.c) do n = n + 1 end
    end
    return n
end
function Recipes.clearFav()
    local f = Recipes.favStore(false)
    if not f or Recipes.favCount() == 0 then return false end
    favMem.last = { r = f.r, c = f.c, at = ns.now() }
    f.r, f.c = {}, {}
    return true
end
function Recipes.canUndoFav()
    local u = favMem.last
    return u ~= nil and ns.now() - u.at <= Recipes.FAV_UNDO
end
function Recipes.undoClearFav()
    if not Recipes.canUndoFav() then favMem.last = nil; return false end
    local u = favMem.last
    favMem.last = nil
    local f = Recipes.favStore(true)
    for k, v in pairs(u.r) do f.r[k] = v end
    for k, v in pairs(u.c) do f.c[k] = v end
    return true
end

-- Starred first: in each row its crafters (two stars, one, then as they
-- were), then the rows (starred recipe, a two-star crafter, a one-star
-- crafter, then as they were). favOnly: only those rows. Nothing starred
-- and favOnly off: the rows as they came (the same tables, the same order).
function Recipes.applyFav(rows, favOnly)
    local f = Recipes.favStore(false)
    if not favOnly and (not f or (next(f.r) == nil and next(f.c) == nil)) then return rows end
    local out = {}
    for i, row in ipairs(rows) do
        local list, best = row.crafters or {}, 0
        local any = false
        for _, m in ipairs(list) do
            local s = Recipes.stars(m)
            if s > 0 then any = true; if s > best then best = s end end
        end
        if any and #list > 1 then
            local deco = {}
            for k, m in ipairs(list) do deco[k] = { m = m, s = Recipes.stars(m), k = k } end
            table.sort(deco, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.k < b.k end)
            for k, d in ipairs(deco) do list[k] = d.m end
        end
        row.fav = Recipes.isFav(row.id) or nil
        row.star = best > 0 and best or nil
        row.favOrder = i
        if not favOnly or row.fav or row.star then out[#out + 1] = row end
    end
    table.sort(out, function(a, b)
        local fa, fb = a.fav and 1 or 0, b.fav and 1 or 0
        if fa ~= fb then return fa > fb end
        local sa, sb = a.star or 0, b.star or 0
        if sa ~= sb then return sa > sb end
        return a.favOrder < b.favOrder
    end)
    return out
end
function Recipes.starText(n)
    if not n or n <= 0 then return "" end
    return "|T" .. Recipes.STAR .. ":16|t"
end

---------------------------------------------------------------------------
-- What a click on a recipe can do (GF-001-D19; docs/research/recipe-click.md)
---------------------------------------------------------------------------

-- Chat link of a recipe: the trade skill link when the client gives one,
-- else the spell link. nil when neither works.
function Recipes.link(id)
    local t = T()
    if type(t) == "table" and type(t.GetRecipeLink) == "function" then
        local link = ns.call(t.GetRecipeLink, id)
        if type(link) == "string" and link ~= "" then return link end
    end
    if C_Spell and type(C_Spell.GetSpellLink) == "function" then
        local link = ns.call(C_Spell.GetSpellLink, id)
        if type(link) == "string" and link ~= "" then return link end
    end
    return nil
end

local function chatUtil(modern, legacy)
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil[modern]) == "function" then return ChatFrameUtil[modern] end
    if type(_G[legacy]) == "function" then return _G[legacy] end
    return nil
end

-- Shift-click: put the link into the chat box (opening it when closed).
function Recipes.insertLink(id)
    local link = Recipes.link(id)
    if not link then return false end
    local insert = chatUtil("InsertLink", "ChatEdit_InsertLink")
    if insert and ns.call(insert, link) then return true end
    local open = chatUtil("OpenChat", "ChatFrame_OpenChat")
    if open then
        local ok = pcall(open, link)
        return ok
    end
    return false
end

-- Click: the recipe's own tooltip, pinned (as a chat link opens).
-- GF-UI-V (owner 0.16.25: 「配方點一下的子視窗位置太下面」): it kept the game's
-- own place (ANCHOR_PRESERVE, low on the screen). With the row it opens next to
-- the row and the mouse, the same way as the toolkit's row tooltips
-- (Widgets.tipPlace: above the row on the lower half of the screen, below it on
-- the upper half; right or left of the mouse), clamped to the screen.
function Recipes.showDetail(id, row)
    local tip = ItemRefTooltip
    if type(tip) ~= "table" or type(tip.SetHyperlink) ~= "function" then return false end
    local link = Recipes.link(id)
    local hyperlink = link and link:match("|H(.-)|h") or ("spell:" .. id)
    local place = row and ns.Widgets and ns.Widgets.tipPlace and ns.Widgets.tipPlace(row, tip)
    if tip.SetOwner then pcall(tip.SetOwner, tip, place and row or UIParent, place and "ANCHOR_NONE" or "ANCHOR_PRESERVE") end
    if place and tip.ClearAllPoints and tip.SetPoint then
        tip:ClearAllPoints()
        tip:SetPoint(place.point, row, place.relPoint, place.x, place.y)
    end
    if tip.SetClampedToScreen then tip:SetClampedToScreen(true) end
    Recipes.detailPlace = place
    Recipes.ringOwn = true
    local ok = pcall(tip.SetHyperlink, tip, hyperlink)
    Recipes.ringOwn = false
    if ok and tip.Show then tip:Show() end
    Recipes.showRing(tip, ok)
    return ok
end

-- GF-UI-V3: the recipe's window is the game's own ItemRefTooltip (its own
-- border, shared with chat links), so the toolkit never restyles it. While it
-- shows the recipe the toolkit opened, a frame of the toolkit's own sits
-- around it with the sub-window ring (ns.Theme.subWindow: no fill, nothing
-- to click). It goes when the window closes or the game puts another link in.
Recipes.RING_NAME = "GreenFangToolkit_RecipeRing"
local ringHooked = setmetatable({}, { __mode = "k" })
function Recipes.showRing(tip, on)
    local ring = Recipes.ring
    if not ring then
        if not on or type(CreateFrame) ~= "function" then return nil end
        ring = CreateFrame("Frame", Recipes.RING_NAME, UIParent)
        if ring.EnableMouse then ring:EnableMouse(false) end
        ns.Theme.subWindow(ring)
        ring:Hide()
        Recipes.ring = ring
    end
    if not on or type(tip) ~= "table" then ring:Hide(); return ring end
    if not ringHooked[tip] then
        ringHooked[tip] = true
        if type(tip.HookScript) == "function" then pcall(tip.HookScript, tip, "OnHide", function() ring:Hide() end) end
        if type(hooksecurefunc) == "function" and type(tip.SetHyperlink) == "function" then
            pcall(hooksecurefunc, tip, "SetHyperlink", function() if not Recipes.ringOwn then ring:Hide() end end)
        end
    end
    ring:ClearAllPoints()
    ring:SetPoint("TOPLEFT", tip, "TOPLEFT", 0, 0)
    ring:SetPoint("BOTTOMRIGHT", tip, "BOTTOMRIGHT", 0, 0)
    local strata = type(tip.GetFrameStrata) == "function" and tip:GetFrameStrata() or "TOOLTIP"
    if ring.SetFrameStrata then ring:SetFrameStrata(strata or "TOOLTIP") end
    if ring.SetFrameLevel and type(tip.GetFrameLevel) == "function" then
        local lv = tip:GetFrameLevel()
        if type(lv) == "number" then ring:SetFrameLevel(lv + 1) end
    end
    ring:Show()
    return ring
end

-- 「密語」: open a whisper to an online crafter (m, or the first one), with
-- the recipe in it. The player still presses Enter; nothing is sent by the
-- toolkit.
function Recipes.whisper(data, m)
    m = m or (data and Recipes.onlineCrafter(data.crafters))
    if not m then return false end
    local link = Recipes.link(data.id) or data.name
    local withText = chatUtil("SendTellWithMessage", "ChatFrame_SendTellWithMessage")
    if withText and pcall(withText, m.name, "可以幫我做" .. link .. "嗎？") then return true end
    local tell = chatUtil("SendTell", "ChatFrame_SendTell")
    return tell ~= nil and pcall(tell, m.name) or false
end

-- This character's own recipe in its profession window (click on a row,
-- GF-001-D20). Only out of combat; false when the function is missing or
-- fails, and the caller then shows the pinned recipe instead.
function Recipes.openOwn(id)
    if ns.inCombat() then return false end
    local t = T()
    if type(t) ~= "table" or type(t.OpenRecipe) ~= "function" then return false end
    return (pcall(t.OpenRecipe, id))
end

---------------------------------------------------------------------------
-- GF-011-B 「製作」 (owner 0.16.5: 「接了訂單，按下去應該要可直接開啟對應專業，
-- 方便製作」): open this character's profession window, the order's recipe
-- selected when the client can. Only opening the window: nothing is crafted.
-- Forever's code (WoWBlzCode Forever 1.60.1): the profession window is the
-- LoadOnDemand Blizzard_Professions (ProfessionsFrame);
-- ProfessionsUtil.OpenProfessionFrameToRecipe(recipeID) is what the recipe
-- tracker uses (opens the profession and selects the recipe), then
-- C_TradeSkillUI.OpenRecipe(recipeID), then OpenProfessionUIToSkillLine /
-- C_TradeSkillUI.OpenTradeSkill(skillLineID) (the window, no recipe).
-- No GetNumTradeSkills / GetTradeSkillLine (they are not on Forever).
---------------------------------------------------------------------------

Recipes.CRAFT_LABEL = "製作"
Recipes.CRAFT_TIP = { noprof = "你沒有這個專業", combat = "戰鬥中不能開", noui = "這個用戶端開不了專業視窗" }

local function path(p)
    local t = _G
    for part in p:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return type(t) == "function" and t or nil
end

-- Does this character have the profession (skillLineID)?
function Recipes.hasProfession(skill)
    skill = tonumber(skill)
    if not skill then return false end
    local list = ns.Data.ownProfessionsDetailed()
    for _, p in ipairs(list or {}) do
        if tonumber(p.skillLineID) == skill then return true end
    end
    return false
end

-- Can 「製作」 open it now? true, or false, why (Recipes.CRAFT_TIP key).
function Recipes.canCraft(skill)
    if not Recipes.hasProfession(skill) then return false, "noprof" end
    if ns.inCombat() then return false, "combat" end
    if not (path("ProfessionsUtil.OpenProfessionFrameToRecipe") or path("C_TradeSkillUI.OpenRecipe")
        or path("OpenProfessionUIToSkillLine") or path("C_TradeSkillUI.OpenTradeSkill")) then
        return false, "noui"
    end
    return true
end

-- Open it. Returns true, how ("recipe" = the recipe selected, "profession" =
-- the window only) or false, why.
function Recipes.openCraft(skill, recipe)
    local can, why = Recipes.canCraft(skill)
    if not can then return false, why end
    recipe = tonumber(recipe)
    if recipe then
        for _, p in ipairs({ "ProfessionsUtil.OpenProfessionFrameToRecipe", "C_TradeSkillUI.OpenRecipe" }) do
            local f = path(p)
            if f then
                local ok, r = pcall(f, recipe)
                if ok and r ~= false then return true, "recipe" end
            end
        end
    end
    for _, p in ipairs({ "OpenProfessionUIToSkillLine", "C_TradeSkillUI.OpenTradeSkill" }) do
        local f = path(p)
        if f then
            local ok, r = pcall(f, tonumber(skill))
            if ok and r ~= false then return true, "profession" end
        end
    end
    return false, "noui"
end

local professionName -- below
-- GF-001-D16 (owner 2026-11-29: 「要對方也打開專業」才有資料): the game gives
-- the recipe list only while that profession's window is open, so the toolkit
-- records it then (Recipes.scan, no polling). My professions that have a
-- window and no recipe record yet: the page says so and offers a button.
Recipes.UNRECORDED_TEXT = "%s還沒記到配方"
Recipes.OPEN_TEXT = "打開專業"
Recipes.OPEN_TIP = { "打開專業", "打開一次這個專業的視窗，工具箱就會記下你會的配方，並自動分享給會友；會友的「工匠配方」才看得到你會做什麼。",
    "打開就好，不用做任何事；之後學了新配方，再打開一次就會更新。" }
function Recipes.unrecorded()
    local a = Share.selfAuthor()
    local out = {}
    if not a then return out end
    for _, p in ipairs(ns.Data.ownProfessionsDetailed() or {}) do
        local id = tonumber(p.skillLineID)
        if id and not ns.Professions.NO_WINDOW[id] and not Share.get(a, "R" .. id) then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- The button: open the first one; if the client cannot, say how in the chat.
function Recipes.openUnrecorded()
    local skill = Recipes.unrecorded()[1]
    if not skill then return false end
    local okOpen, why = Recipes.openCraft(skill)
    if not okOpen then
        ns.say(string.format("請自己打開一次「%s」的專業視窗（%s），工具箱就會記下你的配方。",
            professionName(skill), Recipes.CRAFT_TIP[why] or "開不了"))
    end
    return okOpen
end

---------------------------------------------------------------------------
-- 「配方」 page
---------------------------------------------------------------------------

local ROW_HEIGHT, RECIPE_ICON, RECIPE_TIP_X = ns.PAGE_ROW, ns.ROW_ICON, 300 -- GF-002-F: 36 px rows, 28 px icons
local panel, scroll, content, search, emptyLine, filterLine, clearFilter
local rowWidgets = {}
local shownRows = {} -- all rows of the current list; only those in view have frames
local lastIndex = {} -- the index the page last drew (option lists use it)
local current = { skills = {}, guid = nil, query = "", online = false }
Recipes.state = current

professionName = function(skill)
    if not skill then return nil end
    local CS = ns.ClassServices
    if CS and CS.isSkill(skill) then return CS.skillName(skill) end -- GF-041-A
    return ns.Data.skillName(nil, skill) or ("專業 " .. skill)
end

-- Right-click: 「密語 名字」 for each online crafter (GF-001-D20).
function Recipes.whisperItems(data)
    local items = {}
    for _, m in ipairs(Recipes.onlineCrafters(data and data.crafters)) do
        items[#items + 1] = { text = "密語 " .. ns.shortName(m.name), fn = function() Recipes.whisper(data, m) end }
    end
    return items
end

-- A click on a row (GF-001-D20): Shift = link in chat; right button = the
-- menu (下單, 尋找圖紙, 最愛, whispers). GF-006-H (owner 0.16.36: the pinned recipe
-- window covered the list): a plain click selects the row and the detail
-- pane on the right shows it; nothing pops up (my own recipe opens from the
-- pane's 「製作」 instead of on the click).
function Recipes.click(row, button)
    local data = row and row.data
    if not data then return "none" end
    if button == "RightButton" then
        -- GF-006-B (R-5.1): 「下單」 and 「我的工錢」 first, then the whispers.
        local items = ns.OrdersUI and ns.OrdersUI.recipeMenuItems(data) or {}
        -- GF-009-10: 「尋找圖紙」 when the row shows its button.
        local RL = ns.RecipeLink
        if RL and RL.canFind(data) then items[#items + 1] = { text = RL.LABEL, fn = function() RL.find(data) end } end
        -- GF-048-A: before the whispers (one per online crafter: they can be many).
        items[#items + 1] = Recipes.favItem(data)
        for _, it in ipairs(Recipes.whisperItems(data)) do items[#items + 1] = it end
        return ns.showMenu(row, items) and "menu" or "none"
    end
    if type(IsShiftKeyDown) == "function" and IsShiftKeyDown() then
        return Recipes.insertLink(data.id) and "link" or "none"
    end
    Recipes.select(data)
    return "select"
end

-- GF-006-H (owner 0.16.36): the list on the left, a fixed detail pane on
-- the right (no pop-ups). Page 1100 px: list rows 686 px from x 20 (the
-- scroll bar after them), the pane 330 px from x 746 to 1076.
Recipes.ROW_WIDTH = 686
Recipes.DETAIL_X, Recipes.DETAIL_W = 746, 330
local function newRow(i)
    local row = CreateFrame("Button", nil, content)
    row:SetSize(Recipes.ROW_WIDTH, ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    -- GF-006-H: the chosen row: the warm fill and a brass bar on its left (as
    -- the game's trade skill window keeps one highlight on the chosen row).
    row.selFill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.selFill:SetAllPoints()
    ns.Theme.color(row.selFill, ns.Theme.C.selFill)
    row.selFill:Hide()
    row.selBar = row:CreateTexture(nil, "BORDER")
    row.selBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.selBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    row.selBar:SetWidth(3)
    ns.Theme.color(row.selBar, ns.Theme.C.selLine)
    row.selBar:Hide()
    -- Hover: a light highlight under the text; the row stays readable.
    if row.SetHighlightTexture then
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(RECIPE_ICON, RECIPE_ICON)
    row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.name = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.name:SetPoint("LEFT", row, "LEFT", 40, 0)
    row.name:SetWidth(Recipes.COL_WHO - 40 - 8) -- GF-006-H: a long name ends in 「…」; the pane has it whole
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.who = row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    row.who:SetPoint("LEFT", row, "LEFT", Recipes.COL_WHO, 0)
    row.who:SetWidth(Recipes.COL_FEE - Recipes.COL_WHO - 8)
    row.who:SetJustifyH("LEFT")
    row.who:SetWordWrap(false)
    -- GF-002-E: 工錢 (the crafter's quote, R-4.4) and a visible 下單 / 我的工錢 button.
    row.feeTex = row:CreateTexture(nil, "ARTWORK"); row.feeTex:SetSize(18, 18)
    row.feeTex:SetPoint("LEFT", row, "LEFT", Recipes.COL_FEE, 0)
    row.fee = ns.freeText(row:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    row.fee:SetPoint("LEFT", row, "LEFT", Recipes.COL_FEE + 22, 0)
    row.fee:SetWidth(Recipes.COL_BUTTON - Recipes.COL_FEE - 22 - 8) -- GF-UI-C: never under 下單
    row.fee:SetJustifyH("LEFT")
    row.order = ns.OrdersUI.textButton(row, "我的工錢", function(self) Recipes.pressOrder(self:GetParent() or self.row) end, nil, Recipes.ORDER_W)
    row.order.row = row
    row.order:SetPoint("LEFT", row, "LEFT", Recipes.COL_BUTTON, 0)
    -- GF-009-10: 「尋找圖紙」 (a recipe-item icon after 下單), only when it applies.
    row.pattern = CreateFrame("Button", nil, row)
    row.pattern:SetSize(Recipes.PATTERN_SIZE, Recipes.PATTERN_SIZE)
    row.pattern:SetPoint("LEFT", row, "LEFT", Recipes.COL_PATTERN, 0)
    row.pattern.icon = row.pattern:CreateTexture(nil, "ARTWORK")
    row.pattern.icon:SetAllPoints()
    ns.Icons.set(row.pattern.icon, ns.RecipeLink and ns.RecipeLink.ICON or "Interface\\Icons\\INV_Scroll_03")
    if row.pattern.SetHighlightTexture then
        row.pattern:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    end
    row.pattern:SetScript("OnClick", function(self)
        local data = self:GetParent() and self:GetParent().data or row.data
        if data and ns.RecipeLink then ns.RecipeLink.find(data) end
    end)
    row.pattern:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.RecipeLink.LABEL, 1, 0.82, 0)
        GameTooltip:AddLine(ns.RecipeLink.TEXT.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row.pattern:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.pattern:Hide()
    row:EnableMouse(true)
    if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    -- GF-006-H (owner 2026-12-02: 「滑鼠移動到配方上還是可以有基本子視窗，只是點選
    -- 適用細節窗來看」): a basic tooltip (the game's recipe text: name,
    -- materials, the item) outside the toolkit window, beside the row's height,
    -- so it covers no row, no 下單 and not the detail pane. The crafters, fees
    -- and how-to lines are in the pane, not here.
    row:SetScript("OnEnter", function(self) Recipes.showRowTip(self) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button) Recipes.click(self, button) end)
    rowWidgets[i] = row
    return row
end
-- GF-006-H: icon 6 | name 40 (150) | 會做的人 198 (196: a hammer, a 6-character
-- name and 「等 NN 人」) | 工錢 402 (coin 18 + 148, as before) | 下單 580 (80:
-- 「我的工錢」 fits) | 尋找圖紙 664 (22) = 686.
Recipes.COL_WHO, Recipes.COL_FEE, Recipes.COL_BUTTON = 198, 402, 580
Recipes.ORDER_W = 80
Recipes.COL_PATTERN, Recipes.PATTERN_SIZE = 664, 22 -- GF-009-10: after 下單 (580 + 80 + 4), inside ROW_WIDTH

-- GF-006-H: the row's basic tooltip. Lines: the game's own (GameTooltip:
-- SetSpellByID: the recipe's name, materials and the item, as the old
-- tooltip began), else the name and the materials the toolkit knows; then
-- one line 「點一下在右邊看細節」. No crafters, no fees, no how-to lines.
Recipes.ROW_TIP_HINT = "點一下在右邊看細節"
Recipes.TIP_GAP = 6
function Recipes.showRowTip(row)
    local data = row and row.data
    if not data then return nil end
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    local shown = false
    if type(GameTooltip.SetSpellByID) == "function" then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, data.id) end
    -- The client knew nothing yet (no line): the toolkit's own lines instead.
    if shown and type(GameTooltip.NumLines) == "function" then
        local okn, n = pcall(GameTooltip.NumLines, GameTooltip)
        if not (okn and ns.num(n) and n > 0) then shown = false end
    end
    if not shown then
        GameTooltip:AddLine(data.name, 1, 1, 1)
        local r = ns.Prices and ns.Prices.cachedReagents(data.id) -- never asks the guild on a hover
        for _, x in ipairs(r and r.list or {}) do
            GameTooltip:AddLine((ns.OrdersUI.itemName(x.id) or ("#" .. x.id)) .. "  " .. x.n, 0.85, 0.85, 0.85)
        end
    end
    GameTooltip:AddLine(Recipes.ROW_TIP_HINT, 1, 0.82, 0)
    GameTooltip:Show()
    row.tipSide = Recipes.placeRowTip(row, GameTooltip)
    return row.tipSide
end

-- Where: left of the toolkit window when the screen has room there, else
-- right of it, at the row's height (the tooltip's middle on the row's middle;
-- kept on the screen). Only when neither side has room (the window as wide
-- as the screen): beside the row as every other list (Widgets.rowTip).
-- Returns "left", "right" or "row".
local function numOf(o, m)
    local f = o and o[m]
    if type(f) ~= "function" then return nil end
    local okv, v = pcall(f, o)
    return okv and ns.num(v) or nil
end
function Recipes.placeRowTip(row, tip)
    tip = tip or GameTooltip
    local win = _G[ns.Framework.WINDOW_NAME]
    local wl, wr = numOf(win, "GetLeft"), numOf(win, "GetRight")
    local rt, rb = numOf(row, "GetTop"), numOf(row, "GetBottom")
    local sw = numOf(UIParent, "GetWidth")
    local ws, us = numOf(win, "GetEffectiveScale") or 1, numOf(UIParent, "GetEffectiveScale") or 1
    local rs, ts = numOf(row, "GetEffectiveScale") or ws, numOf(tip, "GetEffectiveScale") or us
    local tw = numOf(tip, "GetWidth") or 0
    if tip.SetClampedToScreen then tip:SetClampedToScreen(true) end
    tip:ClearAllPoints()
    if wl and wr and rt and rb and sw and ws > 0 and us > 0 and ts > 0 then
        local gap = Recipes.TIP_GAP
        local need = (tw + gap) * ts / us              -- the tooltip in UIParent units
        local left, right = wl * ws / us, sw - wr * ws / us
        local y = (rt + rb) / 2 * rs / ts              -- the row's middle, in the tooltip's units
        if left >= need then
            tip:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", wl * ws / ts - gap, y)
            return "left"
        elseif right >= need then
            tip:SetPoint("LEFT", UIParent, "BOTTOMLEFT", wr * ws / ts + gap, y)
            return "right"
        end
    end
    -- Widgets.rowTip's place (not rowTip itself: its SetOwner would clear the lines).
    local p = ns.Widgets.tipPlace(row, tip)
    tip:SetPoint(p.point, row, p.relPoint, p.x, p.y)
    return "row"
end

-- The row button: 下單 when someone else can make it, else 我的工錢 for my own recipe.
-- GF-UI-B: in the order test mode (同步與診斷 → 測試) my own recipe can be ordered too.
function Recipes.rowAction(data)
    if not data then return nil end
    if data.unclaimed then return "order" end -- GF-044-A: nobody shares it: an order to the whole guild
    for _, m in ipairs(data.crafters or {}) do if not m.self then return "order" end end
    if data.mine and ns.Orders and ns.Orders.testOn() then return "order" end
    if data.mine then return "fee" end
    return nil
end
-- GF-UI-S: the lines the 選配方 window's row tooltip had, for a row that can be ordered.
function Recipes.orderTipLines(data)
    if Recipes.rowAction(data) ~= "order" then return {} end
    local O = ns.OrdersUI
    local fee, withMats = Recipes.rowFee(data)
    local kind = O.feeKind and O.feeKind(fee)
    local tag = kind ~= "unset" and O.FEE_TAG and O.FEE_TAG[withMats == true] or ""
    local feeLine = kind == "unset" and "工錢：灰色硬幣＝會做的人都還沒填工錢，下單時再和工匠談價格"
        or kind == "free" and ("工錢：禮物＝有工匠寫免費" .. tag)
        or ("工錢：最低 " .. O.money(fee) .. tag)
    return { { " ", 1, 1, 1 }, { feeLine, 0.85, 0.85, 0.85 },
        { "名字前的小錘子＝這位工匠目前有開「接單」", 0.85, 0.85, 0.85 },
        { Recipes.ORDER_HINT, 1, 0.82, 0 } }
end
Recipes.ORDER_HINT = "按右邊的「下單」：開始下單"
-- GF-006-E: the crafter an order starts with when the list was narrowed to
-- people: the one picked in 工匠, else the only crafter (not me) a name search
-- found. nil = the order popup chooses as before.
function Recipes.pickedCrafter(data)
    -- GF-006-H: the crafter chosen in the detail pane, for that recipe.
    local pick = Recipes.detailPick(data)
    if pick then return pick end
    if current.guid and current.guid ~= ns.Data.player().guid then
        for _, m in ipairs((data and data.crafters) or {}) do
            if m.guid == current.guid then return Share.authorOf(m.guid) end
        end
    end
    if data and data.byName then
        local only
        for _, m in ipairs(data.crafters or {}) do
            if not m.self then
                if only then return nil end
                only = m
            end
        end
        return only and Share.authorOf(only.guid) or nil
    end
    return nil
end

function Recipes.pressOrder(row)
    local data = row and row.data
    local action = Recipes.rowAction(data)
    if action == "order" then
        -- GF-035-H: an outside crafter picked, or nobody in the guild makes it: an order across guilds.
        local XR = ns.XgRecipes
        if XR and XR.enabled() and data.xg then
            local xm = Recipes.pickedOutside(data)
            if xm or not Recipes.hasGuildCrafter(data) then return XR.order(data, xm) end
        end
        local pick = ns.OrdersUI.pendingCrafter or Recipes.pickedCrafter(data)
        ns.OrdersUI.pendingCrafter, ns.OrdersUI.pendingMark = nil, nil
        return ns.OrdersUI.openOrder({ recipe = data.id, skill = data.skill, crafters = data.crafters, crafter = pick })
    elseif action == "fee" then
        return ns.OrdersUI.editFee({ recipe = data.id, skill = data.skill })
    end
end

function Recipes.professionsInIndex(index)
    local list = {}
    for skill in pairs(index) do list[#list + 1] = skill end
    local CS = ns.ClassServices
    table.sort(list, function(a, b)
        -- GF-041-A: the class services after every profession.
        local ca, cb = CS and CS.isSkill(a) or false, CS and CS.isSkill(b) or false
        if ca ~= cb then return cb end
        if ca and cb then return CS.order(a) < CS.order(b) end -- GF-042-A: as CS.SKILL_ORDER
        local sa, sb = ns.Professions.isSecondary({ skillLineID = a }), ns.Professions.isSecondary({ skillLineID = b })
        if sa ~= sb then return not sa end
        return a < b
    end)
    return list
end

-- Professions on the page: the ones in the index (only the member's own
-- when the page is filtered to one member).
function Recipes.pageSkills(index)
    local skills = Recipes.professionsInIndex(index)
    -- GF-035-H: and the professions only crafters outside the guild have (switch on, not 只看公會).
    if not current.guid and ns.XgRecipes and ns.XgRecipes.enabled() then
        local extra = ns.XgRecipes.skills()
        if #extra > 0 then
            local all = {}
            for _, s in ipairs(skills) do all[s] = true end
            for _, s in ipairs(extra) do all[s] = true end
            skills = Recipes.professionsInIndex(all)
        end
    end
    -- GF-044-A: 全部: every profession with a list and every class service too.
    if not current.guid and current.all then
        local all = {}
        for _, s in ipairs(skills) do all[s] = true end
        for _, s in ipairs(Recipes.allSkills()) do all[s] = true end
        skills = Recipes.professionsInIndex(all)
    end
    if not current.guid then return skills end
    local mine = {}
    for _, s in ipairs(skills) do
        for _, c in ipairs(index[s].crafters) do if c.guid == current.guid then mine[#mine + 1] = s; break end end
    end
    return mine
end

function Recipes.skillOptions()
    local list = {}
    for _, s in ipairs(Recipes.pageSkills(lastIndex)) do
        list[#list + 1] = { value = s, text = professionName(s), icon = ns.Icons.professionIcon(s) }
    end
    return list
end

-- The ticked professions among those on the page (all by default).
function Recipes.selectedSkills(skills)
    local b = Recipes.skillChoice
    if not b then return skills end
    local out = {}
    for _, s in ipairs(skills) do if b.isOn(s) then out[#out + 1] = s end end
    return out
end

-- "全部專業" / "烹飪" / "3 個專業" / "未選" (GF-UI-B: 2-4 characters)
function Recipes.skillSummary(b)
    local list = b.options()
    if b.selected == nil then return "全部專業" end
    local on = {}
    for _, o in ipairs(list) do if b.isOn(o.value) then on[#on + 1] = o end end
    if #on == 0 then return "未選" end
    if #on == #list then return "全部專業" end
    if #on == 1 then return on[1].text end
    return #on .. " 個專業"
end

Recipes.WHO_OPTIONS = {
    { value = "me", text = "我" },
    { value = "others", text = "別人" },
}

-- 會做的人 as rows() wants it: nil (both), "mine", "others" or "none".
function Recipes.whoFilter()
    local b = Recipes.whoChoice
    if not b or b.selected == nil then return nil end
    local me, others = b.isOn("me"), b.isOn("others")
    if me and others then return nil end
    if me then return "mine" end
    if others then return "others" end
    return "none"
end

-- GF-006-E: 工匠 drop-down: 全部, then every member with shared recipes in
-- the index (the index is built from the roster, so someone who left is not
-- there), online first, then by name. Cached on the index table.
Recipes.CRAFTER_ALL = "全部"
local crafterOpts = setmetatable({}, { __mode = "k" })
-- GF-006-H (owner 2026-12-02: 「如果配方很多人都會，篩選器是否需要調整?」):
-- the ones taking orders (any profession, a hammer in front) and online come
-- first: taking orders and online, taking orders, online, the rest; then by
-- name. The list itself shows W.DROP_ROWS lines and scrolls (wheel, up / down),
-- kept on the screen, however many members. Cached on the index and the
-- order ledger's version (taking orders changes without a new index).
function Recipes.crafterOptions(index)
    if not index then return { { value = nil, text = Recipes.CRAFTER_ALL } } end
    local O = ns.Orders
    local lv = O and O.ledger and O.ledger.version or 0
    local cached = crafterOpts[index]
    if cached and cached.lv == lv then return cached.list end
    local seen, list = {}, {}
    for _, p in pairs(index) do
        for _, m in ipairs(p.crafters or {}) do
            if m.guid and not seen[m.guid] then
                seen[m.guid] = true
                local active = O and O.isActiveAny(m.guid) or false
                list[#list + 1] = { value = m.guid, online = m.online == true, active = active,
                    text = (active and (ns.OrdersUI.tex("hammer", 16) .. " ") or "") .. ns.shortName(m.name),
                    key = Recipes.crafterKey(m.name) }
            end
        end
    end
    local function rank(it) return (it.active and 0 or 2) + (it.online and 0 or 1) end
    table.sort(list, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        if a.key ~= b.key then return a.key < b.key end
        return a.value < b.value
    end)
    table.insert(list, 1, { value = nil, text = Recipes.CRAFTER_ALL })
    crafterOpts[index] = { lv = lv, list = list }
    return list
end

-- GF-UI-B: 2-4 characters on the button.
function Recipes.whoSummary()
    local w = Recipes.whoFilter()
    if w == "mine" then return "我的" end
    if w == "others" then return "別人的" end
    if w == "none" then return "未選" end
    return "所有人"
end

-- Fill the pooled rows with the recipes in view (GF-001-D14).
function Recipes.layoutRows()
    if not scroll then return end
    local offset = ns.num((scroll:GetVerticalScroll())) or 0
    local h = ns.num((scroll:GetHeight())) or 0
    if h <= 0 then h = 400 end
    local count = math.ceil(h / ROW_HEIGHT) + 1
    local first = math.max(1, math.floor(offset / ROW_HEIGHT) + 1)
    local RL = ns.RecipeLink
    local ctx = RL and RL.context() -- GF-009-10: one read of my professions per pass
    for k = 1, math.max(count, #rowWidgets) do
        local i = first + k - 1
        local data = k <= count and shownRows[i] or nil
        local row = rowWidgets[k] or (data and newRow(k)) or nil
        if row then
            if data then
                row.data = data
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
                ns.stripe(row.bg, i) -- GF-UI-B: the shared stripe
                Recipes.setIcon(row.icon, data.id, data.skill)
                row.name:SetText(data.fav and (Recipes.starText(1) .. data.name) or data.name) -- GF-036-A
                row.who:SetText(Recipes.crafterText(data.crafters, data.skill))
                local online = data.crafters[1] and data.crafters[1].online
                if online then row.who:SetTextColor(0.4, 1, 0.4) else row.who:SetTextColor(0.8, 0.8, 0.8) end
                -- GF-006-F: 「35 銀（含料）」/「35 銀（自備料）」/「沒填」.
                local fee, withMats = Recipes.rowFee(data)
                ns.OrdersUI.showFee(row.feeTex, row.fee, fee)
                row.fee:SetText(ns.OrdersUI.feeText(fee, withMats == true))
                if data.unclaimed then -- GF-044-A: 「還沒人登記」, no fee
                    row.who:SetText(Recipes.ALL_TEXT.nobody); row.who:SetTextColor(0.6, 0.6, 0.6)
                    row.feeTex:Hide(); row.fee:SetText("")
                end
                local action = Recipes.rowAction(data)
                if action then
                    row.order:SetText(action == "order" and "下單" or "我的工錢")
                    row.order.action = action
                    row.order:Show()
                else
                    row.order:Hide(); row.order.action = nil
                end
                local pattern = RL and RL.canFind(data, ctx) or nil
                row.pattern.itemID = pattern
                if pattern then row.pattern:Show() else row.pattern:Hide() end
                local chosen = Recipes.isSelected(data)
                if chosen then row.selFill:Show(); row.selBar:Show() else row.selFill:Hide(); row.selBar:Hide() end
                if row.LockHighlight then if chosen then row:LockHighlight() else row:UnlockHighlight() end end
                row:Show()
            else
                row:Hide(); row.data = nil
            end
        end
    end
end
function Recipes.rowFrames() return rowWidgets end
function Recipes.scrollFrame() return scroll end -- GF-006-H (tests: scroll to a row)
-- All rows of the current list (offline tests).
function Recipes.shownRows() return shownRows end

-- GF-UI-B (GF-UI-A §2.3 item 2): short names in the middle of the list,
-- never sentences; with no profession ticked, a grey profession icon.
Recipes.BUILDING_TEXT = "整理中"
Recipes.EMPTY_TEXT = { none = "沒有配方", noSkill = "未選專業", noMatch = "目前的篩選沒有符合的配方" }
-- GF-066-A (owner 0.16.72: 個人頁面「配方」帶來的工匠篩選，換頁回來還在，以為配方頁壞了):
-- the 工匠 filter on a line over the list (with 清除), and an empty list under
-- any filter says so, with 清除篩選 (every filter off: the page as first opened).
Recipes.CRAFTER_LINE = { text = "只看工匠：%s", clear = "清除", clearAll = "清除篩選" }
Recipes.CRAFTER_LINE_X, Recipes.CRAFTER_LINE_W, Recipes.CRAFTER_CLEAR_W = 470, 170, 56
local function setEmpty(text, icon, clearAll)
    emptyLine:SetText(text or "")
    if Recipes.emptyClear then
        if clearAll then Recipes.emptyClear:Show() else Recipes.emptyClear:Hide() end
    end
    if Recipes.emptyIcon then
        if icon then
            ns.Icons.set(Recipes.emptyIcon, icon)
            if Recipes.emptyIcon.SetDesaturated then Recipes.emptyIcon:SetDesaturated(true) end
            Recipes.emptyIcon:Show()
        else
            Recipes.emptyIcon:Hide()
        end
    end
end

function Recipes.refresh()
    if not panel then return end
    local index = Recipes.indexSoon(function()
        if ns.Framework.isModuleShown("recipes") then Recipes.refresh() end
    end)
    if not index then
        shownRows = {}
        content:SetHeight(1)
        Recipes.layoutRows()
        Recipes.syncDetail()
        setEmpty(Recipes.BUILDING_TEXT)
        filterLine:SetText("")
        clearFilter:Hide()
        Recipes.syncCrafterLine()
        return
    end
    lastIndex = index
    local skills = Recipes.pageSkills(index)
    local chosen = Recipes.selectedSkills(skills)
    current.skills = chosen
    if Recipes.skillChoice then Recipes.skillChoice.refreshText() end
    if Recipes.whoChoice then Recipes.whoChoice.refreshText() end
    if Recipes.crafterChoice then
        local items = Recipes.crafterOptions(index)
        if current.guid then
            local found = false
            for _, it in ipairs(items) do if it.value == current.guid then found = true end end
            if not found then
                -- Opened on a member who shares no recipes (roster 看配方): name
                -- them on the button; someone not in the roster is dropped.
                local name
                for _, m in ipairs((ns.Roster.current() or { members = {} }).members) do
                    if m.guid == current.guid then name = m.name end
                end
                if name then
                    local copy = {}
                    for i, it in ipairs(items) do copy[i] = it end
                    copy[#copy + 1] = { value = current.guid, text = ns.shortName(name) }
                    items = copy
                else
                    current.guid = nil
                end
            end
        end
        if Recipes.crafterChoice.items ~= items then Recipes.crafterChoice.setItems(items) end
        Recipes.crafterChoice.setValue(current.guid)
    end
    local opts = { online = current.online, who = Recipes.whoFilter(), active = current.active, fee = current.fee }
    local rows = Recipes.rowsFor(index, chosen, current.query, current.guid, opts)
    -- GF-035-H: the crafters outside the guild (switch on; 只看公會／全部／只看外面).
    local XR = ns.XgRecipes
    if XR then rows = XR.mergeRows(rows, chosen, current.query, opts, current.guid) end
    -- GF-040-A: 部位／屬性 (全部 = no filter).
    rows = Recipes.applyAttr(rows, current.slot, current.stat)
    -- GF-036-A: starred first; 只看最愛 (nothing starred and the box off: unchanged).
    rows = Recipes.applyFav(rows, current.favOnly)
    -- GF-044-A: 全部, or a search: the recipes and services nobody shares, after the others.
    rows = Recipes.withUnclaimed(index, rows, opts)
    Recipes.syncScope()
    Recipes.syncFav()
    shownRows = rows
    content:SetHeight(math.max(1, #rows * ROW_HEIGHT))
    Recipes.layoutRows()
    -- GF-066-A: the 工匠 counts as a filter too (its page shows only that member's professions).
    local filtered = Recipes.anyFilter()
    if #rows > 0 then
        setEmpty("") -- GF-044-A: rows nobody shares, on a page with no profession shared
    elseif #chosen == 0 and #skills > 0 then
        setEmpty(Recipes.EMPTY_TEXT.noSkill, ns.RECIPE_ICON or "Interface\\Icons\\INV_Scroll_04")
    elseif filtered then
        setEmpty(Recipes.EMPTY_TEXT.noMatch, nil, true)
    elseif #skills == 0 then
        setEmpty(Recipes.EMPTY_TEXT.none)
    elseif #chosen == 0 then
        setEmpty(Recipes.EMPTY_TEXT.noSkill, ns.RECIPE_ICON or "Interface\\Icons\\INV_Scroll_04")
    else
        setEmpty(Recipes.EMPTY_TEXT.none)
    end
    -- GF-001-D16: my professions whose recipes were never recorded.
    if Recipes.unrecordedLine then
        local missing = Recipes.unrecorded()
        if #missing > 0 then
            local names = {}
            for i, sk in ipairs(missing) do if i <= 2 then names[#names + 1] = professionName(sk) end end
            Recipes.unrecordedLine:SetText(string.format(Recipes.UNRECORDED_TEXT, table.concat(names, "、") .. (#missing > 2 and "等" or "")))
            Recipes.unrecordedLine:Show(); Recipes.openButton:Show()
        else
            Recipes.unrecordedLine:SetText(""); Recipes.unrecordedLine:Hide(); Recipes.openButton:Hide()
        end
        Recipes.placeList(#missing > 0)
    end
    -- GF-006-E: the 工匠 drop-down shows the name (and has 全部); the line keeps
    -- the count. GF-066-A: 「只看工匠：名字」 and 清除 over the list as well.
    Recipes.syncCrafterLine()
    filterLine:SetText((#chosen > 0 or #rows > 0) and string.format("%d 個配方", #rows) or "")
    clearFilter:Hide()
    Recipes.syncDetail()
end

Recipes.SEARCH_DELAY = 0.15
Recipes.SEARCH_HINT = "配方或人名"

-- Open the page, optionally on one member (GUID) and one profession (then
-- only that one is ticked).
-- GF-066-A: a crafter brought here this way (個人頁面「配方」, 名冊「看配方」,
-- 我的服務, 所有人…) is for this opening only: the page opened again from the
-- module list or the window comes back without it. A crafter picked in the
-- 工匠 drop-down stays (as before).
local linkOpening = false
function Recipes.show(guid, skill)
    current.guid = guid
    current.guidLink = guid ~= nil or nil
    linkOpening = true
    local okOpen, err = pcall(ns.Framework.open, "recipes")
    linkOpening = false
    if not okOpen then error(err, 0) end
    if skill and Recipes.skillChoice then Recipes.skillChoice.selected = { [skill] = true } end
    Recipes.refresh()
end

-- GF-040-A: set 部位 / 屬性 (nil = 全部; an unknown key = 全部), as the menus do.
function Recipes.setAttr(slot, stat)
    current.slot = Recipes.concept(slot) and slot or nil
    current.stat = Recipes.concept(stat) and stat or nil
    if Recipes.slotChoice then Recipes.slotChoice.value = current.slot; Recipes.slotChoice.refreshText() end
    if Recipes.statChoice then Recipes.statChoice.value = current.stat; Recipes.statChoice.refreshText() end
    Recipes.refresh()
end
function Recipes.attrState() return current.slot, current.stat end

-- GF-UI-S (owner 2026-11-28): 製作委託's ＋下單 comes here (the 選配方 window is
-- gone): every member's recipes, the other filters as they were, the cursor in 搜尋.
function Recipes.forOrder()
    Recipes.show(nil)
    if search and search.SetFocus then search:SetFocus() end
    return panel
end

-- Enter in 搜尋: the first row that can be ordered opens the order popup (as the
-- 選配方 window did); nil when none.
function Recipes.orderFirst()
    for _, data in ipairs(shownRows) do
        if Recipes.rowAction(data) == "order" then return Recipes.pressOrder({ data = data }) end
    end
    return nil
end

---------------------------------------------------------------------------
-- GF-044-A (owner 2026-12-13: 「下單的部分，因為可以用不指定的訂單（公會或公共），
-- 所以不應該是只有在已知配方中選擇，包含職業服務也是一樣」): recipes and class
-- services nobody in the guild has shared can be ordered too, as an order
-- to the whole guild (不指定; 不限定 too while the cross-guild switch is on).
--   * 「有人會做／全部」 on the list's header line (default 有人會做: the page
--     as in 0.16.60). 全部 adds every recipe of RecipeListData and every class
--     service (portals of my own faction) nobody shares, after the others.
--   * A search always looks through them all (the ones nobody shares after
--     the others); with 有人會做 nothing changes while the box is empty.
--   * An item dragged onto 搜尋, or an item / recipe link put into it: the
--     recipes that make that item (the crafted item from GetRecipeSchematic,
--     Recipes.product, looked up the first time it is asked), or that recipe
--     (also one not on the list, 清單外).
-- Nothing of this runs while the list is 有人會做 and the box is empty: the
-- default page builds its index as before (GF-001-D14).
---------------------------------------------------------------------------

Recipes.ALL_TEXT = {
    mine = "有人會做", all = "全部", nobody = "還沒人登記",
    pick = "還沒人登記會做：下單是不指定的公會單",
}
Recipes.ALL_OPTIONS = { { value = nil, text = Recipes.ALL_TEXT.mine }, { value = "all", text = Recipes.ALL_TEXT.all } }
-- On the list's header line. GF-046-A (owner: read as a second 工錢 filter): at
-- its left end with its own name, 「列出 [有人會做] 配方」; 配方 (was x 60) after it.
Recipes.ALL_LABEL, Recipes.ALL_LABEL_X, Recipes.HEAD_NAME_X = "列出", 20, 168
Recipes.ALL_X, Recipes.ALL_W, Recipes.ALL_Y = 66, 92, -113

function Recipes.allOn() return current.all == true end
function Recipes.setAll(on)
    current.all = on and true or nil
    if Recipes.allChoice then Recipes.allChoice.value = current.all and "all" or nil; Recipes.allChoice.refreshText() end
    Recipes.refresh()
    return current.all == true
end

-- Every profession with a fixed recipe list, then the class services.
function Recipes.allSkills()
    local set = {}
    local RL = ns.RecipeList
    for _, s in ipairs(RL and RL.skills() or {}) do set[s] = true end
    local CS = ns.ClassServices
    for _, s in ipairs(CS and CS.SKILL_ORDER or {}) do set[s] = true end
    return Recipes.professionsInIndex(set)
end

-- Every recipe of a profession (the fixed list), or every service of a class
-- service "profession" (portals: only my faction's; every one when unknown).
function Recipes.allIdsOf(skill)
    local CS = ns.ClassServices
    if CS and CS.isSkill(skill) then
        local mine = CS.myFaction()
        local out = {}
        for _, id in ipairs(CS.ids(skill)) do
            local s = CS.get(id)
            if not (mine and s.faction and s.faction ~= mine) then out[#out + 1] = id end
        end
        return out
    end
    local D = ns.RecipeListData
    return (D and D.lists and D.lists[skill]) or {}
end

-- The rows nobody in the guild shares are added only with no filter about
-- crafters (只看在線, 接單中, 工錢, 會做的人 我／別人, 工匠, 只看外面).
function Recipes.unclaimedWanted(opts)
    if not (current.all or current.query ~= "" or current.item or current.link) then return false end
    opts = opts or {}
    if current.guid or opts.online or opts.active or opts.fee ~= nil or opts.who ~= nil then return false end
    local XR = ns.XgRecipes
    if XR and XR.enabled() and XR.scope() == "x" then return false end
    return true
end

-- Item and recipe links in 搜尋 --------------------------------------------
-- A recipe link: |Henchant:id| (the trade skill window), |Hspell:id| or |Htrade:...:id|.
function Recipes.recipeFromText(text)
    text = str(text)
    local id = text:match("|Henchant:(%d+)") or text:match("|Hspell:(%d+)") or text:match("|Htrade:[^:|]*:(%d+)")
    id = tonumber(id)
    if id and id > 0 then return id end
    return nil
end
function Recipes.itemFromText(text)
    local id = tonumber(str(text):match("|Hitem:(%d+)"))
    if id and id > 0 then return id end
    return nil
end

-- The profession of a recipe: the client's word, the fixed list, the guild's index, a class service.
function Recipes.skillForRecipe(id)
    local CS = ns.ClassServices
    local s = CS and CS.get(id)
    if s then return s.skill end
    local skill = Recipes.skillOfRecipe(id)
    if skill then return skill end
    local RL = ns.RecipeList
    for _, sk in ipairs(RL and RL.skills() or {}) do if RL.index(sk, id) then return sk end end
    for sk, p in pairs(lastIndex or {}) do if p.recipes and p.recipes[id] then return sk end end
    return nil
end

-- The recipes that make an item: { [skill] = { [id] = true } }. The crafted
-- items are asked once per recipe (Recipes.product keeps them).
function Recipes.recipesOfItem(itemID, index)
    local out, n = {}, 0
    if not itemID then return out, n end
    local function try(skill, id)
        if Recipes.product(id) == itemID then
            out[skill] = out[skill] or {}
            if not out[skill][id] then out[skill][id] = true; n = n + 1 end
        end
    end
    local CS = ns.ClassServices
    for _, skill in ipairs(Recipes.allSkills()) do
        if not (CS and CS.isSkill(skill)) then
            for _, id in ipairs(Recipes.allIdsOf(skill)) do try(skill, id) end
        end
    end
    for skill, p in pairs(index or lastIndex or {}) do
        if not (CS and CS.isSkill(skill)) then
            for id in pairs(p.recipes or {}) do try(skill, id) end
        end
    end
    return out, n
end

-- What 搜尋 holds (the box's text; links become the name, the link kept aside).
-- Returns "item", "recipe" or nil.
function Recipes.takeSearchText(text)
    local recipe = Recipes.recipeFromText(text)
    local item = not recipe and Recipes.itemFromText(text) or nil
    if not (recipe or item) then return nil end
    local name
    if recipe then
        current.link = { id = recipe, skill = Recipes.skillForRecipe(recipe) }
        current.item = nil
        name = Recipes.knownName(recipe) or str(text):match("|h%[(.-)%]|h") or ""
    else
        local info = ns.Widgets.itemInfo(item)
        name = str(info and info.name)
        if name == "" then name = str(text):match("|h%[(.-)%]|h") or "" end
        current.item = { id = item, name = name, skills = Recipes.recipesOfItem(item) }
        current.link = nil
    end
    current.linkName = name
    current.query = name
    if search and search.SetText then search:SetText(name) end
    Recipes.refresh()
    return recipe and "recipe" or "item"
end

-- An item on the cursor dropped onto 搜尋 (from the bags, a bank, a link).
function Recipes.takeCursorItem()
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" or type(itemID) ~= "number" then return false end
    if type(ClearCursor) == "function" then ClearCursor() end
    local info = ns.Widgets.itemInfo(itemID)
    local link = info and info.link
    Recipes.takeSearchText((type(link) == "string" and link:find("|Hitem:", 1, true)) and link
        or ("|Hitem:" .. itemID .. "|h[" .. str(info and info.name) .. "]|h"))
    return true
end

-- The text in 搜尋 changed: a typed text forgets the item / recipe it came from.
function Recipes.searchChanged(text)
    text = str(text)
    if text:find("|H", 1, true) then return Recipes.takeSearchText(text) end
    if (current.item or current.link) and text ~= current.linkName then
        current.item, current.link, current.linkName = nil, nil, nil
    end
    return nil
end

-- Shift-click on an item or a recipe while 搜尋 has focus (the game puts links into the chat box).
local linksHooked = false
function Recipes.hookSearchLinks()
    if linksHooked or type(hooksecurefunc) ~= "function" then return end
    linksHooked = true
    local function onLink(link)
        if search and search.HasFocus and search:HasFocus() and ns.Framework.isModuleShown("recipes") then
            Recipes.takeSearchText(link)
        end
    end
    if type(ChatEdit_InsertLink) == "function" then pcall(hooksecurefunc, "ChatEdit_InsertLink", onLink) end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then
        pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", onLink)
    end
end

-- The rows ------------------------------------------------------------------

-- A row of a recipe the guild's index has (no filter: unclaimedWanted says none is on).
local function indexRow(p, skill, id, name)
    local list = {}
    local mine = false
    for _, m in ipairs(p.recipes[id] or {}) do
        list[#list + 1] = m
        if m.self then mine = true end
    end
    if ns.Orders and #list > 1 then ns.Orders.sortCrafters(list, skill) end
    return { id = id, name = name, crafters = list, mine = mine, skill = skill }
end

-- The rows of recipes nobody shares (and, for an item or a recipe link, the
-- shared ones the name search missed), by name. have = { ["skill:id"] = true }
-- of the rows already in the list.
function Recipes.unclaimedRows(index, query, have)
    local out = {}
    local b = Recipes.skillChoice
    local q = ns.keyName(query or "")
    local use = q ~= "" and Recipes.parseUse(query) or nil
    local item, link = current.item, current.link
    local CS = ns.ClassServices
    local function add(skill, id, name, p)
        local k = skill .. ":" .. id
        if have[k] then return end
        have[k] = true
        local row
        if p and p.recipes and p.recipes[id] then
            if not (item or link) then return end -- shared: the name search already decided
            row = indexRow(p, skill, id, name)
        else
            row = { id = id, name = name, crafters = {}, mine = false, skill = skill, unclaimed = true }
        end
        out[#out + 1] = row
    end
    for _, skill in ipairs(Recipes.allSkills()) do
        if not b or b.isOn(skill) then
            local p = index and index[skill]
            local hits = item and item.skills and item.skills[skill]
            -- An item the client named no recipe for: the name search (below) decides.
            local byItem = item and next(item.skills or {}) ~= nil
            for _, id in ipairs((not byItem or hits) and Recipes.allIdsOf(skill) or {}) do
                local known = p and p.recipes and p.recipes[id]
                if not known or hits then
                    local name = Recipes.name(id)
                    local match
                    if byItem then match = hits[id]
                    elseif link then match = link.id == id
                    elseif q == "" then match = true
                    else
                        -- an unknown name ("配方 #id") is never a match for a search
                        match = (Recipes.knownName(id) ~= nil and searchKey(name):find(q, 1, true) ~= nil)
                            or (use ~= nil and Recipes.usageMatch(id, name, use))
                    end
                    if match then add(skill, id, name, p) end
                end
            end
            -- An item made by a recipe outside the list that a member shares.
            if hits and p then
                for id in pairs(hits) do add(skill, id, Recipes.name(id), p) end
            end
        end
    end
    -- A recipe link: that recipe, even outside the list (its profession known).
    if link and link.skill and (not b or b.isOn(link.skill)) then
        add(link.skill, link.id, Recipes.name(link.id), index and index[link.skill])
    end
    table.sort(out, function(x, y)
        if (x.unclaimed == true) ~= (y.unclaimed == true) then return not x.unclaimed end
        if x.name ~= y.name then return x.name < y.name end
        if x.id ~= y.id then return x.id < y.id end
        return x.skill < y.skill
    end)
    return out
end

-- rows (as the page made them) and the ones nobody shares after them.
function Recipes.withUnclaimed(index, rows, opts)
    if not Recipes.unclaimedWanted(opts) then return rows end
    local have = {}
    for _, r in ipairs(rows) do have[r.skill .. ":" .. r.id] = true end
    -- An item or a recipe link: only what makes it (the name search may have found others of that name).
    if current.item or current.link then
        local keep = {}
        for _, r in ipairs(rows) do
            local hits = current.item and current.item.skills and current.item.skills[r.skill]
            local okRow = (hits and hits[r.id]) or (current.link and current.link.id == r.id)
            if okRow or (current.item and Recipes.product(r.id) == current.item.id) then keep[#keep + 1] = r end
        end
        -- Nothing makes it as far as the client knows: the name search stays.
        if #keep > 0 or (current.item and next(current.item.skills or {}) ~= nil) or current.link then rows = keep end
    end
    local extra = Recipes.unclaimedRows(index, current.query, have)
    if #extra == 0 then return rows end
    -- Shared ones an item search found first, then the ones nobody shares;
    -- 部位／屬性 and 最愛 on each part, so a star never lifts one above the other.
    local more, nobody = {}, {}
    for _, r in ipairs(extra) do if r.unclaimed then nobody[#nobody + 1] = r else more[#more + 1] = r end end
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r end
    for _, part in ipairs({ more, nobody }) do
        if #part > 0 then
            part = Recipes.applyFav(Recipes.applyAttr(part, current.slot, current.stat), current.favOnly)
            for _, r in ipairs(part) do out[#out + 1] = r end
        end
    end
    return out
end

-- GF-001-D20 layout: one filter line at the top, like the roster's:
-- 搜尋 [box]  專業 [v]  會做的人 [v]  [ ] 只看在線   N 個配方
local FILTER_Y = -44

local function label(p, text, x, y)
    local l = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    l:SetPoint("TOPLEFT", p, "TOPLEFT", x, (y or FILTER_Y) - 6)
    l:SetText(text)
    return l
end
local FILTER_Y2 = FILTER_Y - 38
-- GF-UI-C (owner: 「選項沒對齊」): one grid for both filter lines. Four
-- columns 250 px apart; a field name at the column's x, its control 80 px
-- further (room for 4 characters); check boxes at the column's x.
Recipes.COLS, Recipes.CONTROL_DX = { 22, 272, 522, 772 }, 80
Recipes.CRAFTER_W = 130
-- GF-040-A: 部位／屬性 in column 4 of the second line, each a 2-character field
-- name (labelWidth 40) and a 100 px choice; ends at 1072, inside the pane's 1076.
Recipes.ATTR_W = 100
Recipes.ATTR_X = { slotLabel = 772, slot = 816, statLabel = 928, stat = 972 }
-- 「…還沒記到配方」 under the list: the list ends UNRECORDED_ROOM higher while it shows.
Recipes.LIST_BOTTOM, Recipes.UNRECORDED_ROOM, Recipes.UNRECORDED_Y = 24, 36, -636

---------------------------------------------------------------------------
-- GF-006-H (owner 0.16.36: 「讓右邊有一個細節窗 點選時，不在用子視窗，而是為有
-- 定的細節顯示在細節窗 那邊也可以顯示所有會做的工匠，因為人數可能很多」): the
-- detail pane, fixed on the right of the list (not a pop-up). A click on a
-- row shows that recipe: icon and name, profession, materials (count and how
-- many are in my bags), the game's text of the recipe, every crafter (online
-- and taking orders first, each with their fee; a click picks one), and
-- 「下單」 (to the crafter picked, else as the row's 「下單」). The item's own
-- tooltip only on the product and material icons in the pane.
-- As the game's trade skill window and Skillet-Classic: one chosen row, a
-- detail part beside it, the materials with what I have.
---------------------------------------------------------------------------

Recipes.DETAIL_Y, Recipes.DETAIL_H = -118, 538 -- 680 px page: from under the filters to 24 px above the bottom
Recipes.DETAIL_ROW_H = 26
Recipes.DETAIL_MATS, Recipes.DETAIL_CRAFTERS = 4, 5 -- rows in view; more scroll
Recipes.DETAIL_TEXT = {
    hint = "點左邊的配方看細節",
    mats = "材料（背包／需要）", desc = "說明", who = "會做的人（%d）",
    bag = "%d/%d", need = "需 %d", matsUnknown = "還不知道要哪些材料：已向線上會友詢問",
    noDesc = "遊戲沒有給這個配方的說明",
    picked = "下單給：%s", pickHint = "點一位工匠＝指定他；再點一次取消",
}
local detail -- the pane
-- The chosen recipe (id + skill: the same recipe can be in two professions'
-- lists), its row data, the crafter picked (GUID) and the two scroll offsets.
local sel = { matOffset = 0, crafterOffset = 0 }
Recipes.selection = sel

-- GF-035-H: what sel.pick holds for a crafter: the GUID of a member; for a
-- crafter outside the guild (no GUID) 「x:」 and the author key.
local function pickId(m)
    if not m then return nil end
    return m.guid or (m.key and ("x:" .. m.key)) or nil
end
Recipes.pickId = pickId

-- The outside crafter picked for this row, or nil.
function Recipes.pickedOutside(data)
    if not (data and sel.pick and Recipes.isSelected(data)) then return nil end
    for _, m in ipairs(data.crafters or {}) do
        if m.outside and pickId(m) == sel.pick then return m end
    end
    return nil
end
-- Someone in the guild (not me) makes it.
function Recipes.hasGuildCrafter(data)
    for _, m in ipairs((data and data.crafters) or {}) do
        if not m.outside and not m.self then return true end
    end
    return false
end

function Recipes.isSelected(data)
    return data ~= nil and sel.id ~= nil and sel.id == data.id and sel.skill == data.skill
end

function Recipes.select(data)
    if not data then
        sel.id, sel.skill, sel.data, sel.pick = nil, nil, nil, nil
    else
        if not Recipes.isSelected(data) then
            sel.pick, sel.matOffset, sel.crafterOffset = nil, 0, 0
            -- GF-035-H: who outside can make it (Y; at most once in 30 s).
            local XR = ns.XgRecipes
            if XR and XR.enabled() and XR.scope() ~= "g" then XR.ask(data.id) end
        end
        sel.id, sel.skill, sel.data = data.id, data.skill, data
    end
    Recipes.layoutRows()
    Recipes.fillDetail()
    return sel.data
end

-- The author to order from when this row is the chosen one and a crafter is
-- picked in the pane (myself only in the order test mode).
function Recipes.detailPick(data)
    if not (data and sel.pick and Recipes.isSelected(data)) then return nil end
    for _, m in ipairs(data.crafters or {}) do
        if m.guid == sel.pick then
            if m.self and not (ns.Orders and ns.Orders.testOn()) then return nil end
            return Share.authorOf(m.guid)
        end
    end
    return nil
end

-- After a redraw of the list: the chosen recipe's new row data, or nothing
-- when a filter or the search took it out (the pane empties).
function Recipes.syncDetail()
    if sel.id then
        local found
        for _, d in ipairs(shownRows) do
            if d.id == sel.id and d.skill == sel.skill then found = d; break end
        end
        if not found then
            sel.id, sel.skill, sel.data, sel.pick = nil, nil, nil, nil
        else
            sel.data = found
            if sel.pick then
                local still = false
                for _, m in ipairs(found.crafters) do if pickId(m) == sel.pick then still = true; break end end
                if not still then sel.pick = nil end
            end
        end
    end
    Recipes.fillDetail()
end

-- The game's text of a recipe (what the old row tooltip showed under the
-- name): the tooltip data when the client has it, else the spell's
-- description; "" when neither (asked again next time).
local descCache = {}
function Recipes.description(id)
    if not id then return "" end
    local CS = ns.ClassServices
    if CS and CS.isService(id) then return CS.description(id) end -- GF-041-A
    if descCache[id] then return descCache[id] end
    local lines = {}
    local TI = rawget(_G, "C_TooltipInfo")
    if type(TI) == "table" and type(TI.GetSpellByID) == "function" then
        local okTip, info = pcall(TI.GetSpellByID, id)
        if okTip and type(info) == "table" and type(info.lines) == "table" then
            for i, l in ipairs(info.lines) do
                local t = type(l) == "table" and l.leftText
                if i > 1 and type(t) == "string" and t ~= "" then lines[#lines + 1] = t end
            end
        end
    end
    if #lines == 0 then
        local f = (type(C_Spell) == "table" and C_Spell.GetSpellDescription) or rawget(_G, "GetSpellDescription")
        local d = type(f) == "function" and ns.call(f, id) or nil
        if type(d) == "string" and d ~= "" then lines[1] = d end
    end
    local text = table.concat(lines, "\n")
    if text ~= "" then descCache[id] = text end
    return text
end

-- Orders.onCustom stored a material list a member sent (OrdersUI.reagentsArrived).
function Recipes.reagentsArrived(recipe)
    if detail and sel.data and sel.id == recipe then Recipes.fillDetail(); return true end
    return false
end

local function itemTip(owner, itemID, spellID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local shown = false
    if itemID and type(GameTooltip.SetItemByID) == "function" then shown = pcall(GameTooltip.SetItemByID, GameTooltip, itemID) end
    if not shown and spellID and type(GameTooltip.SetSpellByID) == "function" then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, spellID) end
    if not shown then GameTooltip:AddLine(owner.fullName or ("#" .. tostring(itemID or spellID or "?"))) end
    GameTooltip:Show()
end

local function detailText(f, font, x, y, w, wrap)
    local fs = f:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    if not wrap then ns.freeText(fs) end
    return fs
end

---------------------------------------------------------------------------
-- GF-036-A: the star widgets (個人最愛; the logic is with 用途搜尋 above).
-- Pane: a 22 px star at the top right (the name 28 px narrower); each
-- crafter line: a 25 px button with up to two 12 px stars between the name
-- (now 96 px: six characters) and the fee. A grey star = not starred yet.
-- Second filter line: 「只看最愛」 at x 140 (after 只看在線) and 「清除最愛」
-- at x 400 (after 接單中, before 工錢); 「清除最愛」 only while something is
-- starred, and 「復原」 on it for 5 seconds after a clear.
---------------------------------------------------------------------------
Recipes.FAV_STAR, Recipes.FAV_STAR_ROOM = 22, 28
-- The button ends at x 145: the line's middle (x 148) stays the line's own click.
Recipes.CRAFTER_STAR_X, Recipes.CRAFTER_STAR_W, Recipes.CRAFTER_STAR_SIZE = 120, 25, 12
Recipes.FAV_CHECK_X, Recipes.FAV_CLEAR_X, Recipes.FAV_CLEAR_W = 140, 400, 92

-- tex: a texture, or a button with .tex / .a and .b (two stars).
function Recipes.showStar(w, n)
    if not w then return end
    local function lit(t, on)
        if not t then return end
        if t.SetDesaturated then t:SetDesaturated(not on) end
        if t.SetAlpha then t:SetAlpha(on and 1 or 0.35) end
        t:Show()
    end
    w.stars = n or 0
    if w.tex then lit(w.tex, (n or 0) > 0) end
    if w.a then
        lit(w.a, (n or 0) > 0)
        if (n or 0) >= 2 then lit(w.b, true) else w.b:Hide() end
    end
end

function Recipes.crafterStarButton(r)
    local b = CreateFrame("Button", nil, r)
    b:SetSize(Recipes.CRAFTER_STAR_W, Recipes.DETAIL_ROW_H - 4)
    b:SetPoint("LEFT", r, "LEFT", Recipes.CRAFTER_STAR_X, 0)
    local S = Recipes.CRAFTER_STAR_SIZE
    b.a = b:CreateTexture(nil, "ARTWORK"); b.a:SetSize(S, S); b.a:SetPoint("LEFT", b, "LEFT", 1, 0)
    b.b = b:CreateTexture(nil, "ARTWORK"); b.b:SetSize(S, S); b.b:SetPoint("LEFT", b, "LEFT", 1 + S, 0)
    ns.Icons.set(b.a, Recipes.STAR); ns.Icons.set(b.b, Recipes.STAR)
    b.b:Hide()
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
    b:SetScript("OnClick", function(self) Recipes.pressCrafterStar(self:GetParent() and self:GetParent().member or r.member) end)
    b:SetScript("OnEnter", function(self)
        local m = r.member
        ns.OrdersUI.hint(self, { m and ns.shortName(m.name) or "", Recipes.FAV_TEXT.crafter[Recipes.stars(m)] })
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

function Recipes.pressRecipeStar()
    if not sel.data then return nil end
    local on = Recipes.toggleFav(sel.data.id)
    Recipes.refresh()
    return on
end
-- GF-048-A (owner 2026-12-21): 「加入最愛」/「移出最愛」 in the menu of every row
-- (also one nobody shares, a class service, an outside one). It does what it
-- says even when the star changed while the menu was open.
function Recipes.setFav(id, on)
    if not id then return false end
    if Recipes.isFav(id) ~= on then Recipes.toggleFav(id) end
    Recipes.refresh()
    return Recipes.isFav(id)
end
function Recipes.favItem(data)
    if not (data and data.id) then return nil end
    local id, on = data.id, not Recipes.isFav(data.id)
    return { text = on and Recipes.FAV_TEXT.menuAdd or Recipes.FAV_TEXT.menuRemove, fn = function() Recipes.setFav(id, on) end }
end
function Recipes.pressCrafterStar(m)
    if not m or m.self then return nil end
    local n = Recipes.cycleStars(m)
    Recipes.refresh()
    return n
end
-- 清除最愛, or 復原 within 5 seconds of it.
function Recipes.pressClearFav()
    local what
    if Recipes.canUndoFav() then
        what = Recipes.undoClearFav() and "undone" or "none"
    elseif Recipes.clearFav() then
        what = "cleared"
        ns.after(Recipes.FAV_UNDO + 0.5, function() if panel then Recipes.refresh() end end)
    else
        what = "none"
    end
    Recipes.refresh()
    return what
end
function Recipes.syncFav()
    if Recipes.favCheck then Recipes.favCheck.set(current.favOnly) end
    local b = Recipes.favClear
    if not b then return end
    if Recipes.canUndoFav() then
        b:SetText(Recipes.FAV_TEXT.undo); b:Show()
    elseif Recipes.favCount() > 0 then
        b:SetText(Recipes.FAV_TEXT.clear); b:Show()
    else
        b:Hide()
    end
end

function Recipes.buildDetail(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", p, "TOPLEFT", Recipes.DETAIL_X, Recipes.DETAIL_Y)
    f:SetSize(Recipes.DETAIL_W, Recipes.DETAIL_H)
    f.gfEdges = ns.Theme.border(f, ns.Theme.C.line, "BORDER")
    local X, IW, RH = 10, Recipes.DETAIL_W - 20, Recipes.DETAIL_ROW_H
    local TX = Recipes.DETAIL_TEXT
    local ROW_W = IW - 14 -- rows; their scroll bar after them
    f.parts = {}
    local function part(w) f.parts[#f.parts + 1] = w; return w end
    f.hint = f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT)
    f.hint:SetPoint("TOP", f, "TOP", 0, -220)
    f.hint:SetText(TX.hint)
    -- Icon (the product's own tooltip; Shift-click: the recipe in chat), name, profession.
    f.icon = part(CreateFrame("Button", nil, f))
    f.icon:SetSize(32, 32)
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", X, -10)
    f.icon.tex = f.icon:CreateTexture(nil, "ARTWORK")
    f.icon.tex:SetAllPoints()
    f.icon:SetScript("OnEnter", function(self) itemTip(self, self.itemID, self.spellID) end)
    f.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.icon:SetScript("OnClick", function(self)
        if self.spellID and type(IsShiftKeyDown) == "function" and IsShiftKeyDown() then Recipes.insertLink(self.spellID) end
    end)
    f.name = part(detailText(f, ns.LABEL_FONT, X + 40, -8, IW - 40 - Recipes.FAV_STAR_ROOM, true)) -- GF-036-A: room for the star
    if f.name.SetMaxLines then f.name:SetMaxLines(2) end
    -- GF-036-A: the recipe's star (個人最愛) at the top right of the pane.
    f.fav = part(CreateFrame("Button", nil, f))
    f.fav:SetSize(Recipes.FAV_STAR, Recipes.FAV_STAR)
    f.fav:SetPoint("TOPRIGHT", f, "TOPRIGHT", -X, -10)
    f.fav.tex = f.fav:CreateTexture(nil, "ARTWORK")
    f.fav.tex:SetAllPoints()
    ns.Icons.set(f.fav.tex, Recipes.STAR)
    if f.fav.SetHighlightTexture then f.fav:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD") end
    f.fav:SetScript("OnClick", function() Recipes.pressRecipeStar() end)
    f.fav:SetScript("OnEnter", function(self)
        local on = sel.data and Recipes.isFav(sel.data.id)
        ns.OrdersUI.hint(self, { Recipes.FAV_TEXT.only, on and Recipes.FAV_TEXT.recipeOn or Recipes.FAV_TEXT.recipeOff })
    end)
    f.fav:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.prof = part(detailText(f, ns.DISABLED_FONT, X + 40, -48, IW - 40))
    -- 材料: icon (its tooltip), the name, 「背包/需要」 (red when short; as the
    -- game's trade skill window: have / need). The count never shares the
    -- name's width, so a long name ending in 「…」 keeps it.
    f.matHead = part(detailText(f, ns.FIELD_FONT, X, -76))
    f.matHead:SetText(TX.mats)
    f.mats = {}
    for k = 1, Recipes.DETAIL_MATS do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(ROW_W, RH - 2)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", X, -98 - (k - 1) * RH)
        r.icon = CreateFrame("Button", nil, r)
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
        r.icon.tex:SetAllPoints()
        r.icon:SetScript("OnEnter", function(self) itemTip(self, self.itemID) end)
        r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.name = detailText(r, ns.LABEL_FONT, 28, -3, ROW_W - 28 - 76)
        r.count = detailText(r, ns.LABEL_FONT, ROW_W - 72, -3, 72)
        r.count:SetJustifyH("RIGHT")
        f.mats[k] = r
    end
    f.matBar = ns.Widgets.scrollBar(f, Recipes.DETAIL_MATS * RH - 2, function(o) sel.matOffset = o; Recipes.fillDetail() end)
    f.matBar:SetPoint("TOPLEFT", f, "TOPLEFT", X + ROW_W + 2, -98)
    part(f.matBar)
    f.matEmpty = detailText(f, ns.DISABLED_FONT, X, -100, ROW_W, true)
    -- 說明: the game's text, wrapped, in a scroll frame of its own.
    f.descHead = part(detailText(f, ns.FIELD_FONT, X, -208))
    f.descHead:SetText(TX.desc)
    f.descScroll = part(ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"))
    f.descScroll:SetPoint("TOPLEFT", f, "TOPLEFT", X, -230)
    f.descScroll:SetSize(IW - 26, 62)
    f.descChild = CreateFrame("Frame", nil, f.descScroll)
    f.descChild:SetSize(IW - 26, 62)
    f.descScroll:SetScrollChild(f.descChild)
    f.desc = detailText(f.descChild, ns.LABEL_FONT, 0, 0, IW - 26, true)
    -- 會做的人: every crafter, a row each (picked: the chosen-row fill).
    f.whoHead = part(detailText(f, ns.FIELD_FONT, X, -302))
    f.crafters = {}
    for k = 1, Recipes.DETAIL_CRAFTERS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(ROW_W, RH - 2)
        r:SetPoint("TOPLEFT", f, "TOPLEFT", X, -324 - (k - 1) * RH)
        r.selFill = r:CreateTexture(nil, "BACKGROUND")
        r.selFill:SetAllPoints()
        ns.Theme.color(r.selFill, ns.Theme.C.selFill)
        r.selFill:Hide()
        if r.SetHighlightTexture then r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
        r.hammer = r:CreateTexture(nil, "ARTWORK")
        r.hammer:SetSize(16, 16)
        r.hammer:SetPoint("LEFT", r, "LEFT", 2, 0)
        r.name = detailText(r, ns.LABEL_FONT, 22, -3, Recipes.CRAFTER_STAR_X - 22 - 2) -- GF-036-A: was 124; the star after it
        r.fee = detailText(r, ns.LABEL_FONT, 150, -3, ROW_W - 150)
        r.star = Recipes.crafterStarButton(r)
        if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        r:SetScript("OnClick", function(self, button) Recipes.pickCrafter(self.member, button, self) end)
        -- A short tooltip on the right of the window (never over the list): the
        -- whole name and fee when a long one ends in 「…」, and what a click does.
        r:SetScript("OnEnter", function(self) Recipes.crafterTip(self) end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.crafters[k] = r
    end
    f.crafterBar = ns.Widgets.scrollBar(f, Recipes.DETAIL_CRAFTERS * RH - 2, function(o) sel.crafterOffset = o; Recipes.fillDetail() end)
    f.crafterBar:SetPoint("TOPLEFT", f, "TOPLEFT", X + ROW_W + 2, -324)
    part(f.crafterBar)
    -- The wheel over the rows scrolls them too.
    local function wheel(w, bar)
        if w.EnableMouseWheel then w:EnableMouseWheel(true) end
        w:SetScript("OnMouseWheel", function(_, delta) bar.scrollBy(-(tonumber(delta) or 0)) end)
    end
    for _, r in ipairs(f.mats) do wheel(r, f.matBar) end
    for _, r in ipairs(f.crafters) do wheel(r, f.crafterBar) end
    f.pickLine = part(detailText(f, ns.DISABLED_FONT, X, -(Recipes.DETAIL_H - 62), IW))
    -- Buttons: 尋找圖紙 (when it applies), 製作 (my own recipe), 下單 / 我的工錢.
    f.order = part(ns.OrdersUI.textButton(f, "下單", function() Recipes.orderFromDetail() end, nil, Recipes.ORDER_W))
    f.order:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -X, 10)
    f.craft = part(ns.OrdersUI.textButton(f, Recipes.CRAFT_LABEL, function()
        if sel.data then Recipes.openCraft(sel.data.skill, sel.data.id) end
    end))
    f.craft:SetPoint("RIGHT", f.order, "LEFT", -8, 0)
    local RL = ns.RecipeLink
    f.pattern = part(ns.OrdersUI.textButton(f, RL and RL.LABEL or "尋找圖紙", function()
        if sel.data and ns.RecipeLink then ns.RecipeLink.find(sel.data) end
    end))
    f.pattern:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 10)
    -- An item's name arrived (Widgets asked the client): the materials again.
    ns.Widgets.onItemAnswer(function() if detail and sel.data and ns.Framework.isModuleShown("recipes") then Recipes.fillDetail() end end)
    detail = f
    Recipes.detail = f
    Recipes.fillDetail()
    return f
end

function Recipes.crafterTip(row)
    local m = row and row.member
    if not m then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.shortName(m.name), 1, 1, 1)
    GameTooltip:AddLine(row.fee:GetText() or "", 1, 0.82, 0)
    -- GF-042-A: the whole 所在地 (the line above may end in 「…」).
    local CS = ns.ClassServices
    if row.where and CS then GameTooltip:AddLine(string.format(CS.TEXT.whereTip, row.where), 0.85, 0.85, 0.85, true) end
    -- GF-006-K: 「成交 N 單（M 人）｜推薦 K」 (never used to sort the crafters).
    -- 0.16.54: an outside crafter (author key, no guid) uses X5's statTextKey.
    local R = ns.Recommend
    local rec
    if R and m.guid then rec = R.statText(m.guid)
    elseif R and m.key and R.statTextKey then rec = R.statTextKey(m.key) end
    if rec then GameTooltip:AddLine(rec, 0.85, 0.85, 0.85) end
    -- GF-035-H: where an outside crafter's list is from (X0's label: guild, 自稱, 轉述).
    if m.outside and ns.CrossGuild then
        local t = ns.CrossGuild.label(m.key, m.relayed and m.byKey or nil)
        GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true)
    end
    GameTooltip:AddLine(Recipes.DETAIL_TEXT.pickHint .. (m.online and not m.self and not m.outside and "；右鍵：密語" or ""), 0.85, 0.85, 0.85, true)
    GameTooltip:Show()
end

-- Click on a crafter in the pane: pick (again: unpick); right button: 密語.
function Recipes.pickCrafter(m, button, owner)
    if not (m and sel.data) then return nil end
    if button == "RightButton" then
        if m.online and not m.self and not m.outside then
            return ns.showMenu(owner, { { text = "密語 " .. ns.shortName(m.name), fn = function() Recipes.whisper(sel.data, m) end } }) and "menu" or nil
        end
        return nil
    end
    sel.pick = sel.pick ~= pickId(m) and pickId(m) or nil
    -- GF-035-H: opening an outside crafter asks him for his whole list (G).
    if sel.pick and m.outside and ns.XgRecipes then ns.XgRecipes.open(m.key, sel.data.skill) end
    Recipes.fillDetail()
    return sel.pick
end

-- 下單 in the pane: the row's 下單 for the chosen recipe (the picked crafter
-- comes in by Recipes.pickedCrafter).
function Recipes.orderFromDetail()
    if not sel.data then return nil end
    return Recipes.pressOrder({ data = sel.data })
end

---------------------------------------------------------------------------
-- GF-035-H (docs/contracts/cross-guild.md §7.6): the detail pane while the
-- cross-guild switch is on. Made the first time it is on; while it is off
-- none of these widgets exist and the pane is as in 0.16.53.
---------------------------------------------------------------------------

Recipes.XG_TEXT = { pick = "指定", all = "發給所有會做的人（不指定）",
    pickTip = "指定他下單", allTip = "不指定工匠：公會和公會外會做的人都看得到這張單" }
Recipes.XG_PICK_W = 44

-- 「指定」 on a crafter line: pick him and order (an outside crafter: an order across guilds).
function Recipes.orderFrom(m)
    if not (m and sel.data) then return nil end
    sel.pick = pickId(m)
    if m.outside and ns.XgRecipes then return ns.XgRecipes.order(sel.data, m) end
    return Recipes.pressOrder({ data = sel.data })
end

-- 「發給所有會做的人（不指定）」.
function Recipes.orderAll()
    if not (sel.data and ns.XgRecipes) then return nil end
    sel.pick = nil
    return ns.XgRecipes.order(sel.data, nil)
end

function Recipes.syncCrossDetail(f, on)
    if on and not f.xAll then
        local TX = Recipes.XG_TEXT
        local RH, X = Recipes.DETAIL_ROW_H, 10
        local ROW_W = Recipes.DETAIL_W - 20 - 14
        for _, r in ipairs(f.crafters) do
            local row = r
            r.xPick = ns.OrdersUI.textButton(r, TX.pick, function() Recipes.orderFrom(row.member) end,
                nil, Recipes.XG_PICK_W)
            r.xPick:SetPoint("RIGHT", r, "RIGHT", 0, 0)
            r.xPick:HookScript("OnEnter", function(self) ns.OrdersUI.hint(self, { TX.pick, TX.pickTip }) end)
            r.xPick:HookScript("OnLeave", function() GameTooltip:Hide() end)
            r.xPick:Hide()
        end
        f.xAll = ns.OrdersUI.textButton(f, TX.all, function() Recipes.orderAll() end, ROW_W)
        f.xAll:SetPoint("TOPLEFT", f, "TOPLEFT", X, -324 - (Recipes.DETAIL_CRAFTERS - 1) * RH)
        f.xAll:HookScript("OnEnter", function(self) ns.OrdersUI.hint(self, { TX.all, TX.allTip }) end)
        f.xAll:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    if not f.xAll then return end
    local ROW_W = Recipes.DETAIL_W - 20 - 14
    for _, r in ipairs(f.crafters) do
        r.fee:SetWidth(on and (ROW_W - 150 - Recipes.XG_PICK_W - 4) or (ROW_W - 150))
        if not on and r.xPick then r.xPick:Hide() end
    end
    if on and sel.data then f.xAll:Show() else f.xAll:Hide() end
end

-- One outside crafter's line: hammer (taking orders), name, fee and where the
-- list is from (在線／最後聽到／轉述).
function Recipes.fillOutsideRow(row, m, data)
    local XR = ns.XgRecipes
    if XR.isActive(m, data.skill) then ns.OrdersUI.setIcon(row.hammer, "hammer") else row.hammer:Hide() end
    row.name:SetText(m.name .. (m.online and (" " .. ns.OrdersUI.tex("online", 16)) or ""))
    if m.relayed then ns.setTextColor(row.name, "disabled")
    elseif m.online then row.name:SetTextColor(0.4, 1, 0.4)
    else row.name:SetTextColor(0.8, 0.8, 0.8) end
    row.fee:SetText(XR.memberLine(m, data.skill, data.id))
    if sel.pick == pickId(m) then row.selFill:Show() else row.selFill:Hide() end
    row:Show()
end

-- The 只看公會／全部／只看外面 choice at the right end of the list's header
-- line (made the first time the switch is on; hidden while it is off).
Recipes.SCOPE_LABEL = "來源"
function Recipes.syncScope()
    local XR = ns.XgRecipes
    local on = XR and XR.enabled()
    if on and not Recipes.scopeChoice and panel then
        Recipes.scopeChoice = ns.choiceButton(panel, 100, 20 + Recipes.ROW_WIDTH - 104, -113,
            function() return XR.SCOPES end, function(v) XR.setScope(v); Recipes.refresh() end)
        -- 0.16.58 (owner screenshot): a field name, so it does not read as a second 工錢 choice.
        Recipes.scopeLabel = ns.freeText(panel:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        Recipes.scopeLabel:SetPoint("TOPRIGHT", panel, "TOPLEFT", 20 + Recipes.ROW_WIDTH - 104 - 8, -122)
        Recipes.scopeLabel:SetText(Recipes.SCOPE_LABEL)
    end
    local b = Recipes.scopeChoice
    if not b then return end
    if Recipes.scopeLabel then if on then Recipes.scopeLabel:Show() else Recipes.scopeLabel:Hide() end end
    if on then
        b.value = XR.scope()
        b.refreshText()
        b:Show()
    else
        b:Hide()
    end
end

function Recipes.fillDetail()
    local f = detail
    if not f then return end
    local data = sel.data
    if not data then
        for _, w in ipairs(f.parts) do w:Hide() end
        for _, r in ipairs(f.mats) do r:Hide() end
        for _, r in ipairs(f.crafters) do r:Hide() end
        if f.xAll then f.xAll:Hide() end -- GF-035-H
        f.matEmpty:Hide()
        f.hint:Show()
        return
    end
    f.hint:Hide()
    for _, w in ipairs(f.parts) do w:Show() end
    local TX = Recipes.DETAIL_TEXT
    Recipes.setIcon(f.icon.tex, data.id, data.skill)
    f.icon.spellID = data.id
    f.name:SetText(data.name)
    f.prof:SetText(professionName(data.skill) or "")
    -- Materials (the order form's list: cache, own schematic, or asked).
    local P = ns.Prices
    local r = P and P.reagents(data.id) or nil
    f.icon.itemID = r and r.output or nil
    f.icon.fullName = data.name
    local list = r and r.list or {}
    local n = Recipes.DETAIL_MATS
    sel.matOffset = math.max(0, math.min(sel.matOffset or 0, math.max(0, #list - n)))
    for k = 1, n do
        local row, x = f.mats[k], list[sel.matOffset + k]
        if x then
            local name = ns.OrdersUI.itemName(x.id) or ("#" .. x.id)
            ns.Icons.set(row.icon.tex, ns.Widgets.itemInfo(x.id).icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon.itemID, row.icon.fullName = x.id, name
            row.name:SetText(name)
            local have = ns.Delivery and ns.Delivery.countOf(x.id) or nil
            row.count:SetText(have and string.format(TX.bag, have, x.n) or string.format(TX.need, x.n))
            if have and have < x.n then ns.setTextColor(row.count, "bad") else ns.setTextColor(row.count, "muted") end
            row:Show()
        else
            row:Hide()
        end
    end
    f.matBar.sync(sel.matOffset, #list, n)
    -- Not known yet: the words, and no scroll bar beside them.
    local CS = ns.ClassServices
    local service = CS and CS.isService(data.id) or false
    if service then f.matEmpty:SetText(CS.TEXT.noMats); f.matEmpty:Show(); f.matBar:Hide() -- GF-041-A
    elseif r then f.matEmpty:SetText(""); f.matEmpty:Hide(); f.matBar:Show()
    else f.matEmpty:SetText(TX.matsUnknown); f.matEmpty:Show(); f.matBar:Hide() end
    -- The game's text.
    local desc = Recipes.description(data.id)
    f.desc:SetText(desc ~= "" and desc or TX.noDesc)
    if desc == "" then ns.setTextColor(f.desc, "muted") else f.desc:SetTextColor(1, 1, 1) end
    local h = ns.num((f.desc.GetStringHeight and f.desc:GetStringHeight())) or 0
    if h <= 0 then
        local lines, w = 0, ns.num((f.descChild:GetWidth())) or 284
        for line in ((desc ~= "" and desc or TX.noDesc) .. "\n"):gmatch("(.-)\n") do
            lines = lines + math.max(1, math.ceil(ns.labelWidth(line) / math.max(1, w)))
        end
        h = lines * 19
    end
    f.descChild:SetHeight(math.max(62, h))
    if f.descScroll.SetVerticalScroll then f.descScroll:SetVerticalScroll(0) end
    -- Every crafter (rows() sorted them: taking orders and online first).
    local people = data.crafters or {}
    f.whoHead:SetText(string.format(TX.who, #people))
    local c = Recipes.DETAIL_CRAFTERS
    -- GF-035-H (switch on only): the last crafter line holds 「發給所有會做的人（不指定）」,
    -- and every crafter line a 「指定」 button (order from him).
    local xon = ns.XgRecipes and ns.XgRecipes.enabled() and true or false
    Recipes.syncCrossDetail(f, xon)
    if xon then c = c - 1; f.crafters[Recipes.DETAIL_CRAFTERS]:Hide() end
    sel.crafterOffset = math.max(0, math.min(sel.crafterOffset or 0, math.max(0, #people - c)))
    for k = 1, c do
        local row, m = f.crafters[k], people[sel.crafterOffset + k]
        row.member, row.where = m, nil
        if row.xPick then if m and xon then row.xPick:Show() else row.xPick:Hide() end end
        if m and m.outside then
            Recipes.fillOutsideRow(row, m, data)
        elseif m then
            local active = ns.Orders and ns.Orders.isActive(m.guid, data.skill)
            if active then ns.OrdersUI.setIcon(row.hammer, "hammer") else row.hammer:Hide() end
            row.name:SetText(ns.shortName(m.name) .. (service and CS.skillTag(m.guid, data.skill) or "")
                .. (m.online and (" " .. ns.OrdersUI.tex("online", 16)) or ""))
            if m.online then row.name:SetTextColor(0.4, 1, 0.4) else row.name:SetTextColor(0.8, 0.8, 0.8) end
            local fee, withMats = nil, nil
            if ns.Orders then fee, withMats = ns.Orders.feeFor(m.guid, data.skill, data.id) end
            -- GF-042-A 地區: a service maker who is online and shares the location: 「免費  在 X」.
            local where = service and CS.whereOf(m.guid, m.online) or nil
            row.where = where
            row.fee:SetText(ns.OrdersUI.feeText(fee, withMats == true) .. (where and ("  " .. string.format(CS.TEXT.where, where)) or ""))
            if sel.pick == pickId(m) then row.selFill:Show() else row.selFill:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
    f.crafterBar.sync(sel.crafterOffset, #people, c)
    -- GF-036-A: the stars (個人最愛).
    Recipes.showStar(f.fav, Recipes.isFav(data.id) and 1 or 0)
    for k = 1, Recipes.DETAIL_CRAFTERS do
        local row = f.crafters[k]
        local m = k <= c and row.member or nil
        if m and not m.self and row:IsShown() then Recipes.showStar(row.star, Recipes.stars(m)); row.star:Show()
        else row.star:Hide() end
    end
    local picked
    for _, m in ipairs(people) do if pickId(m) == sel.pick then picked = m; break end end
    f.pickLine:SetText(picked and string.format(TX.picked, ns.shortName(picked.name))
        or (data.unclaimed and Recipes.ALL_TEXT.pick) or TX.pickHint) -- GF-044-A
    -- Buttons.
    local action = Recipes.rowAction(data)
    if action then
        f.order:SetText(action == "order" and "下單" or "我的工錢")
        f.order:Show()
    else
        f.order:Hide()
    end
    if data.mine and not service then f.craft:Show() else f.craft:Hide() end -- GF-041-A: nothing to make
    local RL = ns.RecipeLink
    if RL and RL.canFind(data) then f.pattern:Show() else f.pattern:Hide() end
end

-- The list's scroll frame: from under the header to LIST_BOTTOM (and a line
-- higher while 「…還沒記到配方」 shows under it). Redraws the rows when it moved.
function Recipes.placeList(short)
    if not scroll then return false end
    short = short and true or false
    if scroll.gfShort == short then return false end
    scroll.gfShort = short
    local p = scroll.gfParent
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 20, -144)
    -- GF-006-H: the list ends at 20 + ROW_WIDTH; its scroll bar sits after it, before the pane.
    scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", 20 + Recipes.ROW_WIDTH,
        Recipes.LIST_BOTTOM + (short and Recipes.UNRECORDED_ROOM or 0))
    if panel then Recipes.layoutRows() end
    return true
end

local function build(p)
    local C, DX = Recipes.COLS, Recipes.CONTROL_DX
    label(p, "搜尋", C[1])
    search = ns.Theme.editBox(p)
    search:SetSize(150, 30)
    search:SetPoint("TOPLEFT", p, "TOPLEFT", C[1] + DX, FILTER_Y)
    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    -- GF-FIX-C (review mid-28): the first key redraws at once; keys within SEARCH_DELAY make one more redraw.
    search:SetScript("OnTextChanged", function(self)
        current.query = str(self:GetText())
        Recipes.soon("search", Recipes.SEARCH_DELAY, function() if panel then Recipes.refresh() end end)
    end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self)
        -- the newest text first (the redraw may still be waiting for SEARCH_DELAY)
        current.query = str(self:GetText()); Recipes.refresh()
        self:ClearFocus(); Recipes.orderFirst()
    end)
    Recipes.searchBox = search
    -- GF-044-A: an item dropped on 搜尋, or an item / recipe link put into it.
    search:HookScript("OnTextChanged", function(self) Recipes.searchChanged(self:GetText()) end)
    search:SetScript("OnReceiveDrag", function() Recipes.takeCursorItem() end)
    search:HookScript("OnMouseDown", function() Recipes.takeCursorItem() end)
    Recipes.hookSearchLinks()
    -- GF-006-E: a grey hint in the empty box: names of crafters work too.
    Recipes.searchHint = ns.freeText(search:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    Recipes.searchHint:SetPoint("LEFT", search, "LEFT", 8, 0)
    Recipes.searchHint:SetText(Recipes.SEARCH_HINT)
    ns.setTextColor(Recipes.searchHint, "disabled")
    search:HookScript("OnTextChanged", function(self)
        if str(self:GetText()) == "" then Recipes.searchHint:Show() else Recipes.searchHint:Hide() end
    end)
    label(p, "專業", C[2])
    -- GF-001-D22: check boxes (several professions at once), with icons.
    Recipes.skillChoice = ns.multiChoiceButton(p, 130, C[2] + DX, FILTER_Y, Recipes.skillOptions,
        function() Recipes.refresh() end, Recipes.skillSummary)
    label(p, "會做的人", C[3])
    Recipes.whoChoice = ns.multiChoiceButton(p, 130, C[3] + DX, FILTER_Y, function() return Recipes.WHO_OPTIONS end,
        function() Recipes.refresh() end, Recipes.whoSummary)
    -- Second line: the check boxes under 搜尋 and 專業, 工錢 under 會做的人.
    Recipes.onlineCheck = ns.checkBox(p, "只看在線", C[1], FILTER_Y2, function(on) current.online = on; Recipes.refresh() end)
    -- GF-002-E (owner: 「工錢應直接顯示，且可篩選」): second line.
    -- GF-UI-B: a hammer and 「接單中」 (was the 5-character 「只看接單中」).
    Recipes.activeCheck = ns.checkBox(p, "接單中", C[2], FILTER_Y2,
        function(on) current.active = on; Recipes.refresh() end)
    -- GF-036-A: 只看最愛 and 清除最愛 (5 seconds to take it back) in the gaps of
    -- the second line, after 只看在線 and after 接單中 (nothing above moves).
    local FT = Recipes.FAV_TEXT
    Recipes.favCheck = ns.checkBox(p, FT.only, Recipes.FAV_CHECK_X, FILTER_Y2,
        function(on) current.favOnly = on; Recipes.refresh() end)
    Recipes.favClear = ns.OrdersUI.textButton(p, FT.clear, function() Recipes.pressClearFav() end, nil, Recipes.FAV_CLEAR_W)
    Recipes.favClear:SetPoint("TOPLEFT", p, "TOPLEFT", Recipes.FAV_CLEAR_X, FILTER_Y2)
    Recipes.favClear:HookScript("OnEnter", function(self)
        ns.OrdersUI.hint(self, Recipes.canUndoFav() and FT.undoTip or FT.clearTip)
    end)
    Recipes.favClear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    Recipes.favClear:Hide()
    Recipes.hookUse()
    label(p, "工錢", C[3], FILTER_Y2)
    Recipes.feeChoice = ns.choiceButton(p, 130, C[3] + DX, FILTER_Y2, function() return Recipes.FEE_OPTIONS end,
        function(v) current.fee = v; Recipes.refresh() end, "工錢不限")
    -- GF-006-E: 工匠 (one member's recipes) in the fourth column; the count after it.
    label(p, "工匠", C[4])
    Recipes.crafterChoice = ns.Widgets.dropdown(p, Recipes.CRAFTER_W, function(v)
        current.guid = v; current.guidLink = nil; Recipes.refresh() -- GF-066-A: the player's own choice
    end)
    Recipes.crafterChoice:SetPoint("TOPLEFT", p, "TOPLEFT", C[4] + DX, FILTER_Y)
    Recipes.crafterChoice.emptyText = Recipes.CRAFTER_ALL
    Recipes.crafterChoice.setItems(Recipes.crafterOptions(nil))
    filterLine = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    filterLine:SetPoint("TOPLEFT", p, "TOPLEFT", C[4] + DX + Recipes.CRAFTER_W + 10, FILTER_Y - 5)
    filterLine:SetJustifyH("LEFT")
    clearFilter = ns.OrdersUI.textButton(p, "全部", function() current.guid, current.guidLink = nil, nil; Recipes.refresh() end)
    clearFilter:SetPoint("TOPLEFT", p, "TOPLEFT", 960, FILTER_Y - 1)
    clearFilter:Hide()
    Recipes.clearFilterButton = clearFilter
    -- GF-040-A: 部位 and 屬性 in the fourth column of the second line (under 工匠).
    local AX, AW = Recipes.ATTR_X, Recipes.ATTR_W
    Recipes.slotLabel = label(p, Recipes.ATTR_LABEL.slot, AX.slotLabel, FILTER_Y2)
    Recipes.slotChoice = ns.choiceButton(p, AW, AX.slot, FILTER_Y2, function() return Recipes.attrOptions("slot") end,
        function(v) current.slot = v; Recipes.refresh() end, Recipes.ATTR_ALL)
    Recipes.statLabel = label(p, Recipes.ATTR_LABEL.stat, AX.statLabel, FILTER_Y2)
    Recipes.statChoice = ns.choiceButton(p, AW, AX.stat, FILTER_Y2, function() return Recipes.attrOptions("stat") end,
        function(v) current.stat = v; Recipes.refresh() end, Recipes.ATTR_ALL)
    -- GF-001-D16: 「製皮還沒記到配方」 and 「打開專業」; GF-040-A: under the list
    -- (was the fourth column of the second line), the list a line shorter while shown.
    Recipes.unrecordedLine = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    Recipes.unrecordedLine:SetPoint("TOPLEFT", p, "TOPLEFT", C[1], Recipes.UNRECORDED_Y)
    ns.setTextColor(Recipes.unrecordedLine, "warn")
    Recipes.unrecordedLine:Hide()
    Recipes.openButton = ns.OrdersUI.textButton(p, Recipes.OPEN_TEXT, function() Recipes.openUnrecorded() end)
    Recipes.openButton:SetPoint("LEFT", Recipes.unrecordedLine, "RIGHT", 8, 0)
    Recipes.openButton:HookScript("OnEnter", function(self) ns.OrdersUI.hint(self, Recipes.OPEN_TIP) end)
    Recipes.openButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    Recipes.openButton:Hide()
    local HEAD_Y = -122
    Recipes.heads = {}
    for _, h in ipairs({ { "配方", Recipes.HEAD_NAME_X }, { "會做的人", 20 + Recipes.COL_WHO }, { "工錢", 20 + Recipes.COL_FEE } }) do
        local fs = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
        fs:SetPoint("TOPLEFT", p, "TOPLEFT", h[2], HEAD_Y)
        fs:SetText(h[1])
        Recipes.heads[h[1]] = fs
    end
    -- GF-044-A: 有人會做／全部, on the header line.
    Recipes.allLabel = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    Recipes.allLabel:SetPoint("TOPLEFT", p, "TOPLEFT", Recipes.ALL_LABEL_X, HEAD_Y)
    Recipes.allLabel:SetText(Recipes.ALL_LABEL)
    Recipes.allChoice = ns.choiceButton(p, Recipes.ALL_W, Recipes.ALL_X, Recipes.ALL_Y,
        function() return Recipes.ALL_OPTIONS end,
        function(v) current.all = (v == "all") or nil; Recipes.refresh() end, Recipes.ALL_TEXT.mine)
    Recipes.allChoice.refreshText()
    scroll = ns.createFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate")
    scroll.gfParent = p
    Recipes.placeList(false)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(Recipes.ROW_WIDTH, 1)
    scroll:SetScrollChild(content)
    scroll:HookScript("OnVerticalScroll", function() Recipes.layoutRows() end)
    Recipes.emptyIcon = p:CreateTexture(nil, "ARTWORK")
    Recipes.emptyIcon:SetSize(48, 48)
    Recipes.emptyIcon:SetPoint("TOP", p, "TOPLEFT", 20 + Recipes.ROW_WIDTH / 2, -170) -- GF-006-H: the list's middle
    Recipes.emptyIcon:Hide()
    emptyLine = p:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT)
    emptyLine:SetPoint("TOP", p, "TOPLEFT", 20 + Recipes.ROW_WIDTH / 2, -226)
    -- GF-066-A: 「只看工匠：名字」 + 清除 on the header line (right of 工錢), and
    -- 清除篩選 under the empty text.
    local CL = Recipes.CRAFTER_LINE
    Recipes.crafterLine = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    Recipes.crafterLine:SetPoint("TOPLEFT", p, "TOPLEFT", Recipes.CRAFTER_LINE_X, HEAD_Y)
    Recipes.crafterLine:SetWidth(Recipes.CRAFTER_LINE_W)
    Recipes.crafterLine:SetJustifyH("RIGHT")
    if Recipes.crafterLine.SetWordWrap then Recipes.crafterLine:SetWordWrap(false) end
    ns.setTextColor(Recipes.crafterLine, "warn")
    Recipes.crafterLine:Hide()
    Recipes.crafterClear = ns.OrdersUI.textButton(p, CL.clear, function() Recipes.clearCrafter() end, nil, Recipes.CRAFTER_CLEAR_W)
    Recipes.crafterClear:SetPoint("TOPLEFT", p, "TOPLEFT", Recipes.CRAFTER_LINE_X + Recipes.CRAFTER_LINE_W + 6, Recipes.ALL_Y)
    Recipes.crafterClear:Hide()
    Recipes.emptyClear = ns.OrdersUI.textButton(p, CL.clearAll, function() Recipes.clearAllFilters() end)
    Recipes.emptyClear:SetPoint("TOP", emptyLine, "BOTTOM", 0, -12)
    Recipes.emptyClear:Hide()
    Recipes.buildDetail(p)
    panel = p -- last: refresh() needs every widget above
end

-- GF-066-A ---------------------------------------------------------------
-- The page shown (the module list, the window opened again, or Recipes.show):
-- a crafter a link brought is dropped unless this is that link's opening.
function Recipes.onPageShow()
    if not linkOpening and current.guidLink then current.guid, current.guidLink = nil, nil end
    Recipes.refresh()
end

-- Any filter that can leave the list empty (not 列出 全部, which adds rows,
-- and not the profession boxes, which have their own 未選專業).
function Recipes.anyFilter()
    return current.guid ~= nil or current.query ~= "" or current.online == true or Recipes.whoFilter() ~= nil
        or current.active == true or current.fee ~= nil or current.favOnly == true
        or current.slot ~= nil or current.stat ~= nil or current.item ~= nil or current.link ~= nil
end

function Recipes.crafterName(guid)
    if not guid then return nil end
    for _, m in ipairs((ns.Roster.current() or { members = {} }).members) do
        if m.guid == guid then return ns.shortName(m.name) end
    end
    local b = Recipes.crafterChoice
    for _, it in ipairs(b and b.items or {}) do
        if it.value == guid then return it.text end
    end
    return nil
end

function Recipes.syncCrafterLine()
    local line, btn = Recipes.crafterLine, Recipes.crafterClear
    if not (line and btn) then return end
    local name = current.guid and Recipes.crafterName(current.guid)
    if name then
        line:SetText(string.format(Recipes.CRAFTER_LINE.text, name))
        line:Show(); btn:Show()
    else
        line:SetText(""); line:Hide(); btn:Hide()
    end
end

function Recipes.clearCrafter()
    current.guid, current.guidLink = nil, nil
    Recipes.refresh()
end

-- 清除篩選: every filter back to how the page first opens (搜尋 empty, the
-- boxes off, 工錢／部位／屬性 全部, 會做的人 and 專業 all, no 工匠). 列出 and
-- 最愛 (the stars themselves) are not touched; nothing here is saved.
function Recipes.clearAllFilters()
    current.guid, current.guidLink = nil, nil
    current.item, current.link, current.linkName = nil, nil, nil
    current.query, current.online, current.active, current.favOnly, current.fee = "", false, nil, nil, nil
    current.slot, current.stat = nil, nil
    if search and search.SetText then search:SetText("") end
    current.query = ""
    for _, c in ipairs({ Recipes.onlineCheck, Recipes.activeCheck, Recipes.favCheck }) do
        if c and c.set then c.set(false) end
    end
    for _, b in ipairs({ Recipes.feeChoice, Recipes.slotChoice, Recipes.statChoice }) do
        if b then b.value = nil; if b.refreshText then b.refreshText() end end
    end
    for _, b in ipairs({ Recipes.whoChoice, Recipes.skillChoice }) do
        if b then b.selected = nil; if b.refreshText then b.refreshText() end end
    end
    Recipes.refresh()
end

ns.Framework.register({
    id = "recipes",
    title = "配方",
    order = 12,
    available = function() return ns.guildState() ~= "loading" end, -- GF-026-A
    noGuild = "recipes",
    create = build,
    show = function() Recipes.onPageShow() end,
})

-- Redraw at most once a second while data arrives (GF-001-D11).
Share.onUpdate(function()
    if panel and ns.Framework.isModuleShown("recipes") then
        ns.coalesce("recipes-page", 1, function()
            if ns.Framework.isModuleShown("recipes") then Recipes.refresh() end
        end)
    end
end)
