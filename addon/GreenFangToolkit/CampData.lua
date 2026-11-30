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
    boostedRest = 1229451, -- Boosted Rest: a DEBUFF, the tent's 1-hour lockout (ID not checked by CampWise)
}
D.BOOSTED_REST_NAMES = { "Boosted Rest" } -- CampWise also matches it by its English name

-- Campfire spells (Cooking): tier -> spell ID, slots.
D.FIRES = {
    { spell = 1229737, slots = 3, name = "基本營火" },
    { spell = 1283400, slots = 5, name = "熟練營火" },
    { spell = 1291341, slots = 10, name = "專家營火" },
}
D.FIRE_TIER = {}
for i, f in ipairs(D.FIRES) do D.FIRE_TIER[f.spell] = i end

-- Effects (our words), by CampWise's stat keys.
D.EFFECT = {
    MP5 = "回復法力", STR = "力量", AP = "攻擊強度", STA = "耐力", INT = "智力", SPI = "精神",
    CRIT = "爆擊", ALL = "全屬性", ARMOR = "護甲與抗性", RESTED = "休息經驗", UTILITY = "買試劑（沒有增益）",
}

-- Professions in the order of the table, with their objects per tier
-- (spell ID, our name). Tier 1 = skill 20, 2 = 140, 3 = 300.
D.PROFESSIONS = {
    { prof = "鍊金術", stat = "MP5", tiers = { { 1230564, "法力之泉" }, { 1263005, "發酵桶" }, { 1263078, "鍊金實驗室" } } },
    { prof = "鍛造", stat = "STR", tiers = { { 1230171, "磨刀輪" }, { 1263041, "鐵砧" }, { 1263073, "大師熔爐" } } },
    { prof = "附魔", stat = "ARMOR", tiers = { { 1230643, "附魔魯特琴" }, { 1263056, "秘法回收器" }, { 1263082, "秘法熔爐" } } },
    { prof = "工程學", stat = "UTILITY", tiers = { { 1230656, "試劑機器人" }, { 1263034, "修理機器人" }, { 1263083, "無政府主義者工作台" } } },
    { prof = "急救", stat = "STA", tiers = { { 1230117, "急救包" }, { 1262996, "毒素研究" }, { 1263001, "瘟疫醫生實驗室" } } },
    { prof = "釣魚", stat = "ALL", tiers = { { 1229745, "魚缸" }, { 1262990, "曬魚架" }, { 1262998, "釣魚小屋" } } },
    { prof = "草藥學", stat = "INT", tiers = { { 1229705, "香氛蠟燭" }, { 1262980, "溫室" }, { 1263070, "種子混種器" } } },
    { prof = "製皮", stat = "RESTED", tiers = { { 1229432, "營帳" }, { 1263031, "製皮架" }, { 1263079, "縫紉機" } } },
    { prof = "採礦", stat = "AP", tiers = { { 1230161, "磁石" }, { 1262975, "岩石花園" }, { 1263071, "熔岩鑄造廠" } } },
    { prof = "剝皮", stat = "CRIT", tiers = { { 1229517, "營地椅" }, { 1262985, "野外圖鑑" }, { 1262982, "陷阱工作台" } } },
    { prof = "裁縫", stat = "SPI", tiers = { { 1263425, "陣營旗幟" }, { 1263032, "紡車" }, { 1263080, "織布機" } } },
    { prof = "烹飪", stat = nil, tiers = { { 1229737, "基本營火" }, { 1262978, "曲奇的盛宴" }, { 1263067, "鐵爐" } } },
}
D.TIER_LEVEL = { "20", "140", "300" }

-- Every object once, in a fixed order: its wire code is its place in this
-- list as one base-36 character (0-9, a-z), so the list may only grow at the end.
D.OBJECTS = {}
D.BY_SPELL = {}
for _, p in ipairs(D.PROFESSIONS) do
    for tier, t in ipairs(p.tiers) do
        if not D.FIRE_TIER[t[1]] then
            local o = { spell = t[1], name = t[2], prof = p.prof, tier = tier, stat = p.stat }
            D.OBJECTS[#D.OBJECTS + 1] = o
            D.BY_SPELL[o.spell] = o
        end
    end
end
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

-- A Camp Benefits tooltip name -> the object (by the game's name or ours).
function D.byName(name)
    name = ns.str(name)
    if name == "" then return nil end
    for _, o in ipairs(D.OBJECTS) do
        if D.nameOf(o) == name or o.name == name then return o end
    end
    return nil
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
