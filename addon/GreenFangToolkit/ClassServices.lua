-- ClassServices (GF-041-A, owner 2026-12-12: 「法師解析與盜賊開鎖等技能，應該也要
-- 是訂單與配方的內容」): class skills other members can ask for, shown on
-- 「工匠配方」 like recipes and ordered through 「製作委託」 like them.
--
--   盜賊開鎖: one row per lockbox (開鎖：鐵質保險箱 …); the rogues whose
--             開鎖 skill reaches the box's lock level make it.
--   法師解讀: one row per 理解 (Comprehension) level a scroll asks for
--             (Forever's 「解讀卷軸」 Comprehend Scroll, spell 1296017: the
--             undeciphered scrolls drop for everyone, bind to nobody, and
--             only a mage reads them; the scroll says 「需要理解 (N)」).
--
-- Shared on GFTKS (Share.lua) as the registered group "CS" (local = true:
-- never uploaded by GF Sync). Value: "k=v" fields joined by ",", v decimal:
--   lp=<n>   開鎖 skill (1..CS.MAX_SKILL)
--   le=1     lp was worked out from the level (the skill could not be read)
--   cp=<n>   理解 (Comprehension) skill of a mage who knows 解讀卷軸
--   ce=1     cp was worked out from the level
-- Unknown keys are skipped (a later version may add some). Clients from
-- before 0.16.58 do not know the group and drop it (Share validGroup).
--
-- On the recipe page a service is a "recipe" of a "profession" that does
-- not exist in the game, so they never meet a real one:
--   profession = CS.SKILL_BASE + class ID   (90004 盜賊, 90008 法師)
--   recipe     = CS.ID_BASE + item ID       (900004634 = 開鎖：鐵質保險箱)
--              = CS.ID_BASE + 理解 level     (900000175 = 解讀卷軸（理解 175）)
-- An order carries them as sk / rc, and a lockbox as it, so an older client
-- shows the box's name on the order. No materials (the box or the scroll
-- is the customer's own; a box goes in the trade window's 「不交易」 slot,
-- a scroll is handed to the mage, who gives the read scroll back).
-- Offline tests only (tests/addon/gf041a_tests.lua); not checked in game.
--
-- GF-042-A (owner 2026-12-12: 「法師傳送門與術士招人服務我覺得也可以／可以提供
-- 地區，與是否要費用等等」): two services asked for 「現在」.
--   法師傳送門: one row per city portal of my own faction (傳送門：暴風城 …);
--               the mages who know that portal make it.
--   術士召喚:   one row, 召喚儀式 (Ritual of Summoning 698); the warlocks who
--               know it make it. The customer may write 要召到哪 on the order
--               (W field ds, text, Orders.DEST_MAX bytes).
-- New keys at the end of the same CS value (0.16.58/59 skip unknown keys):
--   pg=<n>   the portals known, a bit per CS.PORTALS entry (1..63)
--   sm=1     knows 召喚儀式
-- 地區 is not a new field: the member's shared location (group Z, the
-- 「分享位置」 switch, D-015 / D-019) is shown next to a service maker who is
-- online. On the recipe page:
--   profession = CS.PORTAL (90018) and CS.WARLOCK (90009)
--   recipe     = CS.ID_BASE + spell ID (900010059 = 傳送門：暴風城, 900000698 = 召喚儀式)
-- Offline tests: tests/addon/gf042a_tests.lua; not checked in game.

local _, ns = ...
local str = ns.str

local CS = {}
ns.ClassServices = CS

CS.GROUP = "CS"
CS.ID_BASE = 900000000
CS.SKILL_BASE = 90000
CS.ROGUE = CS.SKILL_BASE + 4
CS.MAGE = CS.SKILL_BASE + 8
CS.PICK_LOCK = 1804          -- 開鎖 (Pick Lock)
CS.LOCKPICKING_LINE = 633    -- the 開鎖 skill line
CS.PICK_LOCK_LEVEL = 16
CS.MAX_SKILL = 400
CS.MAX_VALUE = 64

-- GF-042-A: a class's second service is SKILL_BASE + 10 + class ID (the mage's
-- portals beside its scrolls); a warlock's first is SKILL_BASE + 9.
CS.PORTAL = CS.SKILL_BASE + 10 + 8
CS.WARLOCK = CS.SKILL_BASE + 9
CS.SUMMON = 698              -- 召喚儀式 (Ritual of Summoning)
CS.SUMMON_LEVEL = 20

CS.SKILL_NAMES = { [CS.ROGUE] = "盜賊開鎖", [CS.MAGE] = "法師解讀", [CS.PORTAL] = "法師傳送門", [CS.WARLOCK] = "術士召喚" }
-- The order the services are listed in (after every profession).
CS.SKILL_ORDER = { CS.ROGUE, CS.MAGE, CS.PORTAL, CS.WARLOCK }
CS.COMPREHEND = 1296017      -- 解讀卷軸 (Comprehend Scroll, Forever only)
CS.COMPREHEND_LEVEL = 6
CS.SKILL_ICONS = {
    [CS.ROGUE] = "Interface\\Icons\\Spell_Nature_MoonKey",
    [CS.MAGE] = "Interface\\Icons\\INV_Scroll_05",
    [CS.PORTAL] = "Interface\\Icons\\Spell_Arcane_PortalIronForge",
    [CS.WARLOCK] = "Interface\\Icons\\Spell_Shadow_Twilight",
}
CS.CLASS_OF = { [CS.ROGUE] = "ROGUE", [CS.MAGE] = "MAGE", [CS.PORTAL] = "MAGE", [CS.WARLOCK] = "WARLOCK" }

-- GF-042-A: the city portals (Forever tooltips, docs/research/GF-042-A_notes.md
-- §1). bit = the pg bit; faction = who can use the row (UnitFactionGroup).
CS.PORTALS = {
    { spell = 10059, level = 40, faction = "Alliance", city = "暴風城", bit = 1, icon = "Spell_Arcane_PortalStormWind" },
    { spell = 11416, level = 40, faction = "Alliance", city = "鐵爐堡", bit = 2, icon = "Spell_Arcane_PortalIronForge" },
    { spell = 11419, level = 50, faction = "Alliance", city = "達納蘇斯", bit = 4, icon = "Spell_Arcane_PortalDarnassus" },
    { spell = 11417, level = 40, faction = "Horde", city = "奧格瑪", bit = 8, icon = "Spell_Arcane_PortalOrgrimmar" },
    { spell = 11418, level = 40, faction = "Horde", city = "幽暗城", bit = 16, icon = "Spell_Arcane_PortalUnderCity" },
    { spell = 11420, level = 50, faction = "Horde", city = "雷霆崖", bit = 32, icon = "Spell_Arcane_PortalThunderBluff" },
}
CS.PORTAL_BITS = 63

-- Lockboxes anyone may find (the junkboxes come from 搜索 only, so only
-- rogues have them: not listed). need = the 開鎖 skill the lock asks for.
CS.BOXES = {
    { item = 4632, need = 1, name = "華麗青銅保險箱" },
    { item = 4633, need = 25, name = "重型青銅保險箱" },
    { item = 4634, need = 70, name = "鐵質保險箱" },
    { item = 4636, need = 125, name = "堅固的鐵質保險箱" },
    { item = 4637, need = 175, name = "鋼質保險箱" },
    { item = 4638, need = 225, name = "強化鋼質保險箱" },
    { item = 5758, need = 225, name = "秘銀保險箱" },
    { item = 5759, need = 225, name = "瑟銀保險箱" },
    { item = 5760, need = 225, name = "恆金保險箱" },
}
-- The 理解 levels the scrolls ask for (docs/research/GF-041-A_notes.md §1:
-- 1 / 15 / 50 / 175). need = the 理解 skill; level = the mage level it takes
-- to reach it (5 a level).
CS.SCROLLS = {
    { need = 1, level = 6 },
    { need = 15, level = 16 },
    { need = 50, level = 25 },
    { need = 175, level = 46 },
}

local byId = {}
local function index()
    byId = {}
    for _, b in ipairs(CS.BOXES) do
        byId[CS.ID_BASE + b.item] = { id = CS.ID_BASE + b.item, skill = CS.ROGUE, item = b.item, need = b.need,
            fallback = b.name, kind = "lock" }
    end
    for _, s in ipairs(CS.SCROLLS) do
        byId[CS.ID_BASE + s.need] = { id = CS.ID_BASE + s.need, skill = CS.MAGE, need = s.need, level = s.level,
            kind = "scroll" }
    end
    -- GF-042-A: spell IDs (698, 10059 ...) never meet a box item or a 理解 level.
    for _, p in ipairs(CS.PORTALS) do
        local id = CS.ID_BASE + p.spell
        assert(not byId[id], "ClassServices: two services share an ID")
        byId[id] = { id = id, skill = CS.PORTAL, spell = p.spell, level = p.level, bit = p.bit, faction = p.faction,
            city = p.city, iconPath = "Interface\\Icons\\" .. p.icon, kind = "portal" }
    end
    local sid = CS.ID_BASE + CS.SUMMON
    assert(not byId[sid], "ClassServices: two services share an ID")
    byId[sid] = { id = sid, skill = CS.WARLOCK, spell = CS.SUMMON, level = CS.SUMMON_LEVEL, kind = "summon",
        iconPath = CS.SKILL_ICONS[CS.WARLOCK] }
end
index()
CS.reindex = index -- tests (after changing BOXES / SCROLLS)

-- GF-042-A: where a service "profession" sorts among the services (CS.SKILL_ORDER).
function CS.order(skill)
    for i, s in ipairs(CS.SKILL_ORDER) do if s == skill then return i end end
    return #CS.SKILL_ORDER + 1
end
function CS.isSkill(skill) return skill ~= nil and CS.SKILL_NAMES[tonumber(skill) or -1] ~= nil end
function CS.isService(id) return id ~= nil and byId[tonumber(id) or -1] ~= nil end
function CS.get(id) return byId[tonumber(id) or -1] end
function CS.ids(skill)
    local out = {}
    for id, s in pairs(byId) do if s.skill == skill then out[#out + 1] = id end end
    table.sort(out)
    return out
end

---------------------------------------------------------------------------
-- Names, icons, words (the recipe page and the order form ask here)
---------------------------------------------------------------------------

function CS.skillName(skill) return CS.SKILL_NAMES[tonumber(skill) or -1] end
function CS.skillIcon(skill) return CS.SKILL_ICONS[tonumber(skill) or -1] end

local function itemName(item)
    local info = ns.Widgets and ns.Widgets.itemInfo and ns.Widgets.itemInfo(item)
    local name = info and str(info.name) or ""
    return name ~= "" and name or nil
end
function CS.itemName(id)
    local s = CS.get(id)
    if not (s and s.item) then return nil end
    return itemName(s.item) or s.fallback
end

-- 「開鎖：鐵質保險箱」 / 「解讀卷軸（理解 175）」
function CS.name(id)
    local s = CS.get(id)
    if not s then return nil end
    if s.kind == "lock" then return "開鎖：" .. CS.itemName(id) end
    if s.kind == "portal" then return "傳送門：" .. s.city end
    if s.kind == "summon" then return CS.TEXT.summonName end
    return string.format(CS.TEXT.scrollName, s.need)
end

function CS.icon(id)
    local s = CS.get(id)
    if not s then return nil end
    if s.iconPath then return s.iconPath end -- GF-042-A: the spell's own icon
    local info = s.item and ns.Widgets and ns.Widgets.itemInfo and ns.Widgets.itemInfo(s.item)
    local icon = info and info.icon
    if icon ~= nil and icon ~= "" and icon ~= 0 then return icon end
    return CS.skillIcon(s.skill)
end

CS.TEXT = {
    lock = "盜賊用「開鎖」打開這個箱子，需要開鎖技能 %d。",
    scrollName = "解讀卷軸（理解 %d）",
    scroll = "法師用「解讀卷軸」讀懂沒解讀的卷軸，卷軸寫「需要理解 (%d)」就選這一列。",
    how = "不用準備材料：交易時把箱子放在「不交易」那一格，或交給對方開好再還你。",
    howScroll = "不用準備材料：把卷軸交給法師，法師解讀後交還給你。",
    noMats = "不需要材料",
    -- GF-042-A
    portal = "法師開一道到%s的傳送門，和法師同隊的人點一下就過去。",
    howPortal = "不用準備材料：傳送符文由法師自備。先和法師組隊，到法師身邊。",
    summonName = "召喚儀式",
    summon = "術士用「召喚儀式」把你拉到術士身邊，要再兩位隊友一起點。",
    howSummon = "不用準備材料：靈魂碎片由術士自備。先和術士組隊，不能在戰鬥中；下單時可以寫要召到哪。",
    where = "在 %s",
    whereTip = "所在地：%s",
}
function CS.description(id)
    local s = CS.get(id)
    if not s then return nil end
    local T = CS.TEXT
    if s.kind == "lock" then return string.format(T.lock, s.need) .. "\n" .. T.how end
    if s.kind == "portal" then return string.format(T.portal, s.city) .. "\n" .. T.howPortal end
    if s.kind == "summon" then return T.summon .. "\n" .. T.howSummon end
    return string.format(T.scroll, s.need) .. "\n" .. T.howScroll
end

-- The order form's materials: none; the product is the box or the scroll.
function CS.reagents(id)
    local s = CS.get(id)
    if not s then return nil end
    return { output = s.item, yield = 1, list = {} }
end

---------------------------------------------------------------------------
-- The wire value (pure)
---------------------------------------------------------------------------

function CS.encode(d)
    if type(d) ~= "table" then return nil end
    local out = {}
    local lp = ns.num(d.lp)
    if lp and lp >= 1 then
        out[#out + 1] = "lp=" .. math.min(CS.MAX_SKILL, math.floor(lp))
        if d.le then out[#out + 1] = "le=1" end
    end
    local cp = ns.num(d.cp)
    if cp and cp >= 1 then
        out[#out + 1] = "cp=" .. math.min(CS.MAX_SKILL, math.floor(cp))
        if d.ce then out[#out + 1] = "ce=1" end
    end
    -- GF-042-A: new keys after the old ones.
    local pg = ns.num(d.pg)
    if pg and pg >= 1 and pg <= CS.PORTAL_BITS then out[#out + 1] = "pg=" .. math.floor(pg) end
    if d.sm then out[#out + 1] = "sm=1" end
    if #out == 0 then return nil end
    return table.concat(out, ",")
end

-- { lp, le, cp, ce } or nil (not a CS value). Unknown keys are skipped.
function CS.decode(v)
    if type(v) ~= "string" or v == "" or #v > CS.MAX_VALUE then return nil end
    local d = {}
    for field in v:gmatch("[^,]+") do
        local k, n = field:match("^(%l%l?)=(%d+)$")
        if not k then return nil end
        n = tonumber(n)
        if k == "lp" then
            if n < 1 or n > CS.MAX_SKILL then return nil end
            d.lp = n
        elseif k == "le" then d.le = n == 1 or nil
        elseif k == "cp" then
            if n < 1 or n > CS.MAX_SKILL then return nil end
            d.cp = n
        elseif k == "ce" then d.ce = n == 1 or nil
        elseif k == "pg" then -- GF-042-A
            if n < 1 or n > CS.PORTAL_BITS then return nil end
            d.pg = n
        elseif k == "sm" then d.sm = n == 1 or nil
        end
    end
    return d
end

-- GF-042-A: does the portal bitmask pg hold bit b? (Lua 5.1: no bit ops.)
local function hasBit(pg, b) return pg ~= nil and math.floor(pg / b) % 2 == 1 end
CS.hasBit = hasBit

-- GF-042-A: my faction ("Alliance" / "Horde"), or nil: unknown (every portal shown).
function CS.myFaction()
    local f = str((ns.call(rawget(_G, "UnitFactionGroup"), "player")))
    if f == "Alliance" or f == "Horde" then return f end
    return nil
end

-- Can a member with value d do service s?
local function canDoService(d, s, mine)
    if s.kind == "lock" then return d.lp ~= nil and d.lp >= s.need end
    if s.kind == "scroll" then return d.cp ~= nil and d.cp >= s.need end
    if s.kind == "portal" then
        return hasBit(d.pg, s.bit) and (mine == nil or mine == s.faction)
    end
    if s.kind == "summon" then return d.sm == true end
    return false
end

-- What a member's value lets them do: { [skill] = { ids } } (pure).
function CS.expand(d)
    local out = {}
    if type(d) ~= "table" then return out end
    local mine = (d.pg ~= nil) and CS.myFaction() or nil -- once, and only when there are portals
    for id, s in pairs(byId) do
        if canDoService(d, s, mine) then
            out[s.skill] = out[s.skill] or {}
            table.insert(out[s.skill], id)
        end
    end
    for _, list in pairs(out) do table.sort(list) end
    return out
end

-- A member's decoded value, or nil.
function CS.of(guid)
    local S = ns.Share
    local a = guid and S.authorOf(guid)
    return a and S.decoded(a, CS.GROUP) or nil
end

-- Can this member do service id now (their last shared value)?
function CS.canDo(guid, id)
    local s = CS.get(id)
    if not s then return false end
    local d = CS.of(guid)
    -- GF-044-A: my own value when it was never shared (an order from outside the guild).
    if not d and guid and ns.Data and guid == ns.Data.player().guid and CS.ownData then d = CS.ownData() end
    for _, x in ipairs(CS.expand(d)[s.skill] or {}) do if x == s.id then return true end end
    return false
end

-- The skill a member shared for a service "profession" (開鎖 or 理解), and
-- whether it was worked out from the level.
function CS.skillOf(guid, skill)
    local d = CS.of(guid)
    if not d then return nil end
    if skill == CS.ROGUE and d.lp then return d.lp, d.le == true end
    if skill == CS.MAGE and d.cp then return d.cp, d.ce == true end
    return nil
end

-- GF-042-A 地區: where a service maker is, from the location they share (group
-- Z, the 「分享位置」 switch), only while they are online (an old one says
-- nothing about now). "zone" or "zone - subzone"; nil = not shared / offline.
function CS.whereOf(guid, online)
    if not (guid and online) then return nil end
    local S = ns.Share
    local a = S.authorOf(guid)
    local z = a and S.decoded(a, "Z")
    if type(z) ~= "table" or str(z.zone) == "" then return nil end
    if str(z.subZone) ~= "" then return z.zone .. " - " .. z.subZone end
    return z.zone
end

-- GF-041-A: after a name in the detail pane: 「 225」, or 「 約300」 when the
-- skill was worked out from the level.
function CS.skillTag(guid, skill)
    local n, guessed = CS.skillOf(guid, skill)
    if not n then return "" end
    return " " .. (guessed and "約" or "") .. n
end

---------------------------------------------------------------------------
-- This character
---------------------------------------------------------------------------

local function knows(spell)
    if not spell then return true end
    local f = type(C_SpellBook) == "table" and C_SpellBook.IsSpellKnown
    if type(f) == "function" then
        local okK, r = pcall(f, spell)
        if okK and r == true then return true end
    end
    for _, name in ipairs({ "IsPlayerSpell", "IsSpellKnown" }) do
        local g = rawget(_G, name)
        if type(g) == "function" then
            local okK, r = pcall(g, spell)
            if okK and r == true then return true end
        end
    end
    return false
end
CS.knows = knows

CS.LOCK_NAMES = { ["開鎖"] = true, ["开锁"] = true, ["Lockpicking"] = true }
-- 理解: the skill line's ID and its zhTW name are not known (notes §1); the
-- English name and the likely Chinese ones are tried.
CS.COMPREHEND_NAMES = { ["Comprehension"] = true, ["理解"] = true, ["领悟"] = true, ["領悟"] = true }
-- A skill from the skill list (C_SkillInfo on 16001, the old global list on
-- classic clients) by its line ID or one of its names, or nil.
function CS.readSkill(lineID, names)
    local function pick(name, rank, id)
        rank = ns.num(rank)
        if rank and rank > 0 and ((lineID and ns.num(id) == lineID) or names[str(name)]) then return rank end
        return nil
    end
    local C = rawget(_G, "C_SkillInfo")
    if type(C) == "table" and type(C.GetNumSkillLines) == "function" and type(C.GetSkillLineInfo) == "function" then
        local n = ns.num((ns.call(C.GetNumSkillLines))) or 0
        for i = 1, math.min(n, 200) do
            local t = ns.call(C.GetSkillLineInfo, i)
            if type(t) == "table" then
                local r = pick(t.name, t.rank, t.skillID or t.skillLineID)
                if r then return r end
            end
        end
    end
    local num, info = rawget(_G, "GetNumSkillLines"), rawget(_G, "GetSkillLineInfo")
    if type(num) == "function" and type(info) == "function" then
        local n = ns.num((ns.call(num))) or 0
        for i = 1, math.min(n, 200) do
            local name, _, _, rank = ns.call(info, i)
            local r = pick(name, rank, nil)
            if r then return r end
        end
    end
    return nil
end

-- This character's value now (a table for CS.encode), or nil: nothing to offer.
function CS.readLockSkill() return CS.readSkill(CS.LOCKPICKING_LINE, CS.LOCK_NAMES) end
function CS.readComprehension() return CS.readSkill(nil, CS.COMPREHEND_NAMES) end

-- This character's value now (a table for CS.encode), or nil: nothing to
-- offer. A skill the list does not show is taken as the most the level
-- allows (5 a level), marked as such (le / ce: 「約」 on the page).
function CS.ownData()
    local p = ns.Data.player()
    local level = p.level or 0
    local d = {}
    if p.classToken == "ROGUE" and level >= CS.PICK_LOCK_LEVEL and knows(CS.PICK_LOCK) then
        local rank = CS.readLockSkill()
        if rank then d.lp = rank
        else d.lp, d.le = math.min(CS.MAX_SKILL, level * 5), true end
    end
    if p.classToken == "MAGE" and level >= CS.COMPREHEND_LEVEL and knows(CS.COMPREHEND) then
        local rank = CS.readComprehension()
        if rank then d.cp = rank
        else d.cp, d.ce = math.min(CS.MAX_SKILL, level * 5), true end
    end
    -- GF-042-A: the portals and 召喚儀式 this character has learnt.
    if p.classToken == "MAGE" then
        local pg = 0
        for _, portal in ipairs(CS.PORTALS) do
            if level >= portal.level and knows(portal.spell) then pg = pg + portal.bit end
        end
        if pg > 0 then d.pg = pg end
    end
    if p.classToken == "WARLOCK" and level >= CS.SUMMON_LEVEL and knows(CS.SUMMON) then d.sm = true end
    if not d.lp and not d.cp and not d.pg and not d.sm then return nil end
    return d
end
function CS.ownValue() return CS.encode(CS.ownData()) end

ns.Share.registerGroup({
    name = "CLASS_SERVICES",
    ["local"] = true,
    tomb = true,
    match = function(g) return g == CS.GROUP end,
    encode = function(_, d) if type(d) == "string" then return d end return CS.encode(d) end,
    decode = function(_, v) return CS.decode(v) end,
    ownGroups = { CS.GROUP },
    own = function() return CS.ownValue() end,
})

-- The 開鎖 skill goes up while picking: share it again (merged, as a talent change).
local events = CreateFrame("Frame")
for _, e in ipairs({ "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "LEARNED_SPELL_IN_TAB", "SPELLS_CHANGED" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function()
    if ns.Share.store() then ns.coalesce("class-services", 2, function() ns.Share.ownChanged() end) end
end)
