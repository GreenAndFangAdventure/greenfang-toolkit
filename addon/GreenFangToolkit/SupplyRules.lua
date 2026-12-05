-- SupplyRules (GF-009-02, v2.0 附錄 A §3): collection rules as data. A new
-- collection only adds a rule here; the calculation (Supply.lua), the GFTKS
-- group and the page work from the data. Logic always uses ItemIDs; names
-- and icons come from the client when the page draws.
--
-- state: "experimental" (candidate data, not checked in the Forever client:
-- only used after the player turns on 試用) / "enabled" (a working rule) /
-- "disabled". A new rule starts experimental; only the owner's in-game check
-- may turn it into "enabled" (附錄 A §12.1).
-- GF-009-R: the owner decided on 2026-12-05 (「自動集料改成正式」) to enable
-- the four rules below without that check. Classic data (Wowhead) shows their
-- items are tradeable; they are not checked in the Forever client.
--
-- GF-009-Q: a chapter lists its items one of two ways:
--   pages = { 1, 4, ... }  with rule.itemIDFor / rule.itemLabel (each needs
--                          rule.perItemRequired, default 1), or
--   list = { { itemID = n, need = n, label = text or nil }, ... }
--                          (a need of its own per item; no label = the
--                          client's item name).
-- Several chapters may share one questID (a single quest in parts).
-- doneItemID (optional): holding this item anywhere counted (行囊, 材料袋,
-- 銀行, 信箱) counts the chapter as done, for quests whose parts are bound
-- into a soulbound item before the turn-in. It is only read, never shared:
-- it is not in rule.items and never goes into a snapshot.
-- Data sources: docs/research GF-009-Q (Questie classic / Forever database,
-- Wowhead Classic tooltips).

local _, ns = ...

local Rules = {}
ns.SupplyRules = Rules

-- Bumped when the rule data changes in a way older clients cannot read.
Rules.LIBRARY_VERSION = 1

local function pageItem(page) return 2724 + page end

Rules.list = {
    {
        collectionID = "green_hills_pages",
        num = 1,                -- the GFTKS group is "C" .. num
        rulesVersion = 1,
        state = "enabled", -- GF-009-R owner 2026-12-05; classic data, Forever not checked (附錄 A §3)
        title = "荊棘谷書頁",
        parentQuestID = 338,
        perItemRequired = 1,
        -- Tradeable is the classic data (Wowhead); not checked in the Forever client.
        candidateTradeable = true,
        -- How a chapter counts as done: the chapter quest is flagged completed
        -- (C_QuestLog.IsQuestFlaggedCompleted). In the log = collecting it.
        chapters = {
            { questID = 339, title = "第一章", pages = { 1, 4, 6, 8 } },
            { questID = 340, title = "第二章", pages = { 10, 11, 14, 16 } },
            { questID = 341, title = "第三章", pages = { 18, 20, 21, 24 } },
            { questID = 342, title = "第四章", pages = { 25, 26, 27 } },
        },
        itemIDFor = pageItem,   -- expanded below into chapter.items
        itemLabel = function(page) return string.format("第%d頁", page) end,
        -- Not on any of its quests: keep this many of each page (附錄 A §3.2).
        reserveWhenIdle = 1,
    },
    -- GF-009-Q: 丟失的書頁 (quest 6504, Horde, Ashenvale, level 30). The 12
    -- pages drop for everyone and have no binding; four pages are bound into
    -- a chapter (soulbound, unique), the three chapters go to the quest.
    {
        collectionID = "shredder_manual",
        num = 2,
        rulesVersion = 1,
        state = "enabled", -- GF-009-R owner 2026-12-05; classic data, Forever not checked
        title = "伐木機操作手冊（部落）",
        perItemRequired = 1,
        candidateTradeable = true,
        chapters = {
            { questID = 6504, title = "第一章", pages = { 1, 2, 3, 4 }, doneItemID = 16642 },
            { questID = 6504, title = "第二章", pages = { 5, 6, 7, 8 }, doneItemID = 16643 },
            { questID = 6504, title = "第三章", pages = { 9, 10, 11, 12 }, doneItemID = 16644 },
        },
        itemIDFor = function(page) return 16644 + page end,
        itemLabel = function(page) return string.format("第%d頁", page) end,
        reserveWhenIdle = 1,
    },
    -- GF-009-Q: 能量水晶 (quest 4284, both sides, Un'Goro, level 53): 7 of
    -- each colour, no binding. The crystals are also used by the repeatable
    -- crystal quests (4381-4386) after this one; those are not counted.
    {
        collectionID = "power_crystals",
        num = 3,
        rulesVersion = 1,
        state = "enabled", -- GF-009-R owner 2026-12-05; classic data, Forever not checked
        title = "能量水晶",
        candidateTradeable = true,
        chapters = {
            { questID = 4284, title = "每色 7 顆（安戈洛環形山）", list = {
                { itemID = 11186, need = 7, label = "紅色水晶" },
                { itemID = 11184, need = 7, label = "藍色水晶" },
                { itemID = 11188, need = 7, label = "黃色水晶" },
                { itemID = 11185, need = 7, label = "綠色水晶" },
            } },
        },
        reserveWhenIdle = 7,
    },
    -- GF-009-Q: 巨魔部族項鍊 (quest 2880, Alliance, The Hinterlands, level 45):
    -- 5 necklaces, no binding. The repeatable 2881 after it is not counted.
    {
        collectionID = "troll_necklaces",
        num = 4,
        rulesVersion = 1,
        state = "enabled", -- GF-009-R owner 2026-12-05; classic data, Forever not checked
        title = "食人妖部族項鍊（聯盟）",
        candidateTradeable = true,
        chapters = {
            { questID = 2880, title = "交 5 條（辛特蘭）", list = { { itemID = 9259, need = 5, label = "部族項鍊" } } },
        },
        reserveWhenIdle = 5,
    },
}

-- Expand the data once: chapter.items = { { itemID, page, need } },
-- rule.items = { [itemID] = { chapter = i, page = p, need = n } }.
-- GF-009-Q: list chapters, own needs, doneItemID -> rule.watch = { [itemID] = true }.
-- An ItemID twice in one rule, a need below 1 or a bad doneItemID: error.
local function posInt(n) return type(n) == "number" and n > 0 and n == math.floor(n) end
local function expand(rule)
    rule.items, rule.order, rule.watch = {}, {}, {}
    local function add(ch, ci, id, need, page, label)
        assert(posInt(id) and posInt(need) and not rule.items[id], "item")
        local it = { itemID = id, page = page, need = need, chapter = ci, label = label }
        ch.items[#ch.items + 1] = it
        rule.items[id] = it
        rule.order[#rule.order + 1] = id
    end
    for ci, ch in ipairs(rule.chapters) do
        assert(type(ch) == "table" and posInt(ch.questID), "chapter")
        ch.items = {}
        if ch.list then
            assert(type(ch.list) == "table" and #ch.list > 0, "list")
            for _, e in ipairs(ch.list) do
                add(ch, ci, e.itemID, e.need or rule.perItemRequired or 1, nil, e.label)
            end
        else
            assert(type(ch.pages) == "table" and #ch.pages > 0, "pages")
            for _, page in ipairs(ch.pages) do
                add(ch, ci, rule.itemIDFor(page), rule.perItemRequired or 1, page,
                    rule.itemLabel and rule.itemLabel(page) or nil)
            end
        end
    end
    for _, ch in ipairs(rule.chapters) do
        if ch.doneItemID ~= nil then
            assert(posInt(ch.doneItemID) and not rule.items[ch.doneItemID], "doneItemID")
            rule.watch[ch.doneItemID] = true
        end
    end
end

-- Check the library: required fields, ItemIDs positive, no ItemID in two
-- usable rules (MVP: the second one is turned off, 附錄 A §4.2). Returns
-- the problems found (diagnostics only).
function Rules.validate(list)
    list = list or Rules.list
    local problems, owner, nums = {}, {}, {}
    for _, rule in ipairs(list) do
        local okRule = type(rule.collectionID) == "string" and type(rule.num) == "number"
            and type(rule.rulesVersion) == "number" and type(rule.chapters) == "table" and #rule.chapters > 0
        if okRule and nums[rule.num] then okRule = false end
        if okRule then
            local ok2 = pcall(expand, rule)
            okRule = ok2
        end
        if okRule then
            for id in pairs(rule.items) do
                if type(id) ~= "number" or id <= 0 or id ~= math.floor(id) then okRule = false end
            end
        end
        if not okRule then
            rule.usable = false
            problems[#problems + 1] = string.format("規則 %s 資料不完整，已停用", tostring(rule.collectionID))
        elseif rule.state == "disabled" then
            rule.usable = false
        else
            -- GF-009-Q: a doneItemID counts as the rule's too (one owner per ItemID).
            local clash
            for id in pairs(rule.items) do
                if owner[id] then clash = owner[id] end
            end
            for id in pairs(rule.watch) do
                if owner[id] then clash = owner[id] end
            end
            if clash then
                rule.usable = false
                problems[#problems + 1] = string.format("規則 %s 和 %s 有相同物品，已停用後者", clash, rule.collectionID)
            else
                rule.usable = true
                nums[rule.num] = rule
                for id in pairs(rule.items) do owner[id] = rule.collectionID end
                for id in pairs(rule.watch) do owner[id] = rule.collectionID end
            end
        end
    end
    Rules.problems = problems
    return problems
end

function Rules.byNum(n)
    for _, r in ipairs(Rules.list) do
        if r.usable and r.num == n then return r end
    end
    return nil
end

function Rules.byID(id)
    for _, r in ipairs(Rules.list) do
        if r.collectionID == id then return r end
    end
    return nil
end

-- Usable rules; experimental ones only when allowed.
function Rules.active(allowExperimental)
    local out = {}
    for _, r in ipairs(Rules.list) do
        if r.usable and (r.state == "enabled" or (r.state == "experimental" and allowExperimental)) then
            out[#out + 1] = r
        end
    end
    return out
end

function Rules.groupOf(rule) return "C" .. rule.num end
function Rules.numOfGroup(g)
    local n = type(g) == "string" and g:match("^C(%d+)$")
    return n and tonumber(n) or nil
end

Rules.validate()
