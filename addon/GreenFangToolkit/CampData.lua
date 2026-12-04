-- CampData (GF-007-C): the camp auras and the camp objects of WoW Forever.
-- The IDs follow the CampWise AddOn's data (Data/CampData.lua, MIT, read
-- 2026-11-30): the auras it marks as checked in the client, and its 36
-- objects (three tiers per profession; its object IDs come from guides).
-- Names are read from the game (C_Spell.GetSpellName) and compared with the
-- Camp Benefits tooltip in the client's own language; ours (zh) are only
-- the fallback. Effects are our own short words, no level-dependent numbers.

local _, ns = ...

local D = {}
ns.CampData = D

-- Auras on the player (CampWise: checked in the client, except Boosted Rest).
D.AURAS = {
    nearby = 1283391,    -- Campfire Nearby (about 100 yards, the campfires AddOn's notes)
    welcoming = 1229739, -- Welcoming Campfire: sitting at the fire (guides said 1289723: wrong)
    benefits = 1229741,  -- Camp Benefits: one buff, one "object: effect" line per object
    wellRested = 429959, -- Well-Rested (Cozy Sleeping Bag)
    purple = 1328375,    -- GF-007-G: 紫焰, at a purple campfire (other AddOns; not checked by us)
    boostedRest = 1229451, -- Boosted Rest: a DEBUFF, the tent's 1-hour lockout (ID not checked by CampWise)
}
D.BOOSTED_REST_NAMES = { "Boosted Rest" } -- CampWise also matches it by its English name

-- Campfires (Cooking), tier -> slots. GF-007-G (GF-007-F §1b, owner
-- 2026-12-04 D-025): making a campfire and placing one are two spells.
--   recipe: the Cooking recipe that MAKES the kit (1229737 ...). Not placing:
--           making a kit never records a fire. Kept for the object table
--           (the Cooking row) and the names.
--   kit:    the item it makes (279981 / 279961 / 279974).
--   place:  the spell cast when the kit is USED, the fire going down
--           (1307227 / 1307252 / 1307237).
-- The kit and place IDs come from another AddOn (CampfireBuddy Objekte.lua,
-- MIT, read 2026-12-04), which itself says they still need checking in the
-- game; NOT checked in the client by us. C_Item.GetItemSpell(kit) is asked
-- at run time as well (Camp.placeTier), the way CampfireBuddy does it.
-- Names: the game's (probe 2026-12-03: 基礎／中級／高級營火), only the fallback.
D.FIRES = {
    { recipe = 1229737, kit = 279981, place = 1307227, slots = 3, name = "基礎營火" },
    { recipe = 1283400, kit = 279961, place = 1307252, slots = 5, name = "中級營火" },
    { recipe = 1291341, kit = 279974, place = 1307237, slots = 10, name = "高級營火" },
}
D.FIRE_TIER = {}  -- recipe spell -> tier (not an object; never a placed fire)
D.PLACE_TIER = {} -- placing spell -> tier
for i, f in ipairs(D.FIRES) do
    f.spell = f.recipe
    D.FIRE_TIER[f.recipe] = i
    D.PLACE_TIER[f.place] = i
end

-- GF-007-G: the purple campfire (GF-007-F §1d: Warmth, CozyFire, CampWise; not
-- checked in the client by us): the toy 「紫色粉末袋」 casts 1328348 into a fire;
-- sitting there gives 1328375 (紫焰), Camp Benefits then lasts 2 hours with
-- its effects doubled. CampWise also takes Camp Benefits longer than 3660 s
-- as doubled (the plain one is 3600 s: the probe of 2026-12-03).
D.PURPLE_TOY_SPELL = 1328348
D.DOUBLED_AFTER = 3660

-- Effects (our words), by CampWise's stat keys.
D.EFFECT = {
    MP5 = "回復法力", STR = "力量", AP = "攻擊強度", STA = "耐力", INT = "智力", SPI = "精神",
    CRIT = "爆擊", ALL = "全屬性", ARMOR = "護甲、全屬性與抗性", RESTED = "休息經驗", UTILITY = "買試劑（沒有增益）",
}
-- GF-007-G (GF-007-F §1e): the Cooking row's first cell is the campfire, not a
-- camp object; it needs Cooking 1, not 20.
D.FIRE_EFFECT = "營火，可放 3 件物品"
D.FIRE_LEVEL = "1"

-- Professions in the order of the table, with their objects per tier
-- (spell ID, our name, [what the tier adds]). Tier 1 = skill 20, 2 = 140, 3 = 300.
-- GF-007-G: our names follow the game's where the probe of 2026-12-03 read
-- them (營地帳篷, 法力井, 砂輪, 營地椅子, 陣營旌旗, the fires); the rest
-- could not be checked and keep the old names. The notes (third field) are
-- GF-007-F §1e (other AddOns and the official post); tiers 2 and 3 keep the
-- first tier's effect.
D.PROFESSIONS = {
    { prof = "鍊金術", stat = "MP5", tiers = { { 1230564, "法力井" }, { 1263005, "發酵桶" }, { 1263078, "鍊金實驗室" } } },
    { prof = "鍛造", stat = "STR", tiers = { { 1230171, "砂輪" }, { 1263041, "鐵砧" }, { 1263073, "大師熔爐" } } },
    { prof = "附魔", stat = "ARMOR", tiers = { { 1230643, "附魔魯特琴" }, { 1263056, "秘法回收器", "分解加成" }, { 1263082, "秘法熔爐" } } },
    { prof = "工程學", stat = "UTILITY", tiers = { { 1230656, "試劑機器人" }, { 1263034, "修理機器人" }, { 1263083, "無政府主義者工作台", "只是工作台" } } },
    { prof = "急救", stat = "STA", tiers = { { 1230117, "急救包" }, { 1262996, "毒素研究" }, { 1263001, "瘟疫醫生實驗室" } } },
    { prof = "釣魚", stat = "ALL", tiers = { { 1229745, "魚缸" }, { 1262990, "曬魚架" }, { 1262998, "釣魚小屋" } } },
    { prof = "草藥學", stat = "INT", tiers = { { 1229705, "香氛蠟燭" }, { 1262980, "溫室", "會長草藥" }, { 1263070, "種子混種器" } } },
    { prof = "製皮", stat = "RESTED", tiers = { { 1229432, "營地帳篷" }, { 1263031, "製皮架" }, { 1263079, "縫紉機" } } },
    { prof = "採礦", stat = "AP", tiers = { { 1230161, "磁石" }, { 1262975, "岩石花園", "會長礦點" }, { 1263071, "熔岩鑄造廠" } } },
    { prof = "剝皮", stat = "CRIT", tiers = { { 1229517, "營地椅子" }, { 1262985, "野外圖鑑", "會教「追蹤野獸」" }, { 1262982, "陷阱工作台" } } },
    { prof = "裁縫", stat = "SPI", tiers = { { 1263425, "陣營旌旗", horde = 1229504 }, { 1263032, "紡車" }, { 1263080, "織布機" } } },
    { prof = "烹飪", stat = nil, tiers = { { 1229737, "基礎營火", "營火，不是營地物品（烹飪 1 級）" }, { 1262978, "曲奇的盛宴", "給耐力食物" }, { 1263067, "鐵爐", "頂級烹飪配方的工作台" } } },
}
D.TIER_LEVEL = { "20", "140", "300" }

-- Every object once, in a fixed order: its wire code is its place in this
-- list as one base-36 character (0-9, a-z), so the list may only grow at the end.
D.OBJECTS = {}
D.BY_SPELL = {}
local function addObject(o)
    D.OBJECTS[#D.OBJECTS + 1] = o
    D.BY_SPELL[o.spell] = o
end
for _, p in ipairs(D.PROFESSIONS) do
    for tier, t in ipairs(p.tiers) do
        if not D.FIRE_TIER[t[1]] then
            addObject({ spell = t[1], name = t[2], note = t[3], prof = p.prof, tier = tier, stat = p.stat,
                faction = t.horde and "Alliance" or nil })
        end
    end
end
-- GF-007-G: the Horde's Tailoring banner (1229504, item 279972; official post
-- and CampfireBuddy, not checked in the client by us). Added after the 35
-- others, so it is code "z" and old codes stay; the list is full after it.
addObject({ spell = 1229504, name = "陣營旌旗", prof = "裁縫", tier = 1, stat = "SPI", faction = "Horde" })
assert(#D.OBJECTS <= 36, "one base-36 character per object")
local CODE = "0123456789abcdefghijklmnopqrstuvwxyz"
for i, o in ipairs(D.OBJECTS) do o.code = CODE:sub(i, i) end
D.BY_CODE = {}
for _, o in ipairs(D.OBJECTS) do D.BY_CODE[o.code] = o end

-- The object's name as the game says it (cached), else ours.
local names = {}
function D.nameOf(o)
    if not o then return nil end
    if names[o.spell] then return names[o.spell] end
    local sp = rawget(_G, "C_Spell")
    local n
    if type(sp) == "table" and type(sp.GetSpellName) == "function" then
        local ok, v = pcall(sp.GetSpellName, o.spell)
        if ok and type(v) == "string" and v ~= "" and not (type(issecretvalue) == "function" and issecretvalue(v)) then n = v end
    end
    if n then names[o.spell] = n end
    return n or o.name
end
function D.resetNames() names = {} end

-- My faction ("Alliance", "Horde" or nil).
function D.faction()
    local f = rawget(_G, "UnitFactionGroup")
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, "player")
    if ok and (v == "Alliance" or v == "Horde") then return v end
    return nil
end

-- The spell a table cell shows: GF-007-G, a Horde player sees the Horde banner.
function D.tierSpell(t)
    if not t then return nil end
    if t.horde and D.faction() == "Horde" then return t.horde end
    return t[1]
end

-- A Camp Benefits tooltip name -> the object (by the game's name or ours).
-- Two objects of one name (the two banners): the one of my faction.
function D.byName(name)
    name = ns.str(name)
    if name == "" then return nil end
    local first
    local mine = D.faction()
    for _, o in ipairs(D.OBJECTS) do
        if D.nameOf(o) == name or o.name == name then
            if not o.faction or o.faction == mine then return o end
            first = first or o
        end
    end
    return first
end

-- Objects <-> wire codes ("" = none known).
function D.encode(list)
    local out, seen = {}, {}
    for _, o in ipairs(list or {}) do
        if o.code and not seen[o.code] and #out < 12 then seen[o.code] = true; out[#out + 1] = o.code end
    end
    return table.concat(out)
end
function D.decode(s)
    local out = {}
    if type(s) ~= "string" then return out end
    for c in s:gmatch(".") do
        local o = D.BY_CODE[c]
        if o then out[#out + 1] = o end
        if #out >= 12 then break end
    end
    return out
end
