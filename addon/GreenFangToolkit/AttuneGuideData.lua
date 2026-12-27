-- The 龍火護符 (Drakefire Amulet, item 16309) quest chains for 冒險指南
-- (GF-053-B), one per faction. Written in our own words from Blizzard's two
-- Forever raid posts (order and zhTW names) and player guides; every quest ID
-- was looked up on Wowhead's Forever database (wowhead.com/forever/quest=<ID>,
-- read 2026-12-27; docs/research/GF-053-B_notes.md has the table). NOTHING
-- here was checked in the game.
--
-- Route fields: faction, title, dungeons, level (a guide's figure, 未確認),
-- notes (lines under the steps), source.
-- Step fields:
--   id          unique in the route
--   where       the place as the page says it (a dungeon, a zone)
--   zone, zoneEN, mapID   the map 看地圖 / the link opens (classic uiMapIDs,
--               checked by name at run time, SleepingBagMap.mapFor)
--   points      pins, ONLY where two or more guides give the same spot
--               (within about one map unit); else none (the map opens without a pin)
--   quests      { id, name, checked, src }: name = the page's name when the
--               game gives none; checked = the ID was found on Wowhead Forever
--               (only checked IDs are read from the quest log)
--   anyOf       the step is done when ANY of its quests is (the same quest under
--               two IDs); default: when all are (真正的大師, six in a row)
--   phase       steps of one phase are parallel (the four 顱骨的試煉); default:
--               the step's number
--   text        one sentence: where, what, which dungeon / a group
--   tip         at most one sentence; 未確認 where the guides disagree

local _, ns = ...

ns.AttuneGuideRoutes = ns.AttuneGuideRoutes or {}

local WH = "Wowhead 永恆版有頁面"
local function q(id, name) return { id = id, name = name, checked = true, src = WH } end

ns.AttuneGuideRoutes.Horde = {
    faction = "Horde",
    title = "龍火護符（部落）",
    dungeons = "地城：黑石塔下層、上層",
    level = "攻略說 55 級以上（未確認）",
    source = "暴雪永恆版公告、Wowhead 永恆版、Warcraft Tavern、Skycoach 等攻略交叉比對",
    notes = {
        "進黑石塔上層：攻略說隊伍裡要有一人帶晉升印記（未確認）。",
    },
    steps = {
        { id = "blood", where = "荒蕪之地 卡加斯", zone = "荒蕪之地", zoneEN = "Badlands", mapID = 1418,
          points = { { x = 5.8, y = 47.4, kind = "start", label = "督軍高圖斯", conf = "multi",
                       src = "Warcraft Tavern 5.8, 47.4；Skycoach 5.8, 47.6" } },
          quests = { q(98325, "鮮血與雷霆") },
          text = "到荒蕪之地西邊的卡加斯找督軍高圖斯，接任務也交給他。",
          tip = "永恆版新增的任務。" },
        { id = "command", where = "黑石塔下層", zone = "荒蕪之地", zoneEN = "Badlands", mapID = 1418,
          points = { { x = 5.8, y = 47.4, kind = "turnin", label = "督軍高圖斯", conf = "multi",
                       src = "Warcraft Tavern 5.8, 47.4；Skycoach 5.8, 47.6" } },
          quests = { q(4903, "督軍的命令") },
          text = "在黑石塔下層打倒歐莫克、沃恩、維姆薩拉克，撿重要的黑石文件，回卡加斯交給高圖斯。",
          tip = "要組 5 人隊。" },
        { id = "eitrigg", where = "奧格瑪", zone = "奧格瑪", zoneEN = "Orgrimmar", mapID = 1454,
          points = { { x = 34.3, y = 39.1, kind = "start", label = "伊崔格", conf = "multi",
                       src = "Warcraft Tavern 34.3, 39.1；Skycoach 34.6, 38.6" },
                     { x = 32.0, y = 37.8, kind = "turnin", label = "索爾", conf = "multi",
                       src = "Warcraft Tavern、Skycoach 都是 32.0, 37.8" } },
          quests = { q(4941, "伊崔格的智慧") },
          text = "到奧格瑪找伊崔格，聽完再去找索爾。" },
        { id = "rend", where = "黑石塔上層，未確認", zone = "奧格瑪", zoneEN = "Orgrimmar", mapID = 1454,
          points = { { x = 32.0, y = 37.8, kind = "turnin", label = "索爾", conf = "multi",
                       src = "Warcraft Tavern、Skycoach 都是 32.0, 37.8" } },
          quests = { q(4974, "為了部落！") },
          text = "打倒大酋長雷德．黑手，把他的頭交給奧格瑪的索爾。",
          tip = "要組隊；攻略寫上層、暴雪公告寫下層，未確認。" },
        { id = "wind", where = "奧格瑪", zone = "奧格瑪", zoneEN = "Orgrimmar", mapID = 1454,
          points = { { x = 32.0, y = 37.8, kind = "turnin", label = "索爾", conf = "multi",
                       src = "Warcraft Tavern、Skycoach 都是 32.0, 37.8" } },
          quests = { q(6566, "風捎來的事物") },
          text = "留在索爾身邊聽他說完。" },
        { id = "champion", where = "淒涼之地", zone = "淒涼之地", zoneEN = "Desolace", mapID = 1443,
          quests = { q(6567, "部落勇士") },
          text = "到淒涼之地找雷克薩。",
          tip = "雷克薩會在區域裡走動，地圖不標位置。" },
        { id = "testament", where = "西瘟疫之地", zone = "西瘟疫之地", zoneEN = "Western Plaguelands", mapID = 1422,
          points = { { x = 50.8, y = 77.8, kind = "turnin", label = "巫女米蘭達", conf = "multi",
                       src = "Warcraft Tavern、Skycoach 都是 50.8, 77.8" } },
          quests = { q(6568, "雷克薩的證詞") },
          text = "到西瘟疫之地找巫女米蘭達。" },
        { id = "oculus", where = "黑石塔上層，回西瘟疫之地", zone = "西瘟疫之地", zoneEN = "Western Plaguelands", mapID = 1422,
          points = { { x = 50.8, y = 77.8, kind = "turnin", label = "巫女米蘭達", conf = "multi",
                       src = "Warcraft Tavern、Skycoach 都是 50.8, 77.8" } },
          quests = { q(6569, "眼之幻象") },
          text = "在黑石塔收集 20 個黑色龍人之眼，交給米蘭達，拿到龍形護符。",
          tip = "要組隊。" },
        { id = "emberstrife", where = "塵泥沼澤", zone = "塵泥沼澤", zoneEN = "Dustwallow Marsh", mapID = 1445,
          points = { { x = 56.2, y = 86.4, kind = "turnin", label = "艾博斯塔夫", conf = "multi",
                       src = "Warcraft Tavern 56.2, 86.4；Skycoach 56.8, 87.4" } },
          quests = { q(6570, "艾博斯塔夫") },
          text = "帶著龍形護符到塵泥沼澤南邊的龍巢找艾博斯塔夫。",
          tip = "沒帶龍形護符，他不會理你。" },
        { id = "scryer", phase = 10, where = "冬泉谷", zone = "冬泉谷", zoneEN = "Winterspring", mapID = 1452,
          quests = { q(6582, "顱骨的試煉：斯克利爾") },
          text = "在冬泉谷打倒藍龍斯克利爾，把顱骨交給艾博斯塔夫。",
          tip = "四個試煉不分先後，都是精英，要組隊。" },
        { id = "somnus", phase = 10, where = "悲傷沼澤", zone = "悲傷沼澤", zoneEN = "Swamp of Sorrows", mapID = 1435,
          quests = { q(6583, "顱骨的試煉：索姆努斯") },
          text = "在悲傷沼澤打倒綠龍索姆努斯，把顱骨交給艾博斯塔夫。" },
        { id = "chronalis", phase = 10, where = "塔納利斯 時光之穴外", zone = "塔納利斯", zoneEN = "Tanaris", mapID = 1446,
          quests = { q(6584, "顱骨的試煉：克魯納里斯") },
          text = "在塔納利斯時光之穴外打倒青銅龍克魯納里斯，把顱骨交給艾博斯塔夫。" },
        { id = "axtroz", phase = 10, where = "濕地 格瑞姆巴托旁", zone = "濕地", zoneEN = "Wetlands", mapID = 1437,
          quests = { q(6585, "顱骨的試煉：埃克托茲") },
          text = "在濕地格瑞姆巴托旁打倒紅龍埃克托茲，把顱骨交給艾博斯塔夫。" },
        { id = "ascension", where = "淒涼之地", zone = "淒涼之地", zoneEN = "Desolace", mapID = 1443,
          quests = { q(6601, "晉升...") },
          text = "四個顱骨都交了以後，把黯淡的龍火護符帶回淒涼之地給雷克薩。" },
        { id = "blood-champion", where = "黑石塔上層，回淒涼之地", zone = "淒涼之地", zoneEN = "Desolace", mapID = 1443,
          quests = { q(6602, "黑龍勇士之血") },
          text = "在黑石塔上層打倒達基薩斯將軍，把他的血交給雷克薩，拿到龍火護符。",
          tip = "要組隊。" },
    },
}

ns.AttuneGuideRoutes.Alliance = {
    faction = "Alliance",
    title = "龍火護符（聯盟）",
    dungeons = "地城：黑石深淵、黑石塔上層",
    level = "攻略說 48 級可接、從弄皺的便箋起 50 級（未確認）",
    source = "暴雪永恆版公告、Wowhead 永恆版、Warcraft Tavern、Skycoach 等攻略交叉比對",
    notes = {
        "進黑石塔上層：攻略說隊伍裡要有一人帶晉升印記（未確認）。",
        "人名與首領名是暫譯，以遊戲畫面為準。",
    },
    steps = {
        { id = "menace", where = "燃燒平原 摩根的崗哨", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          points = { { x = 85.7, y = 68.9, kind = "start", label = "赫林迪斯．河角", conf = "multi",
                       src = "Warcraft Tavern 85.7, 68.9；Skycoach 85.6, 69.0" } },
          quests = { q(4182, "龍人禍害") },
          text = "到燃燒平原東邊摩根的崗哨找赫林迪斯．河角，殺附近的龍人再回去交任務。" },
        { id = "masters", where = "赤脊山、暴風城、燃燒平原", zone = "赤脊山", zoneEN = "Redridge Mountains", mapID = 1433,
          points = { { x = 24.9, y = 44.5, kind = "turnin", label = "所羅門法官", conf = "multi",
                       src = "Warcraft Tavern 24.9, 44.5；Skycoach 24.8, 44.2" } },
          quests = { q(4183, "真正的大師"), q(4184, "真正的大師"), q(4185, "真正的大師"),
                     q(4186, "真正的大師"), q(4223, "真正的大師"), q(4224, "真正的大師") },
          text = "跑腿送信：湖畔鎮的所羅門法官、暴風要塞的伯瓦爾、再回湖畔鎮，然後找摩根的崗哨的麥斯威爾元帥、襤褸的約翰，再回麥斯威爾。",
          tip = "六個任務同名，六段都做完這一步才算完成。" },
        { id = "windsor", where = "黑石深淵", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          quests = { q(4241, "溫德索爾元帥") },
          text = "進黑石深淵找溫德索爾元帥。",
          tip = "要組 5 人隊。" },
        { id = "abandoned", where = "燃燒平原 摩根的崗哨", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          points = { { x = 84.7, y = 68.9, kind = "turnin", label = "麥斯威爾元帥", conf = "multi",
                       src = "Warcraft Tavern 84.7, 68.9；Skycoach 84.6, 68.8" } },
          quests = { q(4242, "棄絕希望") },
          text = "回摩根的崗哨交給麥斯威爾元帥。",
          tip = "任務鏈在這裡停住，要撿到下一步的便箋才接得下去。" },
        { id = "note", where = "黑石深淵", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          quests = { q(4264, "弄皺的便箋") },
          text = "在黑石深淵打鐵怒矮人，撿到弄皺的便箋，交給溫德索爾元帥。",
          tip = "便箋是隨機掉落，可能要打很多隻。" },
        { id = "shred", where = "黑石深淵", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          quests = { q(4282, "一絲希望") },
          text = "在黑石深淵打倒魔像領主阿格曼奇和安格弗將軍，回報溫德索爾。" },
        { id = "jailbreak", where = "黑石深淵，回摩根的崗哨", zone = "燃燒平原", zoneEN = "Burning Steppes", mapID = 1428,
          points = { { x = 84.7, y = 68.9, kind = "turnin", label = "麥斯威爾元帥", conf = "multi",
                       src = "Warcraft Tavern 84.7, 68.9；Skycoach 84.6, 68.8" } },
          quests = { q(4322, "逃獄！") },
          text = "在黑石深淵護送溫德索爾逃出去，回摩根的崗哨交給麥斯威爾。",
          tip = "護送途中他死了要重來。" },
        { id = "rendezvous", where = "暴風城 城門口", zone = "暴風城", zoneEN = "Stormwind City", mapID = 1453,
          quests = { q(6402, "暴風城會合") },
          text = "到暴風城門口找侍從洛威。",
          tip = "兩份攻略給的座標不一樣，地圖不標位置。" },
        { id = "masquerade", anyOf = true, where = "暴風城 暴風要塞", zone = "暴風城", zoneEN = "Stormwind City", mapID = 1453,
          quests = { q(6403, "盛大的假面舞會"), q(99435, "盛大的假面舞會") },
          text = "跟著溫德索爾走進暴風要塞，看完劇情交任務。",
          tip = "永恆版這個任務有兩個編號，做了哪一個都算。" },
        { id = "eye", where = "冬泉谷 瑪索里爾洞穴", zone = "冬泉谷", zoneEN = "Winterspring", mapID = 1452,
          points = { { x = 54.6, y = 51.3, kind = "turnin", label = "哈蕾", conf = "multi",
                       src = "Warcraft Tavern 54.6, 51.3；Skycoach 54.6, 51.2" } },
          quests = { q(6501, "龍之眼") },
          text = "從伯瓦爾接任務，到冬泉谷瑪索里爾洞穴深處找哈蕾。",
          tip = "洞底要踩符文才上得去。" },
        { id = "amulet", where = "黑石塔上層，回冬泉谷", zone = "冬泉谷", zoneEN = "Winterspring", mapID = 1452,
          points = { { x = 54.6, y = 51.3, kind = "turnin", label = "哈蕾", conf = "multi",
                       src = "Warcraft Tavern 54.6, 51.3；Skycoach 54.6, 51.2" } },
          quests = { q(6502, "龍火護符") },
          text = "在黑石塔上層打倒達基薩斯將軍，把他的血交給哈蕾，拿到龍火護符。",
          tip = "要組隊。" },
    },
}
