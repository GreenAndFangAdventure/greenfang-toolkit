-- AdventureData (GF-002-B, spec R-4.1): the classic 1.x dungeons the
-- adventure tickets can target, and the nine new ones of WoW Forever
-- (GF-002-K). Written for the toolkit (names and the usual level ranges of
-- the 1.x dungeons; Blizzard's announcement for the new ones); no data
-- copied from other addons.
-- id: short ASCII key used on the wire; min/max: suggested levels.
--
-- GF-002-I (R-17.14 - R-17.16): the list drives everything (the picker, the
-- row art, the instance check, the default roles): a new dungeon or raid is
-- one more line here. category = "dungeon" | "raid"; size = the group size
-- (5 / 10 / 20 / 40), which gives the roles a new ticket starts with
-- (SIZE_ROLES); cap = the usual most people (default: size; GF-073-A: the
-- leader may set more, up to 40, the 人數 panel only says it is past this);
-- icon = the group finder art LFGIcon-<icon> (GameIcons
-- adds a fallback). The 團本 tab appears once a "raid" line exists.

local _, ns = ...

local Data = {}
ns.AdventureData = Data

Data.CATEGORIES = { "dungeon", "raid" }
Data.CATEGORY_NAME = { dungeon = "地城", raid = "團本" }
-- R-17.16: the roles a ticket starts with, by group size (raid rules come later).
Data.SIZE_ROLES = {
    [5] = { t = 1, h = 1, d = 3 }, [10] = { t = 2, h = 3, d = 5 },
    [20] = { t = 3, h = 5, d = 12 }, [40] = { t = 5, h = 10, d = 25 },
}

-- GF-002-K3: the folder of the loading screens (artPath below).
local LS = "Interface\\Glues\\LoadingScreens\\"

Data.DUNGEONS = {
    -- instance: the 1.x instance (map) ID GetInstanceInfo gives; 16001 not verified.
    -- Wings that share one instance (血色修道院, 黑石塔, 厄運之槌) share the ID.
    -- GF-002-K2: names as the game's zh-TW client writes them (owner's two
    -- community sites agree): 黑澗深淵, 暴風城監獄, 挖掘場：濕地, 沉沒的神廟,
    -- 血色修道院：軍械庫. Levels stay Blizzard's / the classic ranges. A name
    -- before "：" is what Adv.currentDungeon matches (挖掘場 for 挖掘場：濕地).
    -- GF-002-K: the nine new dungeons of WoW Forever (Blizzard's announcement
    -- 24301455: names and levels as published). forever = true marks them.
    -- Lines are placed by their min level.
    -- GF-002-K3 (owner 2026-12-04, research docs/research/GF-002-K3_forever-dungeon-icons.md):
    -- the client's own data tables of 1.60.1 (wago.tools, build 1.60.1.71139):
    -- instance = Map ID (GroupFinderActivity.MapID, the same as Map.ID); the
    -- client has no LFGIcon art for them (LFGDungeons.IconTextureFileID 0), so
    -- art = the file ID of the dungeon's own new loading screen
    -- (Map.LoadingScreenID -> LoadingScreens.MainImageFileDataID) and artPath
    -- its file name; GameIcons crops it to a square and falls back to the key.
    -- Not checked in the client yet (tests/addon/MANUAL.md GF-002-K3).
    -- GF-073-A: every line's size checked against the client's tables (wago.tools,
    -- wowf 1.60.1.71619: Map.MaxPlayers, MapDifficulty.MaxPlayers of the Normal
    -- difficulty, GroupFinderActivity.MaxPlayers, each wing on its own): all agree
    -- with the sizes here except 克羅多克要塞 (below, cap 10 by the owner); the table is in
    -- docs/research/GF-073-A_group-sizes.md. Nothing checked in game.
    { id = "rfc", short = "怒焰", name = "怒焰裂谷", min = 13, max = 18, instance = 389, icon = "RagefireChasm" },
    { id = "thanes", short = "族長", name = "族長之廳", min = 13, max = 18, instance = 3065, forever = true,
        art = 7963781, artPath = LS .. "Camelot160\\Main\\loadscreen_camelot_oldironforge" },
    { id = "lordr", short = "羅德隆", name = "羅德隆廢墟", min = 15, max = 20, instance = 2999, forever = true,
        art = 7963782, artPath = LS .. "Camelot160\\Main\\loadscreen_camelot_ruinsoflordaeron" },
    { id = "wc", short = "哀嚎", name = "哀嚎洞穴", min = 17, max = 24, instance = 43, icon = "WailingCaverns" },
    { id = "dm", short = "死礦", name = "死亡礦坑", min = 17, max = 26, instance = 36, icon = "Deadmines" },
    { id = "sfk", short = "影牙", name = "影牙城堡", min = 22, max = 30, instance = 33, icon = "ShadowFangKeep" },
    { id = "bfd", short = "黑澗淵", name = "黑澗深淵", min = 24, max = 32, instance = 48, icon = "BlackfathomDeeps" },
    { id = "stk", short = "監獄", name = "暴風城監獄", min = 24, max = 32, instance = 34, icon = "StormwindStockades" },
    { id = "excav", short = "挖掘場", name = "挖掘場：濕地", min = 24, max = 29, instance = 2998, forever = true,
        art = 7963777, artPath = LS .. "Camelot160\\Main\\loadscreen_camelot_excavation" },
    { id = "dalaran", short = "達拉然", name = "達拉然城", min = 28, max = 33, instance = 2959, forever = true,
        art = 7963775, artPath = LS .. "Camelot160\\Main\\loadscreen_camelot_dalaran" },
    { id = "gnr", short = "諾姆", name = "諾姆瑞根", min = 29, max = 38, instance = 90, icon = "Gnomeregan" },
    { id = "rfk", short = "剃刀沼", name = "剃刀沼澤", min = 29, max = 38, instance = 47, icon = "RazorfenKraul" },
    { id = "smg", short = "墓地", name = "血色修道院：墓地", min = 26, max = 36, instance = 189, icon = "ScarletMonastery" },
    { id = "sml", short = "圖書館", name = "血色修道院：圖書館", min = 29, max = 39, instance = 189, icon = "ScarletMonastery" },
    { id = "sma", short = "軍械庫", name = "血色修道院：軍械庫", min = 32, max = 42, instance = 189, icon = "ScarletMonastery" },
    { id = "smc", short = "大教堂", name = "血色修道院：大教堂", min = 35, max = 45, instance = 189, icon = "ScarletMonastery" },
    { id = "drowned", short = "沉沒城", name = "沉沒之城", min = 35, max = 40, instance = 2970, forever = true,
        art = 7963741, artPath = LS .. "Expansion0\\Main\\loadscreen_thedrownedcity_7963741" },
    { id = "rfd", short = "剃刀高", name = "剃刀高地", min = 37, max = 46, instance = 129, icon = "RazorfenDowns" },
    -- GF-073-A (docs/research/GF-073-A_group-sizes.md, wowf 1.60.1.71619): 克羅多克要塞
    -- is the one line the tables disagree on (MapDifficulty 6144 / 6145: 10;
    -- GroupFinderActivity 1986: 5). owner 2027-01-02 決定比照黑石塔下層；官方新聞歸
    -- 五人地城，用戶端 MapDifficulty 上限值 10，無人實測. So: size 5 (1 1 3), cap 10.
    { id = "kroldok", short = "克羅多", name = "克羅多克要塞", min = 40, max = 45, instance = 3039, forever = true,
        art = 7963780, artPath = LS .. "Expansion0\\Main\\loadscreen_kroldokstronghold_7963780", cap = 10 },
    { id = "ul", short = "奧達曼", name = "奧達曼", min = 41, max = 51, instance = 70, icon = "Uldaman" },
    { id = "zf", short = "祖爾", name = "祖爾法拉克", min = 44, max = 54, instance = 209, icon = "ZulFarak" },
    { id = "mar", short = "瑪拉頓", name = "瑪拉頓", min = 46, max = 55, instance = 349, icon = "Maraudon" },
    { id = "alcaz", short = "奧卡茲", name = "奧卡茲監獄", min = 48, max = 53, instance = 2994, forever = true,
        art = 7963734, artPath = LS .. "Expansion0\\Main\\loadscreen_alcazprison_7963734" },
    { id = "st", short = "神廟", name = "沉沒的神廟", min = 50, max = 56, instance = 109, icon = "SunkenTemple" },
    { id = "brd", short = "黑石深", name = "黑石深淵", min = 52, max = 60, instance = 230, icon = "BlackrockDepths" },
    -- GF-071-A (owner 2027-01-01 「照建議改」): the client's data tables of 1.60.1
    -- (wago.tools, build 1.60.1.71619): Map 229 MaxPlayers 10, MapDifficulty 1 and
    -- 201 both 10; GroupFinderActivity 812 (黑下) 5, 837 (黑上) 10. 黑下 starts at 5
    -- (1 1 3) and the leader may raise it to 10; 黑上 is 10 (2 3 5). Both stay
    -- dungeons. Whether the server changes it: not checked; not verified in game.
    { id = "lbrs", short = "黑石下", name = "黑石塔下層", min = 55, max = 60, instance = 229, icon = "BlackrockSpire",
        cap = 10 },
    { id = "blackmaw", short = "黑喉", name = "黑喉要塞", min = 55, max = 60, instance = 2974, forever = true,
        art = 7963784, artPath = LS .. "Expansion0\\Main\\loadscreen_blackmawhold_7963784" },
    { id = "ubrs", short = "黑石上", name = "黑石塔上層", min = 58, max = 60, instance = 229, icon = "BlackrockSpire",
        size = 10 },
    { id = "dme", short = "厄運東", name = "厄運之槌：東", min = 55, max = 60, instance = 429, icon = "DireMaul" },
    { id = "dmw", short = "厄運西", name = "厄運之槌：西", min = 57, max = 60, instance = 429, icon = "DireMaul" },
    { id = "dmn", short = "厄運北", name = "厄運之槌：北", min = 57, max = 60, instance = 429, icon = "DireMaul" },
    { id = "strat", short = "斯坦", name = "斯坦索姆", min = 58, max = 60, instance = 329, icon = "Stratholme" },
    { id = "scholo", short = "通靈", name = "通靈學院", min = 58, max = 60, instance = 289, icon = "Scholomance" },
    { id = "shaper", short = "塑造者", name = "塑造者殿堂", min = 58, max = 60, instance = 3001, forever = true,
        art = 7963783, artPath = LS .. "Expansion0\\Main\\loadscreen_theshapersterrace_7963783" },
    -- GF-028-B (GF-028-A §1, §6.1 P1-1, §11.1 #1): the three raids of 12/9 (團本冒險業務).
    -- Names are the research's working names until the zh-TW client (D-027 第 8 題);
    -- sizes and levels as announced. instance = nil: the map numbers are NOT
    -- verified (the probe 探測 → 團本首領 reads them, §11.3 P1); 奧妮克希亞 keeps
    -- the classic 249, also unverified. Art: GF-072-A below.
    -- hours = the default slot length of a new ticket (P1-2). key = what it takes
    -- to enter (a hint, never checked). The ids go on the wire: never change them.
    -- GF-060-A: code = the raid's one letter in 團本意願 (RW / RWM, GF-054-A §5.1):
    -- only add, never change one; "c" is never a code (RWM's 清除).
    -- GF-072-A: each raid its own art, from the client's tables (wago.tools, wowf
    -- 1.60.1.71619): Map 3052 The Barrow Deeps → LoadingScreens 646 →
    -- MainImageFileDataID 7963774; Map 2981 Hyjal Summit → 649 → 7963778 (the
    -- file names are the community list's). Onyxia's Lair (249) has no new
    -- loading screen; the game's own LFGIcon-OnyxiaEncounter (FDID 329121).
    -- The map IDs are not put in instance yet (not seen in the client). Not
    -- checked in the Forever client.
    { id = "barrow", short = "地深", name = "地深獸穴", min = 60, max = 60, category = "raid", size = 10, forever = true,
        hours = 3, unverified = true, code = "b",
        art = 7963774, artPath = LS .. "Expansion0\\Main\\loadscreen_thebarrowdeeps_7963774" },
    { id = "hyjal", short = "海加爾", name = "海加爾山之巔", min = 60, max = 60, category = "raid", size = 20, forever = true,
        hours = 3, unverified = true, code = "h",
        art = 7963778, artPath = LS .. "Expansion0\\Main\\loadscreen_hyjalsummit_7963778" },
    { id = "onyxia", short = "奧妮", name = "奧妮克希亞的巢穴", min = 60, max = 60, category = "raid", size = 40,
        forever = true, instance = 249, hours = 3, unverified = true, key = "drakefire", code = "o",
        icon = "OnyxiaEncounter" },
}

-- Fill the defaults and the index. Call again after adding lines (Data.add).
function Data.rebuild()
    Data.byId = {}
    for i, d in ipairs(Data.DUNGEONS) do
        d.category = d.category or "dungeon"
        d.size = d.size or (d.category == "raid" and 40 or 5)
        d.cap = math.max(tonumber(d.cap) or 0, d.size) -- GF-071-A: never below size
        d.order = i
        Data.byId[d.id] = d
    end
    if ns.GameIcons and ns.GameIcons.registerDungeons then ns.GameIcons.registerDungeons(Data.DUNGEONS) end
end

-- One more destination (a raid later on); returns false for a bad or known id.
function Data.add(d)
    if type(d) ~= "table" or type(d.id) ~= "string" or not d.id:match("^[0-9a-z]+$") or (Data.byId or {})[d.id] then return false end
    if type(d.min) ~= "number" or type(d.max) ~= "number" or type(d.name) ~= "string" then return false end
    Data.DUNGEONS[#Data.DUNGEONS + 1] = d
    Data.rebuild()
    return true
end

-- Remove one (tests).
function Data.remove(id)
    for i = #Data.DUNGEONS, 1, -1 do if Data.DUNGEONS[i].id == id then table.remove(Data.DUNGEONS, i) end end
    Data.rebuild()
end

-- R-6.1 "等級合適": a few levels below the range still fit (a strong group can carry).
Data.LEVEL_SLACK = 3

function Data.fits(id, level)
    local d = Data.byId[id]
    if not d or type(level) ~= "number" then return d ~= nil end
    return level >= d.min - Data.LEVEL_SLACK and level <= d.max + Data.LEVEL_SLACK
end

-- Dungeons for a level (R-4.1: filtered by the player's level), in list order.
function Data.forLevel(level)
    local out = {}
    for _, d in ipairs(Data.DUNGEONS) do
        if type(level) ~= "number" or Data.fits(d.id, level) then out[#out + 1] = d end
    end
    return out
end

-- R-17.15: the lines of one category.
function Data.list(category)
    local out = {}
    for _, d in ipairs(Data.DUNGEONS) do if d.category == (category or "dungeon") then out[#out + 1] = d end end
    return out
end
function Data.has(category) return #Data.list(category) > 0 end

-- R-17.15: sorted by my level (the nearest range first, the list order on a tie);
-- onlyFit = 適合我.
function Data.sorted(category, level, onlyFit)
    local out = {}
    for _, d in ipairs(Data.list(category)) do
        if not onlyFit or Data.fits(d.id, level) then out[#out + 1] = d end
    end
    if type(level) == "number" then
        local function dist(d)
            if level < d.min then return d.min - level end
            if level > d.max then return level - d.max end
            return 0
        end
        table.sort(out, function(x, y)
            local a, b = dist(x), dist(y)
            if a ~= b then return a < b end
            return x.order < y.order
        end)
    end
    return out
end

-- R-17.16: the roles a new ticket for this destination starts with.
function Data.defaultRoles(id)
    local d = Data.byId[id]
    local r = Data.SIZE_ROLES[d and d.size or 5] or Data.SIZE_ROLES[5]
    return { t = r.t, h = r.h, d = r.d }
end
function Data.size(id) local d = Data.byId[id]; return d and d.size or 5 end
-- GF-071-A: the usual most people of this destination; the same as size except
-- where a line says more (黑石塔下層: 5, up to 10). GF-073-A: no longer a limit:
-- the 人數 panel goes on to 40 and only says when a ticket is past this.
function Data.cap(id) local d = Data.byId[id]; return d and (d.cap or d.size) or 5 end
-- GF-028-B (P1-2): the slot length (hours) a new ticket for this destination starts with, or nil.
function Data.hours(id) local d = Data.byId[id]; return d and d.hours or nil end
function Data.category(id) local d = Data.byId[id]; return d and d.category or "dungeon" end

function Data.name(id) local d = Data.byId[id]; return d and d.name or tostring(id) end
-- GF-002-C: the short name on a row (the full name is in the tooltip).
function Data.short(id) local d = Data.byId[id]; return d and (d.short or d.name) or tostring(id) end

Data.rebuild()
