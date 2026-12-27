-- Probe (GF-PROBE: WORK-TALENT-PROBE, WORK-BANK-PROBE, GF-009-01).
-- /gftk probe records, in one go, which 16001 APIs and events this client
-- has, what the read-only ones return (types and field names only), whether
-- a bank or guild bank is open, and whether the Stranglethorn pages
-- (items 2725-2751) and quests 338-342 exist. /gftk probe bank adds a second
-- record while the bank or guild bank is open. The result is kept in
-- GreenFangToolkitDB.probe (GF Sync does not read it) and shown as copyable
-- text; the 同步與診斷 window has a short summary.
--
-- Safety: nothing runs in combat; no call changes state, spends money, sends
-- a request to the server or is restricted (no LoadConfig / CommitConfig /
-- SwitchTo* / ViewLoadout / NotifyInspect / QueryGuildBank* / PurchaseBankTab,
-- no trade or mail actions). Every call is wrapped in pcall.
-- Privacy: no character, account or guild names, no GUIDs, no item links or
-- import strings, no bag contents: only "exists", value types, field names,
-- counts and lengths. Item and quest names are kept only for the fixed
-- public game IDs below.
-- Evidence: GreenFang_Toolkit docs/research/GF-PROBE_api-evidence.md.

local _, ns = ...

local Probe = {}
ns.Probe = Probe

Probe.SCHEMA = 1
Probe.PAGE_ITEMS = { first = 2725, last = 2751 } -- 2724 + page 1..27 (classic data)
Probe.QUESTS = { 338, 339, 340, 341, 342 }
Probe.MAX_FIELDS = 40

-- Every name the probe checks for existence.
Probe.APIS = {
    -- talents and specialization
    "C_SpecializationInfo.GetSpecialization", "C_SpecializationInfo.GetSpecializationInfo",
    "C_SpecializationInfo.GetActiveSpecGroup", "C_SpecializationInfo.GetCombatConfigIDForSpecGroup",
    "C_SpecializationInfo.GetInspectSpecialization", "C_SpecializationInfo.GetTalentInfo",
    "C_SpecializationInfo.IsInitialized", "C_SpecializationInfo.CanPlayerUseTalentUI",
    "C_ClassTalents.GetActiveConfigID", "C_ClassTalents.InitializeViewLoadout", "C_ClassTalents.ViewLoadout",
    "C_ClassTalents.GetConfigIDsBySpecID", "C_ClassTalents.GetTraitTreeForSpec",
    "C_Traits.GetConfigInfo", "C_Traits.GetTreeNodes", "C_Traits.GetNodeInfo", "C_Traits.GetEntryInfo",
    "C_Traits.GetDefinitionInfo", "C_Traits.GetTreeInfo", "C_Traits.GetGroupDisplayInfoByTreeID",
    "C_Traits.GetGroupCurrencyInfo", "C_Traits.GetTreeCurrencyInfo", "C_Traits.GenerateImportString",
    "C_Traits.GenerateInspectImportString", "C_Traits.HasValidInspectData", "C_Traits.GetLoadoutSerializationVersion",
    "GetSpecializationInfoForSpecID", "GetNumSpecializations", "IsDualSpecUnlocked",
    "GetTalentInfo", "GetTalentTabInfo", "GetNumTalentTabs", "GetActiveTalentGroup", "GetUnspentTalentPoints",
    "LinkUtil.FormatLink", "LinkTypes.TalentBuild", "PlayerSpellsFrame_LoadUI", "PlayerSpellsUtil.OpenToClassTalentsTab",
    "PlayerSpellsUtil.InspectLoadout",
    -- GF-011-B 「天賦樹」: the ways into the game's own talent window
    "PlayerSpellsUtil.ToggleClassTalentFrame", "TogglePlayerSpellsFrame", "ToggleTalentFrame", "SetItemRef",
    "HideUIPanel",
    -- inspect
    "CanInspect", "NotifyInspect", "ClearInspectPlayer", "InspectUnit", "InspectFrame_Show",
    "C_PaperDollInfo.GetInspectItemLevel", "C_PaperDollInfo.GetInspectGuildInfo",
    -- bank and guild bank
    "C_Bank.CanViewBank", "C_Bank.CanUseBank", "C_Bank.FetchNumPurchasedBankTabs", "C_Bank.FetchPurchasedBankTabIDs",
    "C_Bank.FetchPurchasedBankTabData", "C_Bank.FetchViewableBankTypes", "C_Bank.AreAnyBankTypesViewable",
    "C_Bank.FetchDepositedMoney", "C_PlayerInteractionManager.IsInteractingWithNpcOfType",
    "GetNumBankSlots", "BankButtonIDToInvSlotID",
    "GetNumGuildBankTabs", "GetGuildBankTabInfo", "GetGuildBankItemInfo", "GetGuildBankItemLink",
    "GetCurrentGuildBankTab", "QueryGuildBankTab", "GetGuildBankMoney", "GetGuildBankWithdrawMoney",
    "CanWithdrawGuildBankMoney", "GetGuildBankTabPermissions", "GetNumGuildBankTransactions", "QueryGuildBankLog",
    "GuildBankFrame_LoadUI", "CanGuildBankRepair",
    -- GF-017: the guild bank gold log (Forever Blizzard_GuildBankUI money log)
    "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction", "MAX_GUILDBANK_TABS",
    -- bags and items
    "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemInfo", "C_Container.GetContainerItemID",
    "C_Container.GetContainerItemLink", "C_Container.GetContainerNumFreeSlots", "C_Container.GetBagName",
    "GetContainerItemInfo", "GetContainerNumSlots",
    "C_Item.GetItemInfo", "C_Item.GetItemInfoInstant", "C_Item.DoesItemExistByID", "C_Item.IsItemDataCachedByID",
    "C_Item.RequestLoadItemDataByID", "C_Item.GetItemNameByID", "C_Item.GetItemCount", "C_Item.IsBound",
    "GetItemInfo", "GetItemInfoInstant", "GetItemCount", "ItemLocation.CreateFromBagAndSlot",
    -- quests
    "C_QuestLog.GetQuestObjectives", "C_QuestLog.IsQuestFlaggedCompleted", "C_QuestLog.IsQuestFlaggedCompletedOnAccount",
    "C_QuestLog.GetQuestTagInfo", "C_QuestLog.GetSuggestedGroupSize", "C_QuestLog.GetInfo",
    "C_QuestLog.GetNumQuestLogEntries", "C_QuestLog.GetLogIndexForQuestID", "C_QuestLog.GetTitleForQuestID",
    "C_QuestLog.IsOnQuest", "C_QuestLog.IsComplete", "C_QuestLog.ReadyForTurnIn", "C_QuestLog.RequestLoadQuestByID",
    "C_QuestLog.GetQuestDifficultyLevel", "C_QuestLog.GetQuestType", "C_QuestLog.GetAllCompletedQuestIDs",
    "GetQuestLogTitle", "GetQuestTagInfo", "IsQuestFlaggedCompleted", "GetQuestsCompleted",
    -- mail and trade
    "C_Mail.CanCheckInbox", "C_Mail.HasInboxMoney", "C_Mail.IsCommandPending",
    "GetInboxNumItems", "GetInboxHeaderInfo", "GetInboxItem", "TakeInboxItem", "CheckInbox",
    "GetTradePlayerItemInfo", "GetTradeTargetItemInfo", "GetTradePlayerItemLink", "InitiateTrade",
    -- professions
    "C_TradeSkillUI.GetBaseProfessionInfo", "C_TradeSkillUI.GetChildProfessionInfo",
    "C_TradeSkillUI.GetProfessionInfoBySkillLineID", "C_TradeSkillUI.GetRecipeInfo", "C_TradeSkillUI.OpenTradeSkill",
    "C_TradeSkillUI.IsNPCCrafting", "C_TradeSkillUI.GetAllRecipeIDs", "GetProfessions", "GetProfessionInfo",
    "GetNumTradeSkills", "GetTradeSkillLine",
    -- GF-011-B 「製作」: the ways into the profession window
    "ProfessionsUtil.OpenProfessionFrameToRecipe", "C_TradeSkillUI.OpenRecipe", "OpenProfessionUIToSkillLine",
    "ProfessionsFrame_LoadUI", "C_TradeSkillUI.GetTradeSkillLineForRecipe", "C_TradeSkillUI.IsRecipeProfessionLearned",
    -- general
    "InCombatLockdown", "issecretvalue", "GetBuildInfo",
    -- GF-UI-K: the personnel file's race head (Icons.setPortrait)
    "UnitSex", "C_Texture.GetAtlasInfo", "C_CreatureInfo.GetRaceInfo",
    -- GF-UI-M: the character's own portrait (Icons.setUnitPortrait)
    "SetPortraitTexture", "UnitExists",
}

Probe.EVENTS = {
    "INSPECT_READY", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "TRAIT_CONFIG_UPDATED",
    "TRAIT_CONFIG_LIST_UPDATED", "TRAIT_TREE_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "CHARACTER_POINTS_CHANGED",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_TABS",
    "GUILDBANKLOG_UPDATE", "GUILDBANK_UPDATE_MONEY",
    "GUILDBANK_UPDATE_WITHDRAWMONEY", -- GF-017
    "BAG_UPDATE", "BAG_UPDATE_DELAYED", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED",
    "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "QUEST_ACCEPTED",
    "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "MAIL_SUCCESS",
    "TRADE_SHOW", "TRADE_CLOSED", "TRADE_ACCEPT_UPDATE", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
    "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED", -- GF-UI-M
}

-- Global frames whose existence / visibility is recorded.
Probe.FRAMES = {
    "BankFrame", "GuildBankFrame", "InspectFrame", "PlayerSpellsFrame", "ClassTalentFrame", "PlayerTalentFrame",
    "ProfessionsFrame", "TradeSkillFrame", "MailFrame", "TradeFrame", "GreenFangToolkit_MainWindow",
}

-- Enum.PlayerInteractionType (Forever docs): Banker 8, GuildBanker 10, MailInfo 17.
local BANKER, GUILD_BANKER = 8, 10

---------------------------------------------------------------------------
-- Pure helpers (offline tests)
---------------------------------------------------------------------------

local function isSecret(v)
    if type(issecretvalue) ~= "function" then return false end
    local ok, s = pcall(issecretvalue, v)
    return ok and s == true
end

function Probe.typeOf(v)
    if v ~= nil and isSecret(v) then return "secret" end
    return type(v)
end

-- Resolve "A.B.C" from the global table; nil when any part is missing.
function Probe.resolve(path)
    local v = _G
    for part in tostring(path):gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        local ok, nxt = pcall(function() return v[part] end)
        if not ok then return nil end
        v = nxt
    end
    return v
end

-- Sorted string keys of a table (at most MAX_FIELDS); a list gives "[n]".
function Probe.fields(t)
    if type(t) ~= "table" or isSecret(t) then return nil end
    local keys, n = {}, 0
    for k in pairs(t) do
        if type(k) == "string" then keys[#keys + 1] = k else n = n + 1 end
    end
    table.sort(keys)
    while #keys > Probe.MAX_FIELDS do table.remove(keys) end
    if #keys == 0 then
        if n == 0 then return "{}" end
        -- A list of tables: the first element's fields too.
        local first = t[1]
        local inner = (type(first) == "table" and not isSecret(first)) and Probe.fields(first) or nil
        return "[" .. n .. "]" .. (inner and not inner:find("^%[") and ("{" .. inner .. "}") or "")
    end
    local s = table.concat(keys, ",")
    if n > 0 then s = s .. ",[" .. n .. "]" end
    return s
end

local function count(t)
    if type(t) ~= "table" or isSecret(t) then return nil end
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
Probe.count = count

-- Short error text without file paths.
local function errText(e)
    local s, n = tostring(e), 1
    while n > 0 do s, n = s:gsub("^[^\n]-:%d+: ", "", 1) end
    if #s > 80 then s = s:sub(1, 80) end
    return s
end

-- Call a function by path; returns summary, results.
-- summary: "nil" (missing), "err:<msg>", or "ok:<type>,<type>" with {fields} of the first table.
function Probe.try(path, ...)
    local fn = Probe.resolve(path)
    if type(fn) ~= "function" then return "nil" end
    local res = { pcall(fn, ...) }
    if not res[1] then return "err:" .. errText(res[2]) end
    local n = table.maxn(res) - 1
    if n <= 0 then return "ok:-" end
    local types, fieldText = {}, nil
    for i = 2, math.min(n + 1, 16) do
        local v = res[i]
        types[#types + 1] = Probe.typeOf(v)
        if not fieldText and type(v) == "table" then fieldText = Probe.fields(v) end
    end
    local s = "ok:" .. table.concat(types, ",")
    if fieldText then s = s .. "{" .. fieldText .. "}" end
    return s, unpack(res, 2, n + 1)
end

local function plain(v)
    if v == nil or isSecret(v) then return nil end
    return v
end

---------------------------------------------------------------------------
-- Store
---------------------------------------------------------------------------

-- existing = true: only a store that is already there (the event counters
-- start after the first /gftk probe, so a plain login writes nothing).
function Probe.store(existing)
    local db = ns.db
    if type(db) ~= "table" then return nil end
    if type(db.probe) ~= "table" then
        if existing then return nil end
        db.probe = {}
    end
    local p = db.probe
    p.schema = Probe.SCHEMA
    if type(p.seen) ~= "table" then p.seen = {} end
    return p
end

---------------------------------------------------------------------------
-- Sections
---------------------------------------------------------------------------

local function apis()
    local have, missing = {}, {}
    for _, path in ipairs(Probe.APIS) do
        local t = Probe.typeOf(Probe.resolve(path))
        if t == "nil" then missing[#missing + 1] = path else have[#have + 1] = path .. "=" .. t end
    end
    return { total = #Probe.APIS, present = #have, missing = missing, have = have }
end

local probeFrame
local function events()
    probeFrame = probeFrame or CreateFrame("Frame")
    local missing, ok = {}, 0
    for _, e in ipairs(Probe.EVENTS) do
        local good = pcall(probeFrame.RegisterEvent, probeFrame, e)
        if good then
            ok = ok + 1
            pcall(probeFrame.UnregisterEvent, probeFrame, e)
        else
            missing[#missing + 1] = e
        end
    end
    return { total = #Probe.EVENTS, ok = ok, missing = missing }
end

local function frames()
    local out = {}
    for _, name in ipairs(Probe.FRAMES) do
        local f = _G[name]
        local s = "nil"
        if type(f) == "table" then
            local okShown, shown = pcall(function() return f:IsShown() end)
            s = (okShown and shown) and "shown" or "hidden"
        end
        out[#out + 1] = name .. "=" .. s
    end
    return out
end

local function talents()
    local c = {}
    local _, spec
    c.isInitialized = Probe.try("C_SpecializationInfo.IsInitialized")
    c.canUseTalentUI = Probe.try("C_SpecializationInfo.CanPlayerUseTalentUI")
    c.getSpecialization, spec = Probe.try("C_SpecializationInfo.GetSpecialization")
    spec = plain(spec)
    if type(spec) == "number" then
        c.getSpecializationInfo = Probe.try("C_SpecializationInfo.GetSpecializationInfo", spec)
    end
    local group, cfgCombat, cfgActive
    c.getActiveSpecGroup, group = Probe.try("C_SpecializationInfo.GetActiveSpecGroup")
    group = plain(group)
    if type(group) == "number" then
        c.getCombatConfigIDForSpecGroup, cfgCombat = Probe.try("C_SpecializationInfo.GetCombatConfigIDForSpecGroup", group)
    end
    c.getActiveConfigID, cfgActive = Probe.try("C_ClassTalents.GetActiveConfigID")
    c.isDualSpecUnlocked = Probe.try("IsDualSpecUnlocked")
    c.getNumSpecializations = Probe.try("GetNumSpecializations")
    local cfg = plain(cfgCombat) or plain(cfgActive)
    c.sameConfig = tostring(plain(cfgCombat) ~= nil and plain(cfgCombat) == plain(cfgActive))
    if type(cfg) == "number" then
        local info, tree
        c.getConfigInfo, info = Probe.try("C_Traits.GetConfigInfo", cfg)
        if type(info) == "table" and type(info.treeIDs) == "table" then
            c.treeCount = #info.treeIDs
            tree = plain(info.treeIDs[1])
        end
        if type(tree) == "number" then
            local nodes, groups
            c.getTreeInfo = Probe.try("C_Traits.GetTreeInfo", cfg, tree)
            c.getTreeNodes, nodes = Probe.try("C_Traits.GetTreeNodes", tree)
            c.getGroupDisplayInfoByTreeID, groups = Probe.try("C_Traits.GetGroupDisplayInfoByTreeID", tree)
            c.groupCount = count(groups)
            c.getTreeCurrencyInfo = Probe.try("C_Traits.GetTreeCurrencyInfo", cfg, tree, false)
            if type(nodes) == "table" then
                c.nodeCount = #nodes
                local ranked, visible = 0, 0
                local nodeFn = Probe.resolve("C_Traits.GetNodeInfo")
                for i = 1, math.min(#nodes, 600) do
                    local okN, ni = pcall(nodeFn, cfg, nodes[i])
                    if okN and type(ni) == "table" then
                        if (plain(ni.activeRank) or plain(ni.currentRank) or 0) > 0 then ranked = ranked + 1 end
                        if ni.isVisible then visible = visible + 1 end
                    end
                end
                c.nodesWithRank, c.nodesVisible = ranked, visible
                local node
                c.getNodeInfo, node = Probe.try("C_Traits.GetNodeInfo", cfg, nodes[1])
                local entryID = type(node) == "table" and type(node.entryIDs) == "table" and plain(node.entryIDs[1]) or nil
                if entryID then
                    local entry
                    c.getEntryInfo, entry = Probe.try("C_Traits.GetEntryInfo", cfg, entryID)
                    local def = type(entry) == "table" and plain(entry.definitionID) or nil
                    if def then c.getDefinitionInfo = Probe.try("C_Traits.GetDefinitionInfo", def) end
                end
            end
            if type(groups) == "table" and type(groups[1]) == "table" then
                local ids = {}
                for _, g in ipairs(groups) do if type(g) == "table" and plain(g.groupID) then ids[#ids + 1] = g.groupID end end
                if #ids > 0 then c.getGroupCurrencyInfo = Probe.try("C_Traits.GetGroupCurrencyInfo", cfg, ids) end
            end
        end
        local _, str = Probe.try("C_Traits.GenerateImportString", cfg)
        c.importStringLength = type(str) == "string" and #str or Probe.typeOf(str)
    end
    c.serializationVersion = tostring(plain((select(2, Probe.try("C_Traits.GetLoadoutSerializationVersion")))))
    c.linkTypeTalentBuild = tostring(plain(Probe.resolve("LinkTypes.TalentBuild")))
    c.hasValidInspectData = Probe.try("C_Traits.HasValidInspectData")
    -- GF-011: what the roster reads (points per tab, GF-011-C: Talents.assignTabs),
    -- and the chat functions the 「天賦連結」 action uses.
    if ns.Talents then
        local okT, line = pcall(ns.Talents.summaryLine)
        c.gf011 = okT and line or ("err:" .. errText(line))
    end
    c.chatInsertLink = Probe.typeOf((type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink) or _G.ChatEdit_InsertLink)
    c.chatOpenChat = Probe.typeOf((type(ChatFrameUtil) == "table" and ChatFrameUtil.OpenChat) or _G.ChatFrame_OpenChat)
    -- Classic-style API (expected missing on Forever): existence only, no call.
    return c
end

local function unitIsPlayer(unit)
    local okE, e = pcall(UnitExists, unit)
    local okP, p = pcall(UnitIsPlayer, unit)
    return okE and e and okP and p and true or false
end

local function inspect()
    local c = {}
    c.targetIsPlayer = tostring(unitIsPlayer("target"))
    if c.targetIsPlayer == "true" then
        c.canInspectTarget = Probe.try("CanInspect", "target")
    end
    return c
end

local function interacting(kind)
    local _, v = Probe.try("C_PlayerInteractionManager.IsInteractingWithNpcOfType", kind)
    return plain(v) == true
end

local function frameShown(name)
    local f = _G[name]
    if type(f) ~= "table" then return false end
    local ok, s = pcall(function() return f:IsShown() end)
    return ok and s and true or false
end

function Probe.bankOpen()
    return interacting(BANKER) or frameShown("BankFrame")
end
function Probe.guildBankOpen()
    return interacting(GUILD_BANKER) or frameShown("GuildBankFrame")
end

-- Slots and used slots of one container; field names of the first item.
local function container(bag)
    local _, slots = Probe.try("C_Container.GetContainerNumSlots", bag)
    slots = plain(slots)
    if type(slots) ~= "number" then return nil end
    local used, fieldText, boundKnown = 0, nil, 0
    local infoFn = Probe.resolve("C_Container.GetContainerItemInfo")
    for slot = 1, math.min(slots, 200) do
        if type(infoFn) == "function" then
            local ok, info = pcall(infoFn, bag, slot)
            if ok and type(info) == "table" then
                used = used + 1
                if info.isBound ~= nil then boundKnown = boundKnown + 1 end
                fieldText = fieldText or Probe.fields(info)
            end
        end
    end
    return { slots = slots, used = used, boundKnown = boundKnown, fields = fieldText }
end

local function bags(includeBank)
    local out = {}
    local list = { 0, 1, 2, 3, 4, 5 }
    if includeBank then
        list[#list + 1] = -1 -- old BANK_CONTAINER
        for b = 6, 23 do list[#list + 1] = b end -- CharacterBankTab_1..9, AccountBankTab_1..9
    end
    for _, b in ipairs(list) do
        local r = container(b)
        if r and (r.slots > 0 or b <= 5) then
            out[#out + 1] = string.format("%d:%d/%d%s", b, r.used, r.slots, r.used > 0 and ("b" .. r.boundKnown) or "")
            out.fields = out.fields or r.fields
        end
    end
    return out
end

local function bank(deep)
    local c = {}
    c.bankOpen = tostring(Probe.bankOpen())
    c.guildBankOpen = tostring(Probe.guildBankOpen())
    c.interactBanker = tostring(interacting(BANKER))
    c.interactGuildBanker = tostring(interacting(GUILD_BANKER))
    c.anyViewable = Probe.try("C_Bank.AreAnyBankTypesViewable")
    local _, types = Probe.try("C_Bank.FetchViewableBankTypes")
    c.viewableTypes = type(types) == "table" and table.concat((function()
        local t = {}
        for _, v in ipairs(types) do t[#t + 1] = tostring(plain(v)) end
        return t
    end)(), ",") or Probe.typeOf(types)
    for _, bt in ipairs({ 0, 1, 2 }) do
        c["canViewBank" .. bt] = Probe.try("C_Bank.CanViewBank", bt)
        local _, n = Probe.try("C_Bank.FetchNumPurchasedBankTabs", bt)
        c["purchasedTabs" .. bt] = tostring(plain(n))
        if deep then
            c["tabData" .. bt] = Probe.try("C_Bank.FetchPurchasedBankTabData", bt)
        end
    end
    c.numBankSlots = Probe.try("GetNumBankSlots")
    local open = Probe.bankOpen()
    local b = bags(open)
    c.bags = table.concat(b, " ")
    c.containerItemFields = b.fields
    -- Guild bank: read-only calls on the current tab, only while it is open.
    c.numGuildBankTabs = Probe.try("GetNumGuildBankTabs")
    if Probe.guildBankOpen() then
        local _, tab = Probe.try("GetCurrentGuildBankTab")
        tab = plain(tab)
        c.currentGuildBankTab = tostring(tab)
        if type(tab) == "number" then
            c.guildBankTabInfo = Probe.try("GetGuildBankTabInfo", tab)
            local used, firstItem = 0, nil
            local fn = Probe.resolve("GetGuildBankItemInfo")
            for slot = 1, 98 do
                if type(fn) == "function" then
                    local ok, tex = pcall(fn, tab, slot)
                    if ok and tex ~= nil then
                        used = used + 1
                        firstItem = firstItem or slot
                    end
                end
            end
            c.guildBankUsedSlots = used
            if firstItem then
                c.guildBankItemInfo = Probe.try("GetGuildBankItemInfo", tab, firstItem)
                local _, link = Probe.try("GetGuildBankItemLink", tab, firstItem)
                c.guildBankItemLink = Probe.typeOf(link)
            end
        end
        -- GF-045-A: every tab as it is on this client now: may I see it, how many
        -- slots have an item, how many of those have a link with an item ID. Counts
        -- only, no names; the probe asks the server for nothing.
        local _, nTabs = Probe.try("GetNumGuildBankTabs")
        nTabs = plain(nTabs)
        if type(nTabs) == "number" and nTabs > 0 then
            local infoFn, itemFn, linkFn = Probe.resolve("GetGuildBankTabInfo"), Probe.resolve("GetGuildBankItemInfo"),
                Probe.resolve("GetGuildBankItemLink")
            local out = {}
            for t = 1, math.min(nTabs, 8) do
                local view, items, links = "?", 0, 0
                if type(infoFn) == "function" then
                    local okInfo, _, _, viewable = pcall(infoFn, t)
                    if okInfo then view = tostring(plain(viewable)) end
                end
                for slot = 1, 98 do
                    local okItem, tex
                    if type(itemFn) == "function" then okItem, tex = pcall(itemFn, t, slot) end
                    if okItem and tex ~= nil then
                        items = items + 1
                        local okLink, link
                        if type(linkFn) == "function" then okLink, link = pcall(linkFn, t, slot) end
                        link = okLink and plain(link) or nil
                        if type(link) == "string" and link:find("item:%d") then links = links + 1 end
                    end
                end
                out[t] = string.format("%d:%s,%d,%d", t, view, items, links)
            end
            c.guildBankTabs = table.concat(out, " ")
        end
        c.toolkitGuildStock = ns.GuildStock and ns.GuildStock.lastVisit or "nil"
        c.guildBankMoney = Probe.try("GetGuildBankMoney")
        c.guildBankWithdrawMoney = Probe.try("GetGuildBankWithdrawMoney")
        c.canWithdrawGuildBankMoney = Probe.try("CanWithdrawGuildBankMoney")
        c.numGuildBankTransactions = Probe.try("GetNumGuildBankTransactions", tab or 1)
        -- GF-017: the gold log, read only (the money log tab asks the server for it;
        -- the probe never asks: what is there after that tab was opened, or after the
        -- toolkit's own request in GuildBank.lua). Types and counts only, no names.
        local _, nMoney = Probe.try("GetNumGuildBankMoneyTransactions")
        c.numGuildBankMoneyTransactions = Probe.typeOf(nMoney) .. ":" .. tostring(plain(nMoney))
        if type(plain(nMoney)) == "number" and plain(nMoney) > 0 then
            local summary, kind = Probe.try("GetGuildBankMoneyTransaction", 1)
            c.guildBankMoneyTransaction1 = summary
            kind = plain(kind)
            c.guildBankMoneyKind1 = (ns.GuildBank and type(kind) == "string" and ns.GuildBank.LETTER[kind]) and kind
                or Probe.typeOf(kind)
        end
        c.maxGuildBankTabs = tostring(plain(rawget(_G, "MAX_GUILDBANK_TABS")))
        c.toolkitGuildBank = ns.GuildBank and string.format("open=%s money=%s log=%s", tostring(ns.GuildBank.open),
            tostring(ns.GuildBank.lastMoney), tostring(ns.GuildBank.lastLog)) or "nil"
    end
    return c
end

-- GF-009-01: the Stranglethorn pages and quests.
local requested = {}
local function pageItem(id)
    local r = {}
    local _, exists = Probe.try("C_Item.DoesItemExistByID", id)
    local _, instant = Probe.try("C_Item.GetItemInfoInstant", id)
    if instant == nil then _, instant = Probe.try("GetItemInfoInstant", id) end
    r.exists = plain(exists) == true or plain(instant) ~= nil
    local _, cached = Probe.try("C_Item.IsItemDataCachedByID", id)
    r.cached = plain(cached)
    local getInfo = Probe.resolve("C_Item.GetItemInfo") or Probe.resolve("GetItemInfo")
    if type(getInfo) == "function" then
        local res = { pcall(getInfo, id) }
        if res[1] and res[2] ~= nil then
            r.name = plain(res[2])
            r.bindType = plain(res[15]) -- 14th return
            r.stack = plain(res[9])     -- 8th return: max stack
        end
    end
    if r.exists and r.name == nil and not requested[id] then
        requested[id] = true
        Probe.try("C_Item.RequestLoadItemDataByID", id)
    end
    -- Tradable: not bound (0) or bind on equip (2) / use (3); unknown without the data.
    if type(r.bindType) == "number" then
        r.trade = (r.bindType == 0 or r.bindType == 2 or r.bindType == 3) and "yes" or "no"
    else
        r.trade = "unknown"
    end
    return r
end

local function questInfo(id)
    local r = {}
    local _, title = Probe.try("C_QuestLog.GetTitleForQuestID", id)
    r.title = plain(title)
    if r.title == nil then Probe.try("C_QuestLog.RequestLoadQuestByID", id) end
    local _, done = Probe.try("C_QuestLog.IsQuestFlaggedCompleted", id)
    if done == nil then _, done = Probe.try("IsQuestFlaggedCompleted", id) end
    r.completed = plain(done)
    local _, on = Probe.try("C_QuestLog.IsOnQuest", id)
    r.onQuest = plain(on)
    local _, objectives = Probe.try("C_QuestLog.GetQuestObjectives", id)
    r.objectives = count(objectives)
    local _, size = Probe.try("C_QuestLog.GetSuggestedGroupSize", id)
    r.groupSize = plain(size)
    return r
end

local function stv()
    local pages, ok, tradable, cached = {}, 0, 0, 0
    for id = Probe.PAGE_ITEMS.first, Probe.PAGE_ITEMS.last do
        local r = pageItem(id)
        pages[id] = r
        if r.exists then ok = ok + 1 end
        if r.trade == "yes" then tradable = tradable + 1 end
        if r.name then cached = cached + 1 end
    end
    local quests = {}
    for _, id in ipairs(Probe.QUESTS) do quests[id] = questInfo(id) end
    return { pages = pages, quests = quests, pagesExist = ok, pagesTradable = tradable, pagesCached = cached }
end

-- Quest log: counts and field names only (titles are not kept).
local function questLog()
    local c = {}
    local _, shown, quests = Probe.try("C_QuestLog.GetNumQuestLogEntries")
    c.entries = tostring(plain(shown)) .. "/" .. tostring(plain(quests))
    local elite, group, tagged, objectives = 0, 0, 0, 0
    local n = type(plain(shown)) == "number" and math.min(shown, 60) or 0
    for i = 1, n do
        local _, info = Probe.try("C_QuestLog.GetInfo", i)
        if type(info) == "table" then
            c.infoFields = c.infoFields or Probe.fields(info)
            local qid = plain(info.questID)
            if not info.isHeader and type(qid) == "number" then
                if (plain(info.suggestedGroup) or 0) > 1 then group = group + 1 end
                local s, tag = Probe.try("C_QuestLog.GetQuestTagInfo", qid)
                if type(tag) == "table" then
                    tagged = tagged + 1
                    c.tagInfo = c.tagInfo or s
                    if tag.isElite then elite = elite + 1 end
                end
                local s2, obj = Probe.try("C_QuestLog.GetQuestObjectives", qid)
                if type(obj) == "table" and type(obj[1]) == "table" then
                    objectives = objectives + 1
                    c.objectiveFields = c.objectiveFields or Probe.fields(obj[1])
                elseif not c.objectivesCall then
                    c.objectivesCall = s2
                end
            end
        end
    end
    c.suggestedGroup, c.tagged, c.elite, c.withObjectives = group, tagged, elite, objectives
    return c
end

local function professions()
    local c = {}
    c.getProfessions = Probe.try("GetProfessions")
    c.baseProfessionInfo = Probe.try("C_TradeSkillUI.GetBaseProfessionInfo")
    c.isNPCCrafting = Probe.try("C_TradeSkillUI.IsNPCCrafting")
    c.tradeSkillOpen = tostring(frameShown("ProfessionsFrame") or frameShown("TradeSkillFrame"))
    c.toolkitShown = tostring(frameShown("GreenFangToolkit_MainWindow"))
    return c
end

local function mail()
    local c = {}
    c.canCheckInbox = Probe.try("C_Mail.CanCheckInbox")
    c.mailOpen = tostring(frameShown("MailFrame"))
    return c
end

---------------------------------------------------------------------------
-- Run
---------------------------------------------------------------------------

-- GF-UI-K: which race-head atlases the client has (Icons.setPortrait): the
-- character's sex (2 male, 3 female), the race files of 天裔精靈 (raceID 96,
-- 95; public game data) and yes / no for every atlas name tried.
local function portraits()
    local I = ns.Icons
    local out = { sex = tostring((ns.call(rawget(_G, "UnitSex"), "player"))) } -- GF-UI-M: nil, not an error
    -- GF-UI-M: the own portrait: does the API exist, what the page shows
    -- (unit = the own portrait, atlas = race head, class = class icon; nil =
    -- the page was not opened yet), how often the game asked for a redraw.
    out.unitPortrait = type(rawget(_G, "SetPortraitTexture")) == "function" and "yes" or "no"
    local Ch = ns.Character
    out.shown = Ch and tostring(Ch.portrait) or "nil"
    out.redraws = Ch and tostring(Ch.portraitRedraws or 0) or "0"
    -- GF-UI-M: the left bar's 職工檔案 icon (nil: the file icon).
    out.nav = tostring(I.navPortraitAtlas())
    -- GF-026-A A2: the faction and what the two faction entries really show.
    out.faction = tostring(I.faction())
    local shown = ns.Framework.navShown or {}
    out.navProfile, out.navDirectory = tostring(shown.profile), tostring(shown.directory)
    for _, id in ipairs(I.PORTRAIT_FEMALE_RACES) do out["race" .. id] = I.raceFile(id) or "nil" end
    for _, sex in ipairs({ I.SEX_MALE, I.SEX_FEMALE }) do
        for _, name in ipairs(I.portraitAtlases(sex)) do out[name] = I.atlasExists(name) and "yes" or "no" end
    end
    return out
end
Probe.portraits = portraits

-- GF-026-A A2 (owner 2026-12-05, LOG #711): one line on the probe page: the
-- character's faction, the pictures the left bar really shows, the theme.
Probe.FACTION_WORD = { Alliance = "聯盟", Horde = "部落" }
local function shortIcon(v)
    if type(v) ~= "string" or v == "" then return "未顯示" end
    return (v:gsub("^[Ii]nterface\\[Ii]cons\\", ""))
end
function Probe.iconLine()
    local f = ns.Icons.faction()
    local shown = ns.Framework.navShown or {}
    local s = string.format(ns.Themes.tr("陣營：%s｜職工檔案圖：%s｜職工名冊圖：%s"), f and (Probe.FACTION_WORD[f] .. "（" .. f .. "）") or "查不到",
        shortIcon(shown.profile), shortIcon(shown.directory))
    if ns.Themes then s = s .. "｜" .. ns.Themes.diagText() end
    return s
end

-- GF-002-K3: the WoW Forever dungeons' art and map IDs (AdventureData, from the
-- client's data tables of 1.60.1; docs/research/GF-002-K3_forever-dungeon-icons.md).
-- For each: does the client have the loading screen by file ID / by file name
-- (id = yes, - = no); the group finder activity's map ID and levels next to the
-- data's (activities 1978 - 1986, public game IDs); where I am now (instance
-- map ID and name, public game data). Read-only: SetTexture on a hidden texture
-- (let go at once), GetActivityInfoTable, GetInstanceInfo.
Probe.FOREVER_ACTIVITIES = { 1978, 1979, 1980, 1981, 1982, 1983, 1984, 1985, 1986 }
local function dungeonIcons()
    local G, Data = ns.GameIcons, ns.AdventureData
    local out, byMap = {}, {}
    for _, d in ipairs(Data.DUNGEONS) do
        if d.instance then byMap[d.instance] = d.id end
        if d.art or d.artPath then
            out[d.id] = string.format("id:%s path:%s map:%s", d.art and (G.has(d.art) and "yes" or "-") or "?",
                d.artPath and (G.has(d.artPath) and "yes" or "-") or "?", tostring(d.instance))
        end
    end
    local get = type(C_LFGList) == "table" and C_LFGList.GetActivityInfoTable
    if type(get) ~= "function" then
        out.activities = "no GetActivityInfoTable"
    else
        for _, id in ipairs(Probe.FOREVER_ACTIVITIES) do
            local ok, info = pcall(get, id)
            if ok and type(info) == "table" then
                local map = ns.num(info.mapID)
                out["act" .. id] = string.format("map %s (%s) %s-%s", tostring(map), map and byMap[map] or "not ours",
                    tostring(plain(info.minLevel)), tostring(plain(info.maxLevelSuggestion)))
                out.activityFields = out.activityFields or Probe.fields(info)
            else
                out["act" .. id] = ok and "nil" or "err"
            end
        end
    end
    if ns.call(IsInInstance) == true then
        local name, kind, _, _, _, _, _, map = ns.call(GetInstanceInfo)
        map = ns.num(map)
        out.here = string.format("%s %s %s (%s)", tostring(plain(name)), tostring(plain(kind)), tostring(map),
            map and byMap[map] or "not ours")
    else
        out.here = "not in an instance"
    end
    return out
end
Probe.dungeonIcons = dungeonIcons

local function header(kind)
    local res = { pcall(GetBuildInfo) }
    return {
        kind = kind, at = ns.now(), version = ns.VERSION,
        build = res[1] and tostring(plain(res[3])) or "?",
        gameVersion = res[1] and tostring(plain(res[2])) or "?",
        interface = res[1] and tostring(plain(res[5])) or tostring(ns.Data and ns.Data.interface and ns.Data.interface()),
    }
end

function Probe.inCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, v = pcall(InCombatLockdown)
    return ok and v == true
end

-- kind: "main" (everything) or "bank" (bank / guild bank and bags again).
function Probe.run(kind)
    kind = kind == "bank" and "bank" or "main"
    local p = Probe.store()
    if not p then return nil, "nodb" end
    if Probe.inCombat() then return nil, "combat" end
    local r = header(kind)
    local function section(name, fn, ...)
        local ok, v = pcall(fn, ...)
        r[name] = ok and v or { error = errText(v) }
    end
    if kind == "main" then
        section("apis", apis)
        section("events", events)
        section("talents", talents)
        section("inspect", inspect)
        section("stv", stv)
        section("questLog", questLog)
        section("professions", professions)
        section("mail", mail)
        section("portraits", portraits)
        section("dungeonIcons", dungeonIcons) -- GF-002-K3
    end
    section("bank", bank, kind == "bank")
    section("frames", frames)
    p[kind] = r
    return r
end

---------------------------------------------------------------------------
-- What the client sends meanwhile (counts only; no GUIDs).
---------------------------------------------------------------------------

local function bump(name)
    local p = Probe.store(true)
    if not p then return nil end
    local s = p.seen
    s[name] = (tonumber(s[name]) or 0) + 1
    s[name .. "At"] = ns.now()
    return s
end

function Probe.onEvent(event, arg1)
    if event == "INSPECT_READY" then
        local s = bump("INSPECT_READY")
        if not s then return end
        -- Right after INSPECT_READY the inspect data is valid: record what it gives.
        local unit
        for _, u in ipairs({ "target", "mouseover", "focus" }) do
            local ok, g = pcall(UnitGUID, u)
            if ok and g ~= nil and arg1 ~= nil and not isSecret(g) and not isSecret(arg1) and g == arg1 then unit = u; break end
        end
        local i = { at = ns.now(), unit = unit or "other" }
        i.hasValidInspectData = Probe.try("C_Traits.HasValidInspectData")
        if unit then
            local _, str = Probe.try("C_Traits.GenerateInspectImportString", unit)
            i.importStringLength = type(str) == "string" and #str or Probe.typeOf(str)
            i.inspectSpecialization = Probe.try("C_SpecializationInfo.GetInspectSpecialization", unit)
            i.inspectItemLevel = Probe.try("C_PaperDollInfo.GetInspectItemLevel", unit)
            i.activeSpecGroupInspect = Probe.try("C_SpecializationInfo.GetActiveSpecGroup", true)
        end
        s.inspect = i
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        local t = plain(arg1)
        if t == BANKER or t == GUILD_BANKER then bump("interaction" .. t) end
    elseif event == "TRADE_SKILL_SHOW" then
        bump(event)
        -- GF-PROBE (PM handoff §3 item 5): is the toolkit still shown after the profession window opens?
        local before = frameShown("GreenFangToolkit_MainWindow")
        ns.after(0.5, function()
            local p = Probe.store(true)
            if not p then return end
            p.seen.tradeSkill = {
                at = ns.now(), toolkitBefore = before, toolkitAfter = frameShown("GreenFangToolkit_MainWindow"),
                professionsFrame = frameShown("ProfessionsFrame"), tradeSkillFrame = frameShown("TradeSkillFrame"),
            }
        end)
    else
        bump(event)
    end
end

Probe.LISTEN = { "INSPECT_READY", "BANKFRAME_OPENED", "GUILDBANKFRAME_OPENED",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "TRADE_SKILL_SHOW" }
do
    local f = CreateFrame("Frame")
    Probe.listener = f
    for _, e in ipairs(Probe.LISTEN) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, ...) pcall(Probe.onEvent, event, ...) end)
end

---------------------------------------------------------------------------
-- Text (copy window and diag)
---------------------------------------------------------------------------

local function sortedPairs(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local i = 0
    return function() i = i + 1; local k = keys[i]; if k ~= nil then return k, t[k] end end
end

local function kv(t)
    local parts = {}
    for k, v in sortedPairs(t) do
        if type(v) ~= "table" then parts[#parts + 1] = k .. "=" .. tostring(v) end
    end
    return table.concat(parts, " ; ")
end

local function runText(r, out)
    out[#out + 1] = string.format("== %s %s | gftk %s | game %s build %s | ui %s",
        r.kind, ns.localTime and ns.localTime(r.at) or tostring(r.at), tostring(r.version), r.gameVersion, r.build, r.interface)
    if r.apis then
        out[#out + 1] = string.format("api %d/%d; missing: %s", r.apis.present or 0, r.apis.total or 0,
            table.concat(r.apis.missing or {}, ","))
        local nonFn = {}
        for _, h in ipairs(r.apis.have or {}) do if not h:find("=function$") then nonFn[#nonFn + 1] = h end end
        if #nonFn > 0 then out[#out + 1] = "api not function: " .. table.concat(nonFn, ",") end
    end
    if r.events then
        out[#out + 1] = string.format("events %d/%d; missing: %s", r.events.ok or 0, r.events.total or 0,
            table.concat(r.events.missing or {}, ","))
    end
    for _, name in ipairs({ "talents", "inspect", "questLog", "professions", "mail", "bank", "portraits", "dungeonIcons" }) do
        if type(r[name]) == "table" then out[#out + 1] = name .. ": " .. kv(r[name]) end
    end
    if r.stv then
        local s = r.stv
        out[#out + 1] = string.format("stv pages exist %d/27, cached %d, tradable %d", s.pagesExist or 0, s.pagesCached or 0, s.pagesTradable or 0)
        local items = {}
        for id, p in sortedPairs(s.pages or {}) do
            items[#items + 1] = string.format("%d:%s/%s/b%s/%s", id, p.exists and "y" or "n", p.name and "c" or "-",
                tostring(p.bindType), p.trade)
        end
        out[#out + 1] = "stv items: " .. table.concat(items, " ")
        local qs = {}
        for id, q in sortedPairs(s.quests or {}) do
            qs[#qs + 1] = string.format("%d:%s/done=%s/on=%s/obj=%s/grp=%s", id, q.title and ("「" .. q.title .. "」") or "-",
                tostring(q.completed), tostring(q.onQuest), tostring(q.objectives), tostring(q.groupSize))
        end
        out[#out + 1] = "stv quests: " .. table.concat(qs, " ")
        local first = s.pages and s.pages[Probe.PAGE_ITEMS.first]
        if first and first.name then out[#out + 1] = "stv first page name: " .. tostring(first.name) end
    end
    if r.frames then out[#out + 1] = "frames: " .. table.concat(r.frames, " ") end
end

function Probe.text()
    local p = ns.db and ns.db.probe
    if type(p) ~= "table" or (not p.main and not p.bank) then
        return "還沒有探測結果：打 /gftk probe"
    end
    local out = { "GFTK-PROBE schema " .. tostring(p.schema) }
    if p.main then runText(p.main, out) end
    if p.bank then runText(p.bank, out) end
    local s = p.seen or {}
    out[#out + 1] = "seen: " .. kv(s)
    if type(s.inspect) == "table" then out[#out + 1] = "seen inspect: " .. kv(s.inspect) end
    if type(s.tradeSkill) == "table" then out[#out + 1] = "seen tradeSkill: " .. kv(s.tradeSkill) end
    return table.concat(out, "\n")
end

-- One line for 同步與診斷.
function Probe.diagText()
    local p = ns.db and ns.db.probe
    if type(p) ~= "table" or (not p.main and not p.bank) then
        return "還沒有跑過。打 /gftk probe 記錄這台客戶端有哪些功能（開著銀行時再打 /gftk probe bank）。"
    end
    local parts = {}
    if p.main then
        local m = p.main
        parts[#parts + 1] = string.format("上次 %s", ns.localTime and ns.localTime(m.at) or tostring(m.at))
        if m.apis then parts[#parts + 1] = string.format("API %d／%d", m.apis.present or 0, m.apis.total or 0) end
        if m.events then parts[#parts + 1] = string.format("事件 %d／%d", m.events.ok or 0, m.events.total or 0) end
        if m.stv then parts[#parts + 1] = string.format("荊棘谷書頁 %d／27", m.stv.pagesExist or 0) end
    end
    parts[#parts + 1] = p.bank and string.format("銀行補記 %s", ns.localTime and ns.localTime(p.bank.at) or "") or "銀行還沒補記"
    local seen = p.seen or {}
    parts[#parts + 1] = string.format("觀察 %d 次", tonumber(seen.INSPECT_READY) or 0)
    parts[#parts + 1] = "/gftk probe copy 開啟可複製的全文"
    return table.concat(parts, "｜")
end

---------------------------------------------------------------------------
-- Copy window
---------------------------------------------------------------------------

Probe.WINDOW_NAME = "GreenFangToolkit_ProbeWindow"
local window, edit

-- GF-001-D15: text (optional) replaces the probe report (/gftk probe share).
function Probe.showCopy(text)
    if not window then
        local f = ns.popupWindow(Probe.WINDOW_NAME, 760, 520)
        f:SetPoint("CENTER", 0, 10)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetClampedToScreen(true)
        if f.TitleText then f.TitleText:SetText(ns.Themes.name() .. "｜探測結果") end
        local tip = f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        tip:SetPoint("TOPLEFT", 20, -37)
        tip:SetJustifyH("LEFT")
        tip:SetText("按 Ctrl+A 全選、Ctrl+C 複製，整段貼給 claude-pm。")
        local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -64)
        scroll:SetPoint("BOTTOMRIGHT", -37, 20)
        edit = CreateFrame("EditBox", nil, scroll)
        if edit.SetMultiLine then edit:SetMultiLine(true) end
        edit:SetAutoFocus(false)
        edit:SetFontObject(ns.LABEL_FONT)
        edit:SetWidth(690)
        edit:SetHeight(420)
        if edit.SetMaxLetters then edit:SetMaxLetters(0) end
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        scroll:SetScrollChild(edit)
        window = f
    end
    text = type(text) == "string" and text or Probe.text()
    edit:SetText(text)
    local lines = 1
    for _ in text:gmatch("\n") do lines = lines + 1 end
    edit:SetHeight(math.max(420, lines * 40))
    window:Show()
    edit:SetFocus()
    if edit.HighlightText then edit:HighlightText() end
    return window
end
function Probe.copyText() return edit and edit:GetText() or nil end

---------------------------------------------------------------------------
-- /gftk probe [bank|copy]
---------------------------------------------------------------------------

function Probe.command(rest)
    local sub = ns.str(rest):lower():match("^(%S*)") or ""
    if sub == "copy" then Probe.showCopy(); return true end
    local kind = sub == "bank" and "bank" or "main"
    if kind == "bank" and not (Probe.bankOpen() or Probe.guildBankOpen()) then
        ns.say("探測：現在沒有開著銀行或公會銀行；照樣記一次，請開著銀行再打一次 /gftk probe bank。")
    end
    local r, why = Probe.run(kind)
    if not r then
        ns.say(why == "combat" and "探測：戰鬥中不能跑，脫離戰鬥再打一次。" or "探測：存檔還沒載入，等一下再打。")
        return false
    end
    ns.say("探測完成：" .. Probe.diagText())
    Probe.showCopy()
    return true
end

---------------------------------------------------------------------------
-- GF-008-F: /gftk probe sleepingbag prints, for each quest of the sleeping-bag
-- chain (SleepingBagData route.questChain), whether this character has it done
-- or in the quest log, and the step the guide works out from that. Read only;
-- nothing saved. (The IDs come from public guides: this checks them on Forever.)
---------------------------------------------------------------------------

function Probe.sleepingBagLines()
    local SB = ns.SleepingBag
    local route = SB and SB.route and SB.route()
    if not (route and type(route.questChain) == "table") then return { "睡袋：你的陣營沒有任務編號資料" } end
    local q = rawget(_G, "C_QuestLog")
    local function call(name, id)
        if type(q) ~= "table" or type(q[name]) ~= "function" then return "（沒有此功能）" end
        local ok, v = pcall(q[name], id)
        if not ok then return "（出錯）" end
        return tostring(v)
    end
    local out = {}
    for i, id in ipairs(route.questChain) do
        out[#out + 1] = string.format("睡袋任務 %d：%d｜已完成 %s｜在任務記錄 %s", i, id,
            call("IsQuestFlaggedCompleted", id), call("IsOnQuest", id))
    end
    local hint = SB.hint and SB.hint()
    if hint then out[#out + 1] = hint end
    return out
end

local probeCommand = Probe.command
function Probe.command(rest)
    local sub = ns.str(rest):lower():match("^(%S*)") or ""
    if sub == "sleepingbag" then
        for _, line in ipairs(Probe.sleepingBagLines()) do ns.say(line) end
        return true
    end
    return probeCommand(rest)
end

---------------------------------------------------------------------------
-- GF-006-E: /gftk probe auction (typed with the auction house open): did the
-- events come, which auction house window is there (its name only), is the
-- 「掃描行情」 button shown and on the screen, which scan functions this
-- client has, the last scan. Chat and the copy window; read only, not saved.
---------------------------------------------------------------------------

Probe.AH_FUNCS = { "ReplicateItems", "GetNumReplicateItems", "GetReplicateItemInfo",
    "SendBrowseQuery", "GetBrowseResults", "SendSearchQuery", "MakeItemKey" }
-- Other auction AddOns (their folder names): only whether they are loaded.
Probe.AH_ADDONS = { "Auctionator", "Auc-Advanced", "TradeSkillMaster", "aux-addon" }

local function addonLoaded(name)
    local f = (type(C_AddOns) == "table" and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, name)
    return ok and v and true or false
end

function Probe.auctionLines()
    local P = ns.Prices
    local ah = P.ah or {}
    local out = { "拍賣場探測（/gftk probe auction）｜版本 " .. tostring(ns.VERSION) }
    local missing = {}
    for _, e in ipairs(ns.missingEvents or {}) do missing[e] = true end
    local ev = {}
    for _, e in ipairs(P.AH_EVENTS) do
        ev[#ev + 1] = missing[e] and (e .. " 這台客戶端沒有")
            or string.format("%s 收到 %d 次", e, (ah.heard or {})[e] or 0)
    end
    out[#out + 1] = "事件：" .. table.concat(ev, "｜")
    local state = ns.guildState()
    local gs = state == "guild" and "在公會裡" or state == "loading" and "公會資料載入中" or "不在公會"
    local blocked = (ah.blocked or 0) > 0 and string.format("｜開啟被擋下 %d 次（%s）", ah.blocked,
        ah.blockedState == "loading" and "公會資料載入中" or "沒有公會") or ""
    out[#out + 1] = "公會狀態：" .. gs .. blocked .. (ah.waiting and "｜正在等公會資料" or "")
    local since = ah.lastShowAt and ("，上次開啟是 " .. math.max(0, ns.now() - ah.lastShowAt) .. " 秒前") or ""
    out[#out + 1] = "工具箱認為拍賣場：" .. (ah.open and "開著" or "關著")
        .. (ah.recovered and "（沒收到事件，是看視窗判斷的）" or "") .. since
    local frames = {}
    for _, name in ipairs(P.AH_FRAMES) do
        local f = rawget(_G, name)
        local shown = type(f) == "table" and type(f.IsShown) == "function" and f:IsShown()
        frames[#frames + 1] = name .. (type(f) ~= "table" and " 沒有" or shown and " 顯示中" or " 有但沒顯示")
    end
    local _, using = P.auctionFrame()
    out[#out + 1] = "拍賣場視窗：" .. table.concat(frames, "｜") .. "｜使用：" .. (using or "找不到，按鈕放螢幕上方中間")
    local U = ns.OrdersUI
    local b = U and U.scanButtonInfo and U.scanButtonInfo() or { exists = false }
    if not b.exists then
        out[#out + 1] = "掃描行情按鈕：還沒建立（這次登入工具箱還沒收到拍賣場開啟）"
    else
        local pos = b.rect and string.format("左 %d、右 %d、上 %d、下 %d（畫面 %d x %d）", b.rect.l, b.rect.r, b.rect.t, b.rect.b, b.rect.w, b.rect.h)
            or "座標看不出來"
        local inside = b.onScreen == true and "是" or b.onScreen == false and "否" or "看不出來"
        out[#out + 1] = string.format("掃描行情按鈕：%s｜位置：%s%s｜在畫面內：%s｜%s",
            b.shown and "顯示中" or "沒顯示", (U.SCAN_WHERE or {})[b.where] or "未定",
            b.anchor and ("（" .. b.anchor .. "）") or "", inside, pos)
    end
    local A = rawget(_G, "C_AuctionHouse")
    local fns = {}
    for _, name in ipairs(Probe.AH_FUNCS) do
        fns[#fns + 1] = name .. (type(A) == "table" and type(A[name]) == "function" and " 有" or " 沒有")
    end
    local how = P.canReplicate() and "整個拍賣場" or (P.canBrowse() and "分類瀏覽" or "不能掃描")
    out[#out + 1] = "掃描功能：" .. how .. "｜" .. table.concat(fns, "、")
    local s = P.scanState()
    local now = s.state == "running" and ("掃描中" .. (s.total and s.total > 0 and (" " .. math.floor((s.done or 0) * 100 / s.total) .. "%") or ""))
        or s.state == "done" and "這次登入掃完了" or s.state == "stopped" and ("中斷了（" .. (({ user = "按了停止", closed = "拍賣場關了", combat = "進入戰鬥" })[s.stopReason] or "其他原因") .. "）")
        or s.state == "unsupported" and "這台客戶端不能掃" or "沒在掃"
    local last = P.db().scan.last
    local lastText = last and string.format("%s，%s，%d 種物品，%s 秒", ns.localTime(last.at),
        last.how == "replicate" and "整個拍賣場" or "分類瀏覽", last.items or 0, tostring(last.seconds or "?")) or "還沒有掃描"
    out[#out + 1] = "目前：" .. now .. "｜上次掃描：" .. lastText
        .. (s.lastError and ("｜上次沒掃成：" .. (s.lastError == "unknown-kind" and "看不出是哪一種拍賣場" or tostring(s.lastError))) or "")
    local others = {}
    for _, name in ipairs(Probe.AH_ADDONS) do
        local on = addonLoaded(name)
        if on then others[#others + 1] = name end
    end
    out[#out + 1] = "其他拍賣插件：" .. (#others > 0 and table.concat(others, "、") or "沒有偵測到")
    if not ah.open then out[#out + 1] = "提醒：請在拍賣場開著時打 /gftk probe auction。" end
    return out
end

local probeCommand2 = Probe.command
function Probe.command(rest)
    local sub = ns.str(rest):lower():match("^(%S*)") or ""
    if sub == "auction" then
        local lines = Probe.auctionLines()
        for _, line in ipairs(lines) do ns.say(line) end
        Probe.showCopy(table.concat(lines, "\n"))
        return true
    end
    return probeCommand2(rest)
end

---------------------------------------------------------------------------
-- GF-007-A 野外營地: what this client tells an AddOn about a camp. Read when
-- 同步與診斷 opens (and on 更新), never on a timer, never in combat; no
-- event is listened to (the camp events are only checked for existence with
-- the same register-then-unregister as the main probe). Everything is read
-- only: auras, spell names and cooldowns, vignettes and area POIs of the
-- current map, whether the own position can be read (the coordinates are not
-- kept), rest state. The spell IDs come from public guides (Warcraft Tavern
-- camping guide, read 2026-11-30); a screenshot beside a camp confirms them.
-- Evidence: research note GF-007-A.md.
---------------------------------------------------------------------------

-- Auras the guides name (label: a plain name until the game gives its own).
Probe.CAMP_AURAS = {
    { id = 1283391, label = "營火在附近" },   -- Campfire Nearby
    { id = 1229739, label = "歡迎營火" },     -- Welcoming Campfire (CampWise checked it in the client; guides said 1289723)
    { id = 1229741, label = "營地效果" },     -- Camp Benefits (the buffs together)
    { id = 1229451, label = "加強休息冷卻" }, -- Boosted Rest: a debuff, the tent's lockout (ID not checked by CampWise)
    { id = 429959, label = "睡袋休息" },      -- Well-Rested (Cozy Sleeping Bag)
}
-- Spells that build a campfire or a camp object: name and cooldown only.
Probe.CAMP_SPELLS = {
    { id = 1229737, label = "基本營火" }, { id = 1283400, label = "熟練營火" }, { id = 1291341, label = "專家營火" },
    { id = 1229432, label = "營帳" }, { id = 1230564, label = "法力之泉" }, { id = 1230171, label = "磨刀輪" },
    { id = 1229517, label = "營地椅" }, { id = 1263425, label = "陣營旗幟" },
}
Probe.CAMP_APIS = {
    "C_UnitAuras.GetPlayerAuraBySpellID", "C_UnitAuras.GetAuraDataByIndex", "C_UnitAuras.GetBuffDataByIndex",
    "C_UnitAuras.GetUnitAuras", "C_Spell.GetSpellInfo", "C_Spell.GetSpellName", "C_Spell.GetSpellCooldown",
    "C_VignetteInfo.GetVignettes", "C_VignetteInfo.GetVignetteInfo", "C_VignetteInfo.GetVignettePosition",
    "C_AreaPoiInfo.GetAreaPOIForMap", "C_AreaPoiInfo.GetAreaPOIInfo", "C_Map.GetBestMapForUnit",
    "C_Map.GetPlayerMapPosition", "IsResting", "GetXPExhaustion", "GetRestState", "UnitXPMax", "GetTime",
    "UnitAura", "UnitBuff",
}
Probe.CAMP_EVENTS = { "UNIT_AURA", "PLAYER_UPDATE_RESTING", "UPDATE_EXHAUSTION", "VIGNETTES_UPDATED",
    "VIGNETTE_MINIMAP_UPDATED", "AREA_POIS_UPDATED", "SPELL_UPDATE_COOLDOWN", "UNIT_SPELLCAST_SUCCEEDED" }
Probe.CAMP_MAX = { buffs = 40, vignettes = 15, pois = 8, globals = 12 }

do -- /gftk probe checks these names too
    local have = {}
    for _, a in ipairs(Probe.APIS) do have[a] = true end
    for _, a in ipairs(Probe.CAMP_APIS) do if not have[a] then Probe.APIS[#Probe.APIS + 1] = a end end
end

local function clock()
    local f = rawget(_G, "GetTime")
    if type(f) == "function" then
        local ok, v = pcall(f)
        if ok and type(plain(v)) == "number" then return v end
    end
    return nil
end

-- true, results... / false, "nil" (missing) or "err".
local function call(path, ...)
    local fn = Probe.resolve(path)
    if type(fn) ~= "function" then return false, "nil" end
    local res = { pcall(fn, ...) }
    if not res[1] then return false, "err" end
    return true, unpack(res, 2, table.maxn(res))
end

-- One aura -> { name, id, stacks, duration, left } (nil fields when secret or missing).
local function auraShape(a, now)
    if type(a) ~= "table" or isSecret(a) then return nil end
    local r = { name = plain(a.name), id = plain(a.spellId), stacks = plain(a.applications) }
    local dur, exp = plain(a.duration), plain(a.expirationTime)
    r.duration = type(dur) == "number" and dur or nil
    if type(exp) == "number" and exp > 0 and now then r.left = math.max(0, exp - now)
    elseif r.duration == 0 then r.left = 0 end
    return r
end
Probe.auraShape = auraShape

-- Names in _G that look like a camp API (not Campaign); once per session.
local campGlobals
local function globals()
    if campGlobals then return campGlobals end
    local found = {}
    local ok = pcall(function()
        for k, v in pairs(_G) do
            if type(k) == "string" then
                local l = k:lower()
                if (l:find("camp", 1, true) and not l:find("campaign", 1, true))
                    or (k:match("^C_") and l:find("rest", 1, true) and not l:find("restrict", 1, true)) then
                    found[#found + 1] = k .. "=" .. type(v)
                    if #found >= 40 then break end
                end
            end
        end
    end)
    table.sort(found)
    while #found > Probe.CAMP_MAX.globals do table.remove(found) end
    campGlobals = ok and found or { "err" }
    return campGlobals
end
function Probe.resetCampGlobals() campGlobals = nil end

-- nil, "combat" in combat; otherwise the result, also kept in db.probe.camp.
function Probe.camp()
    if Probe.inCombat() then return nil, "combat" end
    local now = clock()
    local r = { at = ns.now() }
    -- What the client has.
    local missing = {}
    for _, path in ipairs(Probe.CAMP_APIS) do
        if Probe.resolve(path) == nil then missing[#missing + 1] = path end
    end
    r.missingApis = missing
    probeFrame = probeFrame or CreateFrame("Frame")
    local missingEv = {}
    for _, e in ipairs(Probe.CAMP_EVENTS) do
        if pcall(probeFrame.RegisterEvent, probeFrame, e) then pcall(probeFrame.UnregisterEvent, probeFrame, e)
        else missingEv[#missingEv + 1] = e end
    end
    r.missingEvents = missingEv
    -- The guides' camp auras on me.
    r.auras = {}
    local byID = Probe.resolve("C_UnitAuras.GetPlayerAuraBySpellID")
    for _, a in ipairs(Probe.CAMP_AURAS) do
        local e = { id = a.id, label = a.label }
        local okN, name = call("C_Spell.GetSpellName", a.id)
        e.spellName = okN and plain(name) or nil
        if type(byID) ~= "function" then e.state = "nofn"
        else
            local ok, aura = pcall(byID, a.id)
            if not ok then e.state = "err"
            elseif aura == nil then e.state = "no"
            elseif isSecret(aura) then e.state = "secret"
            else
                e.state = "yes"
                e.aura = auraShape(aura, now)
                e.fields = Probe.fields(aura)
            end
        end
        r.auras[#r.auras + 1] = e
    end
    -- Every buff on me (IDs and names find the camp buffs the guides missed).
    local byIndex = Probe.resolve("C_UnitAuras.GetBuffDataByIndex") or Probe.resolve("C_UnitAuras.GetAuraDataByIndex")
    if type(byIndex) ~= "function" then r.buffs = "nofn"
    else
        local list = {}
        for i = 1, Probe.CAMP_MAX.buffs do
            local ok, aura = pcall(byIndex, "player", i, "HELPFUL")
            if not ok then list.err = true; break end
            if aura == nil then break end
            list[#list + 1] = auraShape(aura, now) or { secret = true }
            if not list.fields then list.fields = Probe.fields(aura) end
        end
        r.buffs = list
    end
    -- Camp spells: does the client know the ID, its name, its cooldown left.
    r.spells = {}
    for _, s in ipairs(Probe.CAMP_SPELLS) do
        local e = { id = s.id, label = s.label }
        local okN, name = call("C_Spell.GetSpellName", s.id)
        if okN then e.state = plain(name) and "yes" or "no" else e.state = name end -- "nil" / "err"
        e.name = okN and plain(name) or nil
        if e.state == "yes" then
            local okC, cd = call("C_Spell.GetSpellCooldown", s.id)
            if okC and isSecret(cd) then e.cdLeft = "secret"
            elseif okC and type(cd) == "table" then
                local start, dur = plain(cd.startTime), plain(cd.duration)
                if type(start) == "number" and type(dur) == "number" then
                    e.cdLeft = (dur > 0 and now) and math.max(0, start + dur - now) or 0
                end
            end
        end
        r.spells[#r.spells + 1] = e
    end
    -- Where I am: the map, and whether the position can be read (no coordinates kept).
    local okM, mapID = call("C_Map.GetBestMapForUnit", "player")
    mapID = okM and plain(mapID) or nil
    r.mapID = mapID
    if type(mapID) == "number" then
        local okP, pos = call("C_Map.GetPlayerMapPosition", mapID, "player")
        if okP then r.position = (pos ~= nil and not isSecret(pos)) and "yes" or "no" else r.position = pos end
    end
    -- Vignettes (the minimap's special marks): is a campfire one of them?
    local okV, guids = call("C_VignetteInfo.GetVignettes")
    if not okV then r.vignettes = guids -- "nil" / "err"
    elseif type(guids) ~= "table" or isSecret(guids) then r.vignettes = "none"
    else
        local v = { n = #guids }
        for i = 1, math.min(#guids, Probe.CAMP_MAX.vignettes) do
            local okI, info = call("C_VignetteInfo.GetVignetteInfo", guids[i])
            if okI and type(info) == "table" and not isSecret(info) then
                local e = { name = plain(info.name), id = plain(info.vignetteID), type = plain(info.type),
                    atlas = plain(info.atlasName), minimap = plain(info.onMinimap), worldMap = plain(info.onWorldMap) }
                if type(mapID) == "number" then
                    local okP, pos = call("C_VignetteInfo.GetVignettePosition", guids[i], mapID)
                    e.pos = okP and pos ~= nil
                end
                v[#v + 1] = e
                v.fields = v.fields or Probe.fields(info)
            end
        end
        r.vignettes = v
    end
    -- Area POIs on this map (names only).
    if type(mapID) == "number" then
        local okA, ids = call("C_AreaPoiInfo.GetAreaPOIForMap", mapID)
        if not okA then r.pois = ids
        elseif type(ids) ~= "table" or isSecret(ids) then r.pois = "none"
        else
            local p = { n = #ids }
            for i = 1, math.min(#ids, Probe.CAMP_MAX.pois) do
                local okI, info = call("C_AreaPoiInfo.GetAreaPOIInfo", mapID, ids[i])
                if okI and type(info) == "table" and not isSecret(info) then p[#p + 1] = plain(info.name) or "?" end
            end
            r.pois = p
        end
    end
    -- Rest: in a rest area, rested XP and its share of the level.
    local okR, resting = call("IsResting")
    r.resting = okR and plain(resting) or nil
    local okX, xp = call("GetXPExhaustion")
    r.restXP = okX and plain(xp) or nil
    local okU, max = call("UnitXPMax", "player")
    max = okU and plain(max) or nil
    if type(r.restXP) == "number" and type(max) == "number" and max > 0 then
        r.restPct = math.floor(r.restXP * 1000 / max + 0.5) / 10
    end
    local okS, _, stateName = call("GetRestState")
    r.restState = okS and plain(stateName) or nil
    r.globals = globals()
    local p = Probe.store()
    if p then p.camp = r end
    return r
end

local function mmss(sec)
    if type(sec) ~= "number" then return "?" end
    sec = math.floor(sec + 0.5)
    if sec >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor((sec % 3600) / 60), sec % 60)
    end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
Probe.mmss = mmss

local function yesNo(v) return v == true and "是" or v == false and "否" or "不明" end

-- Plain-language lines for 同步與診斷 (and the copy text).
function Probe.campLines(r)
    local out = {}
    local function nofn(what) return "這個用戶端沒有" .. what end
    -- Auras.
    local parts = {}
    for _, e in ipairs(r.auras or {}) do
        if e.state == "nofn" then parts = { nofn("查增益的功能") }; break end
        local s
        if e.state == "yes" then
            local a = e.aura or {}
            s = "有" .. ((a.left and a.left > 0) and ("，剩 " .. mmss(a.left)) or (a.duration == 0 and "，不會到期" or ""))
                .. ((a.duration and a.duration > 0) and ("／共 " .. mmss(a.duration)) or "")
        elseif e.state == "no" then s = "沒有"
        elseif e.state == "secret" then s = "有但遊戲不給看"
        else s = "讀取出錯" end
        parts[#parts + 1] = string.format("%s%s #%d：%s", e.label,
            e.spellName and ("「" .. e.spellName .. "」") or "", e.id, s)
    end
    out[#out + 1] = "營地增益：" .. table.concat(parts, "｜")
    -- Every buff.
    if r.buffs == "nofn" then
        out[#out + 1] = "身上的增益：" .. nofn("逐一讀增益的功能")
    elseif type(r.buffs) == "table" then
        local b = {}
        for _, a in ipairs(r.buffs) do
            if a.secret then b[#b + 1] = "（遊戲不給看）"
            else
                b[#b + 1] = string.format("%s #%s %s", tostring(a.name or "?"), tostring(a.id or "?"),
                    (a.left and a.left > 0) and ("剩 " .. mmss(a.left)) or "不到期")
            end
        end
        out[#out + 1] = string.format("身上的增益 %d 個%s：%s", #r.buffs, r.buffs.err and "（讀到一半出錯）" or "",
            #b > 0 and table.concat(b, "、") or "沒有")
    end
    -- Spells.
    local sp = {}
    for _, s in ipairs(r.spells or {}) do
        if s.state == "nil" then sp = { nofn("查法術名稱的功能") }; break end
        local t = s.label .. " #" .. s.id .. "："
        if s.state == "yes" then
            t = t .. "「" .. s.name .. "」" .. (s.cdLeft == "secret" and "，冷卻遊戲不給看"
                or type(s.cdLeft) == "number" and (s.cdLeft > 0 and ("，冷卻剩 " .. mmss(s.cdLeft)) or "，沒在冷卻") or "")
        elseif s.state == "no" then t = t .. "這個用戶端查不到"
        else t = t .. "讀取出錯" end
        sp[#sp + 1] = t
    end
    out[#out + 1] = "營地法術：" .. table.concat(sp, "｜")
    -- Map marks.
    local v, vt = r.vignettes, nil
    if v == "nil" then vt = nofn("小地圖特殊標記的功能")
    elseif v == "err" then vt = "讀取出錯"
    elseif v == "none" then vt = "沒有"
    elseif type(v) == "table" then
        local items = {}
        for _, e in ipairs(v) do
            items[#items + 1] = string.format("%s（#%s，類型 %s，小地圖 %s，世界地圖 %s，%s）", tostring(e.name or "?"),
                tostring(e.id or "?"), tostring(e.type or "?"), yesNo(e.minimap), yesNo(e.worldMap),
                e.pos == true and "有座標" or e.pos == false and "沒座標" or "座標不明")
        end
        vt = string.format("%d 個%s", v.n or 0, #items > 0 and ("：" .. table.concat(items, "、")) or "")
    else vt = "不明" end
    local pt
    if r.pois == nil then pt = "不明（不知道在哪張地圖）"
    elseif r.pois == "nil" then pt = nofn("區域標記的功能")
    elseif r.pois == "err" then pt = "讀取出錯"
    elseif r.pois == "none" then pt = "沒有"
    else pt = string.format("%d 個%s", r.pois.n or 0, #r.pois > 0 and ("：" .. table.concat(r.pois, "、")) or "") end
    out[#out + 1] = "小地圖特殊標記：" .. vt .. "｜區域標記：" .. pt
    -- Position and rest.
    local pos
    if r.mapID then
        pos = string.format("地圖 %s，自己的座標%s", tostring(r.mapID),
            r.position == "yes" and "讀得到" or r.position == "no" and "讀不到" or "讀取出錯")
    else
        pos = Probe.resolve("C_Map.GetBestMapForUnit") and "不知道在哪張地圖" or nofn("查目前地圖的功能")
    end
    out[#out + 1] = string.format("位置：%s｜在休息區：%s｜休息經驗：%s%s%s", pos, yesNo(r.resting),
        type(r.restXP) == "number" and tostring(r.restXP) or "沒有",
        r.restPct and ("（本級的 " .. r.restPct .. "%）") or "",
        r.restState and ("｜休息狀態「" .. r.restState .. "」") or "")
    -- Client.
    local miss = {}
    if #(r.missingApis or {}) > 0 then miss[#miss + 1] = "缺功能 " .. table.concat(r.missingApis, "、") end
    if #(r.missingEvents or {}) > 0 then miss[#miss + 1] = "缺事件 " .. table.concat(r.missingEvents, "、") end
    out[#out + 1] = "用戶端：" .. (#miss > 0 and table.concat(miss, "｜") or "營地相關的功能與事件都有")
        .. "｜名稱像營地的全域：" .. ((r.globals and #r.globals > 0) and table.concat(r.globals, "、") or "沒有")
    return out
end

Probe.CAMP_HOW = "在營火旁坐下一分鐘，等「歡迎營火」倒數結束後按「更新」，再截圖這一段。"

-- 同步與診斷 「野外營地（GF-007）」: probe now (out of combat) and say it plainly.
function Probe.campDiagText()
    local r = Probe.camp()
    local head
    if not r then
        local p = Probe.store(true)
        r = p and p.camp
        head = "戰鬥中不探測，脫離戰鬥後按「更新」。"
        if not r then return head end
        head = head .. "以下是 " .. (ns.localTime and ns.localTime(r.at) or tostring(r.at)) .. " 的結果。"
    else
        head = "以下是遊戲實際給工具箱的營地資料。" .. Probe.CAMP_HOW
    end
    local lines = Probe.campLines(r)
    table.insert(lines, 1, head)
    return table.concat(lines, "\n")
end

-- The copy text (/gftk probe copy) gets the last camp result too.
do
    local text = Probe.text
    function Probe.text(...)
        local s = text(...)
        local p = ns.db and ns.db.probe
        if type(p) == "table" and type(p.camp) == "table" then
            s = s .. "\ncamp " .. (ns.localTime and ns.localTime(p.camp.at) or tostring(p.camp.at)) .. "\n"
                .. table.concat(Probe.campLines(p.camp), "\n")
        end
        return s
    end
end

-- /gftk probe (main) records the camp too.
do
    local run = Probe.run
    function Probe.run(kind, ...)
        local r, why = run(kind, ...)
        if r and kind ~= "bank" then pcall(Probe.camp) end
        return r, why
    end
end

---------------------------------------------------------------------------
-- GF-PROBE-2 (D-025, owner 2026-12-04: buttons only, no commands): the
-- 「探測」 window, opened from 同步與診斷. Four live probes, each with its own
-- 開始 / 停止 and a result written plainly on screen (for a screenshot) and
-- kept in GreenFangToolkitDB.probe.live (this computer only: GF Sync does
-- not read it, nothing is shared or uploaded).
--   外包通訊 (GF-020-A §2c): an addon message by YELL, a hidden channel (one
--     send from a button press, one from a timer; is our own echo heard?),
--     whispers in three name forms to the target, and a receiver side.
--   冒險訊號 (GF-021-A §3.4): ENCOUNTER_START / END, BOSS_KILL, boss target
--     classification, GetInstanceInfo, quests 未完成 to 完成, who is nearby.
--   位面 (GF-007-F §2e): the zone code of NPC / object GUIDs (target, mouse
--     over, soft interact), UnitPhaseReason.
--   營火法術 (GF-007-F §2e steps 7-9): spells cast, the kit's item spell and
--     cooldown, when 「營火在附近」 comes and goes.
-- Safety: off by default; the events are registered only while a probe is
-- on and unregistered when it stops; no OnUpdate; nothing starts in combat
-- and the window is not redrawn in combat. Nothing a player can read is
-- sent: YELL and the channel carry addon messages only (prefix GFTKP0), the
-- whispers are addon messages too. The channel has a random name and
-- password, its messages and notices are hidden by chat filters only (the
-- chat frames' channel lists are never changed: Happy Camper 1.3.1 found
-- that taints the chat code on Forever, GF-020-C §2e), and it
-- is left after Live.COMM_SECONDS (or 15 s after a /reload cut the test).
-- Privacy: player names are shown on screen only, never saved; GUIDs are
-- saved only for NPCs and objects, cut to their parts.
---------------------------------------------------------------------------

local Live = {}
Probe.Live = Live
Live.SCHEMA = 1
Live.PREFIX = "GFTKP0"
Live.MAX = { adv = 60, layer = 40, fire = 20, rx = 20 }
Live.COMM_SECONDS = 60
Live.RECEIVE_SECONDS = 180
Live.TIMER_SEND_DELAY = 3
Live.LEAVE_AFTER_LOGIN = 15
Live.WHISPER_HIDE = 180 -- the server's 「找不到玩家」 for a probe whisper can come ~2 minutes later
Live.AUTO_OFF = 3 * 3600 -- a probe left on stops by itself after 3 hours
Live.KIT_ITEM = 279981   -- 營火套件 (GF-007-F §2e step 8)
Live.FIRE_AURA = 1283391 -- 營火在附近 (CAMP_AURAS)
Live.QUEST_MAX = 60
Live.CHAT_TYPES = { YELL = true, CHANNEL = true, WHISPER = true } -- all this probe ever sends

Live.EVENTS = {
    comm = { "CHAT_MSG_ADDON", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_SYSTEM" },
    adv = { "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "PLAYER_TARGET_CHANGED", "QUEST_LOG_UPDATE",
        "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED", "UI_INFO_MESSAGE", "CRITERIA_UPDATE",
        "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD" },
    layer = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_SOFT_INTERACT_CHANGED", "UNIT_PHASE",
        "ZONE_CHANGED_NEW_AREA" },
    fire = { "UNIT_SPELLCAST_SUCCEEDED", "UNIT_AURA" },
}
Live.SECTIONS = { "comm", "adv", "layer", "fire" }
-- Unit events read for the player only.
local PLAYER_UNIT_EVENTS = { UNIT_SPELLCAST_SUCCEEDED = true, UNIT_AURA = true }

-- SendAddonMessageResult (Forever 1.60.1, GF-020-A §2a).
Live.CODES = { ["0"] = "成功", ["true"] = "成功", ["3"] = "太快", ["4"] = "不允許這種頻道", ["7"] = "頻道不對",
    ["8"] = "頻道太快", ["11"] = "鎖定中", ["12"] = "對方不在線", ["no-api"] = "沒有這個功能", err = "出錯",
    ["nil"] = "沒有回傳", ["no-channel"] = "還沒拿到頻道" }

local mem = {}       -- this session only (names, the quest baseline, what was seen)
local active = {}    -- section -> true while on
local registered = {}
local liveFrame

function Live.store(existing)
    local p = Probe.store(existing)
    if not p then return nil end
    if type(p.live) ~= "table" then
        if existing then return nil end
        p.live = {}
    end
    p.live.schema = Live.SCHEMA
    return p.live
end

local function liveDB() return Live.store(true) end

function Live.isOn(sec) return active[sec] == true end
function Live.registeredEvents()
    local out = {}
    for e in pairs(registered) do out[#out + 1] = e end
    table.sort(out)
    return out
end
function Live.memory() return mem end

local function changed()
    local U = Live.ui
    if U and U.isShown() then ns.coalesce("gfprobe-live", 0.5, U.refresh) end
end
Live.changed = changed

local function dispatch(event, ...)
    for _, sec in ipairs(Live.SECTIONS) do
        if active[sec] then
            for _, e in ipairs(Live.EVENTS[sec]) do
                if e == event then
                    local h = Live.handlers[sec]
                    if h then pcall(h, event, ...) end
                    break
                end
            end
        end
    end
end

-- Register exactly the events of the probes that are on.
function Live.sync()
    local want = {}
    for sec, on in pairs(active) do
        if on then for _, e in ipairs(Live.EVENTS[sec]) do want[e] = true end end
    end
    if not next(want) and not liveFrame then return end
    if not liveFrame then
        liveFrame = CreateFrame("Frame")
        liveFrame:SetScript("OnEvent", function(_, event, ...) dispatch(event, ...) end)
    end
    for _, list in pairs(Live.EVENTS) do
        for _, e in ipairs(list) do
            if want[e] and not registered[e] then
                local ok
                if PLAYER_UNIT_EVENTS[e] and liveFrame.RegisterUnitEvent then
                    ok = pcall(liveFrame.RegisterUnitEvent, liveFrame, e, "player")
                else
                    ok = pcall(liveFrame.RegisterEvent, liveFrame, e)
                end
                if ok then registered[e] = true else mem.missing = mem.missing or {}; mem.missing[e] = true end
            elseif not want[e] and registered[e] then
                pcall(liveFrame.UnregisterEvent, liveFrame, e)
                registered[e] = nil
            end
        end
    end
end
function Live.frame() return liveFrame end

local function setActive(sec, on)
    active[sec] = on and true or nil
    Live.sync()
end

-- Events of a section this client does not have.
local function missingOf(sec)
    local out = {}
    for _, e in ipairs(Live.EVENTS[sec]) do if mem.missing and mem.missing[e] then out[#out + 1] = e end end
    return out
end

local function inInstance()
    local ok, inside = pcall(IsInInstance)
    return ok and inside == true
end

local function buildText()
    local res = { pcall(GetBuildInfo) }
    return res[1] and (tostring(plain(res[2])) .. "/" .. tostring(plain(res[5]))) or "?"
end

local function addLog(sec, entry, ring)
    local s = liveDB()
    local t = s and s[sec]
    if type(t) ~= "table" then return nil end
    t.log = t.log or {}
    if #t.log >= Live.MAX[sec] then
        if not ring then t.dropped = (t.dropped or 0) + 1; return nil end
        table.remove(t.log, 1)
    end
    entry.at = ns.now()
    t.log[#t.log + 1] = entry
    changed()
    return entry
end
Live.addLog = addLog

local function tally(sec, key)
    local s = liveDB()
    local t = s and s[sec]
    if type(t) ~= "table" then return end
    t.counts = t.counts or {}
    t.counts[key] = (t.counts[key] or 0) + 1
end

-- A probe left on longer than AUTO_OFF.
local function expired(sec)
    local s = liveDB()
    local t = s and s[sec]
    return type(t) == "table" and type(t.startedAt) == "number" and ns.now() - t.startedAt > Live.AUTO_OFF
end

-- GUID parts of an NPC, vehicle or object; nil for players, pets and secrets.
function Live.guidParts(g)
    if type(g) ~= "string" or isSecret(g) then return nil end
    local parts = {}
    for part in (g .. "-"):gmatch("([^-]*)-") do parts[#parts + 1] = part end
    local kind = parts[1]
    if kind ~= "Creature" and kind ~= "Vehicle" and kind ~= "GameObject" then return nil end
    return { kind = kind, server = parts[3], inst = parts[4], zone = parts[5], npc = tonumber(parts[6]) or parts[6],
        spawnLen = parts[7] and #parts[7] or 0 }
end

---------------------------------------------------------------------------
-- 外包通訊
---------------------------------------------------------------------------

local function sendAddon(msg, chatType, target)
    if not Live.CHAT_TYPES[chatType] then return "err" end
    if not (C_ChatInfo and type(C_ChatInfo.SendAddonMessage) == "function") then return "no-api" end
    local ok, r = pcall(C_ChatInfo.SendAddonMessage, Live.PREFIX, msg, chatType, target)
    if not ok then return "err" end
    return tostring(plain(r))
end

local function newToken()
    local r = (math.random and math.random(0, 46655)) or (ns.now() % 46656)
    return string.format("%x%x", ns.now() % 4096, r)
end

local function channelID()
    local name = mem.comm and mem.comm.channel
    if not name or type(GetChannelName) ~= "function" then return nil end
    local ok, id = pcall(GetChannelName, name)
    id = ok and plain(id) or nil
    return (type(id) == "number" and id > 0) and id or nil
end


-- Our channel's notices (join, leave, refusals): hidden in the chat frames.
local filtersOn
local function ourChannel(...)
    local name = mem.hideName
    if not name then return false end
    for i = 1, 9 do
        local v = select(i, ...)
        if type(v) == "string" and not isSecret(v) and v:lower():find(name, 1, true) then return true end
    end
    return false
end
Live.ourChannel = ourChannel
-- As Share.register: ChatFrameUtil.AddMessageEventFilter first (the current
-- name on Forever), the deprecated ChatFrame_AddMessageEventFilter shim after.
local function addFilter(event, fn)
    local add = (type(ChatFrameUtil) == "table" and type(ChatFrameUtil.AddMessageEventFilter) == "function"
        and ChatFrameUtil.AddMessageEventFilter) or rawget(_G, "ChatFrame_AddMessageEventFilter")
    if type(add) ~= "function" then return false end
    return (pcall(add, event, fn))
end
Live.addFilter = addFilter
local function installFilters()
    if filtersOn then return end
    local function filter(_, _, ...) return ourChannel(...) end
    for _, e in ipairs({ "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL" }) do
        if addFilter(e, filter) then filtersOn = true end
    end
end

local function leaveChannel(name)
    if not name then return end
    if type(LeaveChannelByName) == "function" then pcall(LeaveChannelByName, name) end
    local s = liveDB()
    if s and type(s.comm) == "table" and s.comm.channel == name then s.comm.channel = nil; s.comm.left = true end
end

local function rosterCount(id)
    local fn = type(C_ChatInfo) == "table" and C_ChatInfo.GetChannelRosterInfo
    if type(fn) ~= "function" then return "no-api" end
    local n = 0
    for i = 1, 50 do
        local ok, name = pcall(fn, id, i)
        if not ok or name == nil then break end
        n = n + 1
    end
    return n
end

-- Every way the client writes the target's name (screen only, never saved).
local function targetNames()
    local out = {}
    local function add(n)
        n = ns.str(plain(n))
        if n ~= "" then out[#out + 1] = n end
    end
    local okN, n, realm = pcall(UnitName, "target")
    if okN then add(n) end
    if type(GetUnitName) == "function" then local ok, v = pcall(GetUnitName, "target", true); if ok then add(v) end end
    local okG, guid = pcall(UnitGUID, "target")
    guid = okG and plain(guid) or nil
    if guid and ns.Data and ns.Data.fullName then add(ns.Data.fullName(guid)) end
    if guid and type(GetPlayerInfoByGUID) == "function" then
        local ok, _, _, _, _, _, gname, grealm = pcall(GetPlayerInfoByGUID, guid)
        if ok then
            add(gname)
            if realm == nil or realm == "" then realm = plain(grealm) end
        end
    end
    return out, ns.str(plain(realm))
end

-- The three ways to write a name: 1 名字, 2 名字 姓氏, 3 名字 姓氏-伺服器.
Live.FORM_LABELS = { "只有名字", "名字 姓氏", "名字 姓氏-伺服器" }
function Live.whisperForms(list, realm)
    local first, spaced, listRealm
    for _, n in ipairs(list) do
        local bare = n:match("^([^-]+)") or n
        -- (a plain space only: %s also takes bytes inside some CJK characters)
        first = first or bare:match("^([^ ]+)")
        if not spaced and bare:find(" ", 1, true) then spaced = bare end
        listRealm = listRealm or n:match("^[^-]+%-(.+)$")
    end
    realm = ns.str(realm)
    if realm == "" then realm = ns.str(listRealm) end
    if realm == "" then realm = ns.str(ns.realm and ns.realm() or "") end
    return { first, spaced, (spaced and realm ~= "") and (spaced .. "-" .. realm) or nil }
end

local function targetIsOtherPlayer()
    local okE, e = pcall(UnitExists, "target")
    local okP, p = pcall(UnitIsPlayer, "target")
    if not (okE and e and okP and p) then return false end
    if type(UnitIsUnit) == "function" then
        local ok, me = pcall(UnitIsUnit, "target", "player")
        if ok and me then return false end
    end
    return true
end

-- The not-found system line ("No player named X is currently playing.").
local notFoundPattern
local function notFoundName(text)
    if not notFoundPattern then
        local fmt = type(ERR_CHAT_PLAYER_NOT_FOUND_S) == "string" and ERR_CHAT_PLAYER_NOT_FOUND_S
            or "No player named '%s' is currently playing."
        local i, j = fmt:find("%s", 1, true)
        if not i then return nil end
        local function lit(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
        notFoundPattern = "^" .. lit(fmt:sub(1, i - 1)) .. "(.+)" .. lit(fmt:sub(j + 1)) .. "$"
    end
    return ns.str(text):match(notFoundPattern)
end

-- 「找不到玩家」 for a name the probe whispered in the last WHISPER_HIDE
-- seconds: noted on the probe's screen and hidden in chat (only these names;
-- Share hides its own). The line can come well after the test ended.
local systemFilterOn
local function probeNotFound(text)
    local pw = mem.probeWhisper
    if not pw or ns.now() > pw.untilAt then return false end
    local n = notFoundName(text)
    if not n then return false end
    local hit = false
    for i, f in pairs(pw.forms) do
        if ns.keyName(f) == ns.keyName(n) then
            hit = true
            local c = (liveDB() or {}).comm
            if type(c) == "table" and type(c.whisper) == "table" and c.whisper[i] and c.at == pw.at
                and not c.whisper[i].notFound then
                c.whisper[i].notFound = true
                c.whisper[i].notFoundAfter = ns.now() - pw.at
                changed()
            end
        end
    end
    return hit
end
Live.probeNotFound = probeNotFound
local function installSystemFilter()
    if systemFilterOn then return end
    systemFilterOn = addFilter("CHAT_MSG_SYSTEM", function(_, _, text, ...)
        if type(text) == "string" and not isSecret(text) and probeNotFound(text) then return true end
        return false, text, ...
    end)
end

-- How a sender is written, without the name itself.
function Live.nameShape(n)
    n = ns.str(n)
    if n == "" then return "空白" end
    local bare, realm = n:match("^([^-]+)%-(.+)$")
    bare = bare or n
    local s = bare:find(" ", 1, true) and "名字 姓氏" or "名字"
    if realm then s = s .. "-伺服器" end
    return s
end

local function isSelf(sender)
    if ns.Comm and ns.Comm.isSelf then
        local ok, v = pcall(ns.Comm.isSelf, sender)
        if ok then return v and true or false end
    end
    local okN, own = pcall(UnitName, "player")
    return okN and own ~= nil and (ns.str(sender):match("^([^-]+)") or "") == own
end

local function comm() local s = liveDB(); return s and s.comm end

local function sendTimer(token, tries)
    local m = mem.comm
    if not m or m.token ~= token then return end
    local c = comm()
    if not c then return end
    local id = channelID()
    if not id then
        if tries < 3 then ns.after(Live.TIMER_SEND_DELAY, function() sendTimer(token, tries + 1) end)
        else c.chanTimer.r = "no-channel" end
        changed()
        return
    end
    c.chanTimer.r = sendAddon("C2~" .. token, "CHANNEL", id)
    c.chanTimer.sent = true
    c.roster = rosterCount(id)
    changed()
end

-- 開始 (the side that sends).
function Live.startComm()
    if Probe.inCombat() then return nil, "combat" end
    if inInstance() then return nil, "instance" end
    if mem.comm then return nil, "running" end
    local s = Live.store()
    if not s then return nil, "nodb" end
    if ns.Comm and ns.Comm.registerPrefix then ns.Comm.registerPrefix(Live.PREFIX) end
    local token = newToken()
    local c = { at = ns.now(), build = buildText(), running = true, notices = {},
        yell = {}, chanClick = {}, chanTimer = {}, whisper = {} }
    s.comm = c
    mem.comm = { token = token, forms = {} }
    mem.lastForms = mem.comm.forms -- screen only
    setActive("comm", true)
    -- 1 YELL (an addon message: nobody sees any text).
    c.yell.r = sendAddon("Y~" .. token, "YELL")
    c.yell.sent = true
    -- 2 a hidden channel with a random name and password.
    if type(JoinTemporaryChannel) == "function" then
        local name = "GFTKP" .. token
        mem.comm.channel, mem.hideName = name, name:lower()
        installFilters()
        local ok = pcall(JoinTemporaryChannel, name, newToken())
        c.channel = ok and name or nil
        c.join = ok and "ok" or "err"
        if ok then ns.after(Live.TIMER_SEND_DELAY, function() sendTimer(token, 1) end) end
    else
        c.join = "no-api"
    end
    -- 3 whispers in three forms to the target (another player).
    if targetIsOtherPlayer() then
        installSystemFilter()
        mem.probeWhisper = { forms = mem.comm.forms, at = c.at, untilAt = ns.now() + Live.WHISPER_HIDE }
        local list, realm = targetNames()
        local forms = Live.whisperForms(list, realm)
        for i = 1, 3 do
            local n = forms[i]
            local w = { form = Live.FORM_LABELS[i] }
            if n then
                w.r = sendAddon("W" .. i .. "~" .. token, "WHISPER", n)
                w.sent = true
                mem.comm.forms[i] = n
            else
                w.skip = "noname"
            end
            c.whisper[i] = w
        end
    else
        c.whisper.none = "notarget"
    end
    ns.after(Live.COMM_SECONDS, function() Live.finishComm(token) end)
    changed()
    return c
end

-- 頻道送: the send from a button press (the channel is joined by then).
function Live.channelClick()
    local m, c = mem.comm, comm()
    if not (m and c) then return nil, "idle" end
    local id = channelID()
    if not id then c.chanClick.r = "no-channel"; changed(); return nil, "nochannel" end
    c.chanClick.r = sendAddon("C1~" .. m.token, "CHANNEL", id)
    c.chanClick.sent = true
    c.roster = rosterCount(id)
    changed()
    return true
end

function Live.finishComm(token)
    local m = mem.comm
    if not m or (token and m.token ~= token) then return end
    local c = comm()
    leaveChannel(m.channel)
    mem.comm = nil
    if c then c.running = false; c.endedAt = ns.now() end
    if not mem.rx then setActive("comm", false) end
    changed()
end
function Live.stopComm() Live.finishComm(nil) end
function Live.commRunning() return mem.comm ~= nil end
function Live.receiving() return mem.rx ~= nil end

-- 接收 (the second character): listen RECEIVE_SECONDS, answer whispers once.
function Live.startReceive()
    if Probe.inCombat() then return nil, "combat" end
    local s = Live.store()
    if not s then return nil, "nodb" end
    if ns.Comm and ns.Comm.registerPrefix then ns.Comm.registerPrefix(Live.PREFIX) end
    local token = newToken()
    mem.rx = { token = token, untilAt = ns.now() + Live.RECEIVE_SECONDS, replied = {}, senders = {} }
    mem.rxSenders = mem.rx.senders -- screen only
    s.rx = { at = ns.now(), untilAt = mem.rx.untilAt, build = buildText(), got = {} }
    setActive("comm", true)
    ns.after(Live.RECEIVE_SECONDS, function() Live.stopReceive(token) end)
    changed()
    return s.rx
end
function Live.stopReceive(token)
    if not mem.rx or (token and mem.rx.token ~= token) then return end
    mem.rx = nil
    local s = liveDB()
    if s and type(s.rx) == "table" then s.rx.endedAt = ns.now() end
    if not mem.comm then setActive("comm", false) end
    changed()
end

local function onAddon(prefix, text, chatType, sender)
    if prefix ~= Live.PREFIX then return end
    local kind, token = ns.str(text):match("^(%w+)~(%w+)$")
    if not kind then return end
    local me = isSelf(sender)
    local m, c = mem.comm, comm()
    if m and c and token == m.token then
        if me then
            if kind == "Y" then c.yell.echo = true
            elseif kind == "C1" then c.chanClick.echo = true
            elseif kind == "C2" then c.chanTimer.echo = true end
        elseif kind == "R" then
            c.reply = Live.nameShape(sender)
            m.replyFrom = sender
        end
    end
    local rx, s = mem.rx, liveDB()
    if rx and not me and s and type(s.rx) == "table" and ns.now() <= rx.untilAt and kind ~= "R" then
        local got = s.rx.got
        if #got < Live.MAX.rx then
            local e = { kind = kind, chatType = ns.str(chatType), shape = Live.nameShape(sender), at = ns.now() }
            got[#got + 1] = e
            rx.senders[#got] = sender
            if kind:match("^W%d$") and not rx.replied[token] then
                rx.replied[token] = true
                e.reply = sendAddon("R~" .. token, "WHISPER", sender)
            end
        end
    end
    changed()
end

Live.handlers = {}
Live.handlers.comm = function(event, ...)
    if event == "CHAT_MSG_ADDON" then return onAddon(...) end
    local c = comm()
    if event == "CHAT_MSG_SYSTEM" then
        probeNotFound((...))
        return
    end
    -- Notices of our channel: what the server said (refusals come here).
    if c and mem.comm and ourChannel(...) then
        local kind = ns.str(plain((...)))
        if kind ~= "" then c.notices[kind] = (c.notices[kind] or 0) + 1 end
        -- The notice as the client gave it (event and first text values), at most 10.
        c.noticeText = c.noticeText or {}
        if #c.noticeText < 10 then
            local parts = { event }
            for k = 1, 5 do
                local v = select(k, ...)
                if v ~= nil and not isSecret(v) and tostring(v) ~= "" then parts[#parts + 1] = tostring(v):sub(1, 60) end
            end
            c.noticeText[#c.noticeText + 1] = table.concat(parts, "|")
        end
        changed()
    end
end

---------------------------------------------------------------------------
-- 冒險訊號
---------------------------------------------------------------------------

local function instanceInfo()
    local res = { pcall(GetInstanceInfo) }
    if not res[1] then return nil end
    local out = {}
    for i = 2, 9 do out[#out + 1] = tostring(plain(res[i])) end
    return table.concat(out, "/")
end
Live.instanceInfo = instanceInfo

local function mapOf(unit)
    local ok, id = call("C_Map.GetBestMapForUnit", unit)
    return ok and plain(id) or nil
end

local function yes(v) if v == nil then return nil end return v and true or false end

-- Party members near me: no names, no GUIDs.
function Live.nearby()
    local out = {}
    local myMap = mapOf("player")
    for i = 1, 4 do
        local u = "party" .. i
        local okE, e = pcall(UnitExists, u)
        if okE and e then
            local function v(fn)
                local ok, r = call(fn, u)
                if not ok then return nil end
                return yes(plain(r))
            end
            local m = mapOf(u)
            local same
            if m ~= nil and myMap ~= nil then same = m == myMap end
            out[#out + 1] = { u = u, visible = v("UnitIsVisible"), inRange = v("UnitInRange"),
                connected = v("UnitIsConnected"), sameMap = same }
        end
    end
    return out
end

local function complete(v) return v == 1 or v == true end

-- questID -> { c = complete, legacy = GetQuestLogTitle's complete value, title }.
local function readQuests()
    local out, n = {}, 0
    local okN, shown = call("C_QuestLog.GetNumQuestLogEntries")
    if not okN then okN, shown = call("GetNumQuestLogEntries") end
    shown = okN and plain(shown) or 0
    if type(shown) ~= "number" then shown = 0 end
    for i = 1, math.min(shown, Live.QUEST_MAX) do
        local id, c, title
        local okI, info = call("C_QuestLog.GetInfo", i)
        if okI and type(info) == "table" and not isSecret(info) and not info.isHeader then
            id, c, title = plain(info.questID), complete(plain(info.isComplete)), plain(info.title)
        end
        -- GetQuestLogTitle: title, level, tag, isHeader, collapsed, isComplete, frequency, questID.
        local res = { call("GetQuestLogTitle", i) }
        local legacy
        if res[1] and not res[5] then
            legacy = plain(res[7])
            id = id or plain(res[9])
            title = title or plain(res[2])
            if c == nil then c = complete(legacy) end
        end
        if type(id) == "number" and id > 0 then
            out[id] = { c = c and true or false, legacy = legacy, title = title }
            n = n + 1
        end
    end
    return out, n
end
Live.readQuests = readQuests

local function inTransit()
    return mem.transit == true or (mem.transitUntil ~= nil and ns.now() < mem.transitUntil)
end

local function compareQuests()
    if not active.adv then return end
    if Probe.inCombat() then ns.after(2, function() ns.coalesce("gfprobe-quest", 1, compareQuests) end); return end
    local cur, n = readQuests()
    local base = mem.baseline
    if not base then
        mem.baseline = cur
        addLog("adv", { e = "BASE", n = n, transit = inTransit() or nil })
        return
    end
    for id, q in pairs(cur) do
        local prev = base[id]
        if prev and not prev.c and q.c then
            addLog("adv", { e = "DONE", q = id, title = q.title, legacy = q.legacy ~= nil and tostring(q.legacy) or nil,
                order = table.concat(mem.order or {}, ","), info = mem.lastInfo, near = Live.nearby(),
                transit = inTransit() or nil })
        elseif prev and prev.c and not q.c then
            if inTransit() then
                q.c = true -- Questie: while loading the client says 未完成; keep 完成
                addLog("adv", { e = "UNDONE", q = id, title = q.title, ignored = true })
            else
                addLog("adv", { e = "UNDONE", q = id, title = q.title })
            end
        end
    end
    mem.baseline = cur
    mem.order = {}
end
Live.compareQuests = compareQuests

local function order(event)
    mem.order = mem.order or {}
    if #mem.order >= 8 then table.remove(mem.order, 1) end
    mem.order[#mem.order + 1] = event
end

local BOSS_CLASS = { worldboss = true, elite = true, rareelite = true, rare = true }

Live.handlers.adv = function(event, a1, a2, a3, a4, a5)
    if expired("adv") then return Live.setAdv(false) end
    tally("adv", event)
    if event == "ENCOUNTER_START" then
        addLog("adv", { e = event, id = plain(a1), name = plain(a2), diff = plain(a3), size = plain(a4), inst = instanceInfo() })
    elseif event == "ENCOUNTER_END" then
        addLog("adv", { e = event, id = plain(a1), name = plain(a2), diff = plain(a3), size = plain(a4),
            success = plain(a5), inst = instanceInfo(), near = Live.nearby() })
    elseif event == "BOSS_KILL" then
        addLog("adv", { e = event, id = plain(a1), name = plain(a2), inst = instanceInfo() })
    elseif event == "PLAYER_TARGET_CHANGED" then
        local okE, e = pcall(UnitExists, "target")
        local okP, p = pcall(UnitIsPlayer, "target")
        if not (okE and e) or (okP and p) then return end
        local okC, cls = call("UnitClassification", "target")
        local okL, lvl = call("UnitLevel", "target")
        cls, lvl = okC and plain(cls) or nil, okL and plain(lvl) or nil
        if not (BOSS_CLASS[cls] or lvl == -1) then return end
        local okG, g = pcall(UnitGUID, "target")
        local parts = okG and Live.guidParts(g) or nil
        local key = parts and tostring(parts.npc) or (tostring(cls) .. tostring(lvl))
        mem.bossSeen = mem.bossSeen or {}
        if mem.bossSeen[key] then return end
        mem.bossSeen[key] = true
        addLog("adv", { e = "BOSS_TARGET", cls = cls, level = lvl, npc = parts and parts.npc, kind = parts and parts.kind,
            inst = instanceInfo() })
    elseif event == "QUEST_LOG_UPDATE" then
        order(event)
        ns.coalesce("gfprobe-quest", 1, compareQuests)
    elseif event == "QUEST_WATCH_UPDATE" or event == "CRITERIA_UPDATE" then
        order(event)
    elseif event == "UNIT_QUEST_LOG_CHANGED" then
        if a1 == "player" then order(event) end
    elseif event == "UI_INFO_MESSAGE" then
        local msg = plain(a2)
        if type(msg) == "string" then mem.lastInfo = msg:sub(1, 60); order(event) end
    elseif event == "PLAYER_LEAVING_WORLD" then
        mem.transit = true
        addLog("adv", { e = event })
    elseif event == "PLAYER_ENTERING_WORLD" then
        mem.transit = false
        mem.transitUntil = ns.now() + 5
        addLog("adv", { e = event, login = plain(a1), reload = plain(a2) })
    end
end

function Live.setAdv(on)
    local s = Live.store(not on)
    if not s then return nil end
    if on then
        if Probe.inCombat() then return nil, "combat" end
        s.adv = { on = true, startedAt = ns.now(), build = buildText(), log = {}, counts = {} }
        mem.baseline, mem.bossSeen, mem.order, mem.lastInfo = nil, nil, nil, nil
        setActive("adv", true)
        s.adv.missing = missingOf("adv")
        ns.coalesce("gfprobe-quest", 1, compareQuests) -- the baseline
    else
        if type(s.adv) == "table" then s.adv.on = false; s.adv.stoppedAt = ns.now() end
        setActive("adv", false)
        mem.baseline = nil
    end
    changed()
    return s.adv
end

---------------------------------------------------------------------------
-- 位面
---------------------------------------------------------------------------

local function layerGuid(src, g)
    if Probe.inCombat() or inInstance() then tally("layer", "skipped"); return end
    if g ~= nil and isSecret(g) then
        if not mem.layerSecret then mem.layerSecret = true; addLog("layer", { e = "SECRET", src = src }) end
        return
    end
    local parts = Live.guidParts(g)
    if not parts then return end
    local key = tostring(parts.zone) .. ":" .. tostring(parts.npc)
    mem.layerSeen = mem.layerSeen or {}
    if mem.layerSeen[key] then return end
    mem.layerSeen[key] = true
    local entry = { e = "NPC", src = src, kind = parts.kind, server = parts.server, inst = parts.inst,
        zone = parts.zone, npc = parts.npc, spawnLen = parts.spawnLen, map = mapOf("player") }
    if src ~= "soft" then
        local ok, sec = call("C_Secrets.ShouldUnitIdentityBeSecret", src)
        entry.secretFlag = ok and tostring(plain(sec)) or nil
    end
    addLog("layer", entry)
end

Live.handlers.layer = function(event, a1, a2)
    if expired("layer") then return Live.setLayer(false) end
    if event == "PLAYER_TARGET_CHANGED" then
        local ok, g = pcall(UnitGUID, "target")
        if ok then layerGuid("target", g) end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        local ok, g = pcall(UnitGUID, "mouseover")
        if ok then layerGuid("mouseover", g) end
    elseif event == "PLAYER_SOFT_INTERACT_CHANGED" then
        layerGuid("soft", a2)
    elseif event == "UNIT_PHASE" then
        local u = ns.str(a1)
        if u:match("^party%d$") or u:match("^raid%d+$") then
            local ok, r = call("UnitPhaseReason", u)
            addLog("layer", { e = "PHASE", u = u, reason = ok and tostring(plain(r)) or "nofn" })
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        addLog("layer", { e = "ZONE", map = mapOf("player") })
    end
end

function Live.setLayer(on)
    local s = Live.store(not on)
    if not s then return nil end
    if on then
        if Probe.inCombat() then return nil, "combat" end
        s.layer = { on = true, startedAt = ns.now(), build = buildText(), log = {}, counts = {} }
        mem.layerSeen, mem.layerSecret = nil, nil
        setActive("layer", true)
        s.layer.missing = missingOf("layer")
        local ok, g = pcall(UnitGUID, "target")
        if ok then layerGuid("target", g) end
    else
        if type(s.layer) == "table" then s.layer.on = false; s.layer.stoppedAt = ns.now() end
        setActive("layer", false)
    end
    changed()
    return s.layer
end

---------------------------------------------------------------------------
-- 營火法術
---------------------------------------------------------------------------

local function kit()
    local k = { item = Live.KIT_ITEM }
    local okS, name, id = call("C_Item.GetItemSpell", Live.KIT_ITEM)
    if not okS then okS, name, id = call("GetItemSpell", Live.KIT_ITEM) end
    k.spell = okS and tostring(plain(name)) or name -- "nil" (no function) / "err"
    k.spellID = okS and plain(id) or nil
    local okC, start, dur = call("C_Item.GetItemCooldown", Live.KIT_ITEM)
    if not okC then okC, start, dur = call("GetItemCooldown", Live.KIT_ITEM) end
    start, dur = okC and plain(start) or nil, okC and plain(dur) or nil
    local now = clock()
    if type(start) == "number" and type(dur) == "number" then
        k.cdLeft = (dur > 0 and now) and math.max(0, math.floor(start + dur - now)) or 0
    end
    local okN, n = call("C_Item.GetItemCount", Live.KIT_ITEM)
    if not okN then okN, n = call("GetItemCount", Live.KIT_ITEM) end
    k.count = okN and plain(n) or nil
    return k
end
Live.kit = kit

local function hasFireAura()
    local ok, a = call("C_UnitAuras.GetPlayerAuraBySpellID", Live.FIRE_AURA)
    if not ok then return nil end
    return a ~= nil
end

local function campLike(id, name)
    for _, s in ipairs(Probe.CAMP_SPELLS) do if s.id == id then return true end end
    -- placing a basic / skilled / expert campfire (CampfireBuddy; GF-007-F §1, §2e step 8)
    if id == 1307227 or id == 1307252 or id == 1307237 then return true end
    name = ns.str(name)
    return name:find("營火", 1, true) ~= nil or name:find("篝火", 1, true) ~= nil or name:find("營地", 1, true) ~= nil
end

local function checkAura()
    if not active.fire or Probe.inCombat() then return end
    local has = hasFireAura()
    if has == nil or has == mem.fireAura then return end
    mem.fireAura = has
    addLog("fire", { e = has and "AURA_ON" or "AURA_OFF",
        since = mem.lastCampCast and (ns.now() - mem.lastCampCast) or nil }, true)
end

Live.handlers.fire = function(event, unit, _, spellID)
    if expired("fire") then return Live.setFire(false) end
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local id = plain(spellID)
        local okN, name = call("C_Spell.GetSpellName", id)
        name = okN and plain(name) or nil
        local camp = campLike(id, name)
        addLog("fire", { e = "CAST", id = id, name = name, camp = camp or nil }, true)
        if camp then
            mem.lastCampCast = ns.now()
            ns.after(1, function()
                local s = liveDB()
                if active.fire and s and type(s.fire) == "table" then s.fire.kitAfter = kit(); changed() end
            end)
        end
    elseif event == "UNIT_AURA" then
        ns.coalesce("gfprobe-aura", 1, checkAura)
    end
end

function Live.setFire(on)
    local s = Live.store(not on)
    if not s then return nil end
    if on then
        if Probe.inCombat() then return nil, "combat" end
        s.fire = { on = true, startedAt = ns.now(), build = buildText(), log = {}, kit = kit() }
        mem.fireAura, mem.lastCampCast = hasFireAura(), nil
        s.fire.auraAtStart = mem.fireAura
        setActive("fire", true)
        s.fire.missing = missingOf("fire")
    else
        if type(s.fire) == "table" then s.fire.on = false; s.fire.stoppedAt = ns.now() end
        setActive("fire", false)
    end
    changed()
    return s.fire
end

---------------------------------------------------------------------------
-- 團本探測 (GF-028-B; GF-028-A §11.3 P1–P7). Button-triggered; reads and
-- listens only, except 「邀請目標」 and 「轉團隊」 (P3, the second asks first).
-- Names are never saved: only how a name is written (「名字 姓氏」…).
---------------------------------------------------------------------------

Live.MAX.raid, Live.MAX.party, Live.MAX.loot = 60, 40, 80
Live.EVENTS.raid = { "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }
Live.EVENTS.party = { "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE" }
Live.EVENTS.locks = { "UPDATE_INSTANCE_INFO" }
Live.EVENTS.loot = { "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM", "PARTY_LOOT_METHOD_CHANGED" }
for _, k in ipairs({ "raid", "party", "locks", "loot" }) do Live.SECTIONS[#Live.SECTIONS + 1] = k end
-- The probes with 開始／停止 that carry on after a /reload (locks is a one-off read).
Live.TOGGLES = { "adv", "layer", "fire", "raid", "party", "loot" }
Live.LOCK_LATER = 3    -- P2: the chat lock read again this long after a pull / a kill
Live.LOCK_SECONDS = 10 -- P4: how long 「讀取」 waits for UPDATE_INSTANCE_INFO
Live.SYS_WINDOW = 15   -- P3: system lines this long after a button are kept (names masked)
Live.RAW_MAX = 10      -- lines that matched no game text, kept per run

Live.PARTY_FNS = { "C_PartyInfo.InviteUnit", "InviteUnit", "C_PartyInfo.ConvertToRaid", "ConvertToRaid",
    "GetRaidRosterInfo", "SetRaidSubgroup", "SwapRaidSubgroup", "C_PartyInfo.UninviteUnit", "UninviteUnit",
    "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitIsGroupLeader", "C_PartyInfo.LeaveParty", "LeaveParty" }
Live.PARTY_STRINGS = { "ERR_INVITE_PLAYER_S", "ERR_JOINED_GROUP_S", "ERR_DECLINE_GROUP_S", "ERR_ALREADY_IN_GROUP_S",
    "ERR_LEFT_GROUP_S", "ERR_RAID_MEMBER_ADDED_S", "ERR_BAD_PLAYER_NAME_S", "ERR_RAID_YOU_JOINED",
    "ERR_PARTY_CONVERTED_TO_RAID", "ERR_INVITE_RESTRICTED" }
Live.LOCK_FNS = { "RequestRaidInfo", "GetNumSavedInstances", "GetSavedInstanceInfo", "GetSavedInstanceEncounterInfo",
    "C_RaidLocks.IsEncounterComplete" }
-- Order matters: the longer texts first (「…x2」 before the plain one).
Live.LOOT_STRINGS = { "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_MULTIPLE", "LOOT_ITEM", "LOOT_ROLL_YOU_WON", "LOOT_ROLL_WON",
    "LOOT_ROLL_ALL_PASSED" }
Live.ROLL_STRING = "RANDOM_ROLL_RESULT"
Live.LOOT_FNS = { "C_PartyInfo.GetLootMethod", "GetLootMethod" }
Live.QUALITY = { ff9d9d9d = "灰", ffffffff = "白", ff1eff00 = "綠", ff0070dd = "藍", ffa335ee = "紫", ffff8000 = "橘" }

local function litPat(x) return (x:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

-- A game format text ("%s 擲出 %d (%d-%d)") as a match pattern; nil when it
-- is not a text. %1$s-style places are taken in order.
function Live.formatPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" or isSecret(fmt) then return nil end
    local out, i = { "^" }, 1
    while true do
        local a, b, kind = fmt:find("%%%d*%$?([sd])", i)
        if not a then break end
        out[#out + 1] = litPat(fmt:sub(i, a - 1))
        out[#out + 1] = kind == "d" and "(%-?%d+)" or "(.-)"
        i = b + 1
    end
    out[#out + 1] = litPat(fmt:sub(i)) .. "$"
    return table.concat(out)
end

-- The game texts of a list, as { key = text } (missing ones as false).
local function gameStrings(keys)
    local out = {}
    for _, k in ipairs(keys) do
        local v = plain(rawget(_G, k))
        out[k] = type(v) == "string" and v or false
    end
    return out
end
local function patterns(keys)
    local out = {}
    for _, k in ipairs(keys) do
        local p = Live.formatPattern(rawget(_G, k))
        if p then out[#out + 1] = { key = k, pat = p } end
    end
    return out
end
-- "名=function" for each path that has something, and the missing ones apart.
local function fnTable(paths)
    local have, none = {}, {}
    for _, p in ipairs(paths) do
        local v = Probe.resolve(p)
        if v == nil then none[#none + 1] = p else have[#have + 1] = p .. "=" .. Probe.typeOf(v) end
    end
    return { have = have, none = none }
end

-- C_ChatInfo.InChatMessagingLockdown(): "true" / "false" (+ "/reason"), or "nil" / "err".
local function chatLock()
    local ok, a, b = call("C_ChatInfo.InChatMessagingLockdown")
    if not ok then return a end
    return tostring(plain(a)) .. (b ~= nil and ("/" .. tostring(plain(b))) or "")
end
Live.chatLock = chatLock

local function instanceFull()
    local ok, name, itype, diff, diffName, maxP, _, _, id = call("GetInstanceInfo")
    if not ok then return nil end
    return { zone = plain(name), type = plain(itype), diff = plain(diff), diffName = plain(diffName), max = plain(maxP),
        map = plain(id) }
end
Live.instanceFull = instanceFull

-- Every name the group units show (to mask them in saved raw lines).
local function groupNames()
    local out = {}
    local function add(n)
        n = ns.str(plain(n))
        if n ~= "" then
            out[#out + 1] = n
            local bare = n:match("^([^-]+)") or n
            out[#out + 1] = bare
            out[#out + 1] = (bare:gsub(" ", "-"))
            out[#out + 1] = bare:match("^([^ ]+)")
        end
    end
    local units = { "player" }
    for i = 1, 4 do units[#units + 1] = "party" .. i end
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
    for _, u in ipairs(units) do
        local okE, e = pcall(UnitExists, u)
        if okE and e then
            local okN, n = pcall(UnitName, u)
            if okN then add(n) end
            if type(GetUnitName) == "function" then local ok, v = pcall(GetUnitName, u, true); if ok then add(v) end end
        end
    end
    return out
end

-- A chat line with item links and the given names taken out.
function Live.mask(text, names)
    local s = ns.str(text):gsub("|c%x+|H.-|h(.-)|h|r", "<物品>"):gsub("|H.-|h(.-)|h", "<物品>")
    table.sort(names, function(a, b) return #a > #b end) -- 「名-姓」 before 「名」
    for _, n in ipairs(names) do
        if n ~= "" then s = s:gsub(litPat(n), "<名>") end
    end
    return s
end

local function keepRaw(t, text, extra)
    if type(t) ~= "table" then return end
    t.rawN = (t.rawN or 0) + 1
    if t.rawN > Live.RAW_MAX then return end
    local names = groupNames()
    for _, n in ipairs(extra or {}) do if n then names[#names + 1] = n end end
    return Live.mask(text, names)
end

-- 開始／停止 of one listening probe; init(t) fills the new record.
local function setToggle(sec, on, init)
    local s = Live.store(not on)
    if not s then return nil end
    if on then
        if Probe.inCombat() then return nil, "combat" end
        local t = { on = true, startedAt = ns.now(), build = buildText(), log = {}, counts = {} }
        s[sec] = t
        setActive(sec, true)
        t.missing = missingOf(sec)
        if init then init(t) end
    else
        if type(s[sec]) == "table" then s[sec].on = false; s[sec].stoppedAt = ns.now() end
        setActive(sec, false)
    end
    changed()
    return s[sec]
end

local function running(sec)
    local t = (liveDB() or {})[sec]
    return active[sec] and type(t) == "table" and t.on and t or nil
end

---------------------------------------------------------------------------
-- P1、P2 團本首領：地圖與首領編號、事件、首領戰中的聊天鎖定
---------------------------------------------------------------------------

local function noteInstance(t)
    if not inInstance() then return end
    local i = instanceFull()
    if not (i and i.map) then return end
    t.maps = t.maps or {}
    local key = tostring(i.map)
    if t.maps[key] then return end
    t.maps[key] = { zone = i.zone, type = i.type, diff = i.diff, diffName = i.diffName, max = i.max }
    changed()
end

local function bossNote(t, id, name, map, result)
    if id == nil then return end
    t.bosses = t.bosses or {}
    local key = tostring(id)
    local b = t.bosses[key] or { name = name, map = map, kill = 0, wipe = 0, other = 0, bossKill = 0 }
    t.bosses[key] = b
    b.name, b.map = b.name or name, b.map or map
    if result then b[result] = (b[result] or 0) + 1 end
end

local function later(entry)
    if not entry then return end
    ns.after(Live.LOCK_LATER, function()
        entry.lockLater = chatLock()
        entry.combatLater = Probe.inCombat()
        changed()
    end)
end

Live.handlers.raid = function(event, a1, a2, a3, a4, a5)
    if expired("raid") then return Live.setRaid(false) end
    local t = running("raid")
    if not t then return end
    tally("raid", event)
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        noteInstance(t)
        return
    end
    local i = instanceFull() or {}
    if event == "ENCOUNTER_START" then
        noteInstance(t)
        bossNote(t, plain(a1), plain(a2), i.map)
        later(addLog("raid", { e = event, id = plain(a1), name = plain(a2), diff = plain(a3), size = plain(a4),
            map = i.map, lock = chatLock(), combat = Probe.inCombat() }, true))
    elseif event == "ENCOUNTER_END" then
        local v = plain(a5)
        bossNote(t, plain(a1), plain(a2), i.map, (v == 1 or v == true) and "kill" or (v == 0 or v == false) and "wipe" or "other")
        later(addLog("raid", { e = event, id = plain(a1), name = plain(a2), diff = plain(a3), size = plain(a4),
            success = v ~= nil and tostring(v) or nil, successType = type(v), map = i.map, lock = chatLock(),
            combat = Probe.inCombat() }, true))
    elseif event == "BOSS_KILL" then
        bossNote(t, plain(a1), plain(a2), i.map, "bossKill")
        addLog("raid", { e = event, id = plain(a1), name = plain(a2), map = i.map }, true)
    end
end

function Live.setRaid(on)
    return setToggle("raid", on, function(t)
        t.maps, t.bosses = {}, {}
        t.lockFn = Probe.typeOf(Probe.resolve("C_ChatInfo.InChatMessagingLockdown"))
        t.lockNow = chatLock()
        noteInstance(t)
    end)
end

---------------------------------------------------------------------------
-- P3 隊伍邀請：「名-姓」邀請、系統訊息、轉團隊、團隊名單的名字
---------------------------------------------------------------------------

local function groupState()
    local _, n = call("GetNumGroupMembers")
    local _, raid = call("IsInRaid")
    local _, lead = call("UnitIsGroupLeader", "player")
    return { n = type(plain(n)) == "number" and n or nil, raid = plain(raid) and true or false,
        lead = plain(lead) and true or false }
end
Live.groupState = groupState

local function sentKeys()
    local m = mem.sent
    if not m then return {} end
    local out = {}
    for _, f in pairs(m.forms) do out[ns.keyName(f)] = true end
    return out
end

Live.handlers.party = function(event, text)
    if expired("party") then return Live.setParty(false) end
    local t = running("party")
    if not t then return end
    tally("party", event)
    if event == "GROUP_ROSTER_UPDATE" then
        ns.coalesce("gfprobe-group", 0.3, function()
            local g = groupState()
            local last = mem.lastGroup
            if last and last.n == g.n and last.raid == g.raid and last.lead == g.lead then return end
            mem.lastGroup = g
            addLog("party", { e = "GROUP", g = g, since = mem.press and (ns.now() - mem.press) or nil }, true)
        end)
        return
    end
    if type(text) ~= "string" or isSecret(text) then return end
    mem.partyPats = mem.partyPats or patterns(Live.PARTY_STRINGS) -- (also after a /reload)
    for _, p in ipairs(mem.partyPats) do
        local cap = text:match(p.pat)
        if cap then
            addLog("party", { e = "SYS", key = p.key, shape = cap ~= "" and Live.nameShape(cap) or nil,
                same = mem.sent and sentKeys()[ns.keyName(cap)] or nil,
                hyphen = cap:find("-", 1, true) and true or nil }, true)
            return
        end
    end
    if mem.press and ns.now() - mem.press <= Live.SYS_WINDOW then
        local m = mem.sent and mem.sent.forms or {}
        local raw = keepRaw(t, text, { m[1], m[2], m[3] })
        if raw then addLog("party", { e = "RAW", text = raw }, true) end
    end
end

function Live.setParty(on)
    local r, why = setToggle("party", on, function(t)
        t.fns = fnTable(Live.PARTY_FNS)
        t.strings = gameStrings(Live.PARTY_STRINGS)
        t.g = groupState()
    end)
    if on and r then
        mem.partyPats = patterns(Live.PARTY_STRINGS)
        mem.sent, mem.press, mem.lastGroup = nil, nil, nil
    end
    return r, why
end

local function firstFn(a, b) return Probe.resolve(a) and a or b end

function Live.inviteTarget()
    if not running("party") then return nil, "idle" end
    if Probe.inCombat() then return nil, "combat" end
    if not targetIsOtherPlayer() then return nil, "target" end
    local list, realm = targetNames()
    local forms = Live.whisperForms(list, realm)
    local spaced = forms[2]
    local name = spaced and (spaced:gsub(" ", "-")) or forms[1]
    if not name then return nil, "target" end
    local path = firstFn("C_PartyInfo.InviteUnit", "InviteUnit")
    local ok, r = call(path, name)
    mem.sent = { forms = { name, spaced, forms[1] }, at = ns.now() }
    mem.press = ns.now()
    return addLog("party", { e = "INVITE", fn = path, ok = ok, r = ok and Probe.typeOf(r) or r,
        shape = spaced and "名-姓" or "只有名字（讀不到姓氏）", g = groupState() }, true)
end

function Live.doConvert()
    local path = firstFn("C_PartyInfo.ConvertToRaid", "ConvertToRaid")
    local before = groupState()
    local ok, r = call(path)
    mem.press = ns.now()
    local entry = addLog("party", { e = "CONVERT", fn = path, ok = ok, r = ok and Probe.typeOf(r) or r, before = before }, true)
    ns.after(1, function() if entry then entry.after = groupState(); changed() end end)
    return entry
end

Live.CONVERT_ASK = "轉成團隊？遊戲不能從團隊轉回小隊；要回小隊只能解散後重新組隊。"
function Live.convertToRaid()
    if not running("party") then return nil, "idle" end
    if Probe.inCombat() then return nil, "combat" end
    local G = ns.GuildAdmin
    local shown = G and G.confirm and G.confirm(Live.CONVERT_ASK, function()
        if running("party") and not Probe.inCombat() then Live.doConvert() end
        if Live.ui then Live.ui.refresh() end
    end)
    if shown then return true end
    return Live.doConvert()
end

function Live.readRoster()
    if not running("party") then return nil, "idle" end
    local g = groupState()
    local sent = sentKeys()
    local members = {}
    if g.raid then
        for i = 1, math.min(40, g.n or 0) do
            local ok, name, rank, sub, level, _, file, _, online = call("GetRaidRosterInfo", i)
            if ok then
                name = plain(name)
                members[#members + 1] = { shape = Live.nameShape(name), rank = plain(rank), sub = plain(sub),
                    level = plain(level), class = plain(file), online = plain(online) and true or false,
                    invited = sent[ns.keyName(name)] or nil }
            else
                members[#members + 1] = { err = name }
            end
        end
    else
        for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            local okE, e = pcall(UnitExists, u)
            if okE and e then
                local okN, n = pcall(UnitName, u)
                n = okN and plain(n) or nil
                local okF, full = false, nil
                if type(GetUnitName) == "function" then okF, full = pcall(GetUnitName, u, true) end
                full = okF and plain(full) or nil
                members[#members + 1] = { unit = u, shape = Live.nameShape(n), full = full and Live.nameShape(full) or nil,
                    invited = sent[ns.keyName(n)] or (full and sent[ns.keyName(full)]) or nil }
            end
        end
    end
    mem.press = ns.now()
    return addLog("party", { e = "ROSTER", g = g, members = members, method = Live.lootMethod() }, true)
end

-- GF-028-C (P8 分組): 「移動目標」 moves the target (or me, without a target)
-- to another group with SetRaidSubgroup (SwapRaidSubgroup when every other
-- group is full), then reads its group 0.1 / 0.25 / 0.5 / 1 / 2 s later: does
-- the call work, and how soon does GetRaidRosterInfo follow. 「移回」 puts
-- it back. Out of combat, in a raid, as leader or assistant (the game's rule).
Live.MOVE_CHECKS = { 0.1, 0.25, 0.5, 1, 2 }
local function raidIndexOf(names)
    local _, n = call("GetNumGroupMembers")
    n = type(plain(n)) == "number" and n or 0
    local want = {}
    for _, x in ipairs(names) do
        local bare = x:match("^([^-]+)") or x
        want[ns.keyName(bare)] = true
        want[ns.keyName(bare:match("^([^ ]+)") or bare)] = true
    end
    local count = {}
    local found, sub
    for i = 1, math.min(40, n) do
        local ok, name, _, g = call("GetRaidRosterInfo", i)
        g = ok and tonumber(plain(g)) or nil
        if g then count[g] = (count[g] or 0) + 1 end
        local bare = ok and ns.str(plain(name)):match("^([^-]+)") or nil
        if bare and not found and (want[ns.keyName(bare)] or want[ns.keyName(bare:match("^([^ ]+)") or bare)]) then
            found, sub = i, g
        end
    end
    return found, sub, count
end
local function subOf(i)
    local ok, _, _, g = call("GetRaidRosterInfo", i)
    return ok and tonumber(plain(g)) or nil
end
local function moveTo(names, label, to)
    if not running("party") then return nil, "idle" end
    if Probe.inCombat() then return nil, "combat" end
    local g = groupState()
    if not g.raid then return nil, "raid" end
    local i, from, count = raidIndexOf(names)
    if not i then return nil, "member" end
    local how, other = "SetRaidSubgroup", nil
    if not to then
        for k = 1, 7 do
            local cand = (from + k - 1) % 8 + 1
            if (count[cand] or 0) < 5 then to = cand; break end
        end
    end
    local ok, r
    if to and (count[to] or 0) < 5 then
        ok, r = call("SetRaidSubgroup", i, to)
    else
        to = to or (from % 8) + 1
        for j = 1, 40 do if j ~= i and subOf(j) == to then other = j; break end end
        how = "SwapRaidSubgroup"
        if other then ok, r = call("SwapRaidSubgroup", i, other) else ok, r = false, "沒有可交換的人" end
    end
    mem.press = ns.now()
    mem.moved = { names = names, from = from }
    local entry = addLog("party", { e = "MOVE", label = label, fn = how, ok = ok, r = ok and Probe.typeOf(r) or r,
        from = from, to = to, swap = other ~= nil, lead = g.lead, checks = {} }, true)
    for _, dt in ipairs(Live.MOVE_CHECKS) do
        ns.after(dt, function()
            if entry then
                local now = subOf(i)
                entry.checks[#entry.checks + 1] = { dt = dt, sub = now }
                changed()
            end
        end)
    end
    return entry
end
function Live.moveTarget()
    local names = {}
    if targetIsOtherPlayer() then names = targetNames() else
        local ok, n = pcall(UnitName, "player")
        if ok and n then names = { plain(n) } end
    end
    return moveTo(names, "移動目標")
end
function Live.moveBack()
    local m = mem.moved
    if not m then return nil, "nomove" end
    return moveTo(m.names, "移回", m.from)
end

---------------------------------------------------------------------------
-- P4 副本鎖定
---------------------------------------------------------------------------

local function readSaved()
    local out = {}
    local okN, n = call("GetNumSavedInstances")
    out.n = okN and plain(n) or n
    out.list = {}
    if okN and type(out.n) == "number" then
        for i = 1, math.min(20, out.n) do
            local res = { call("GetSavedInstanceInfo", i) }
            local vals = {}
            if res[1] then
                for k = 2, math.min(15, table.maxn(res)) do vals[#vals + 1] = tostring(plain(res[k])) end
            else
                vals[1] = tostring(res[2])
            end
            local enc = {}
            local numEnc = res[1] and tonumber(plain(res[12])) or nil -- numEncounters
            for j = 1, math.min(20, numEnc or 0) do
                local okE, ename, _, killed = call("GetSavedInstanceEncounterInfo", i, j)
                enc[#enc + 1] = okE and (tostring(plain(ename)) .. "=" .. tostring(plain(killed))) or tostring(ename)
            end
            out.list[#out.list + 1] = { vals = vals, enc = enc }
        end
    end
    -- C_RaidLocks for the bosses 團本首領 saw (map and boss numbers from P1).
    local raid = (liveDB() or {}).raid
    out.raidLocks = {}
    if type(raid) == "table" and type(raid.bosses) == "table" then
        for id, b in sortedPairs(raid.bosses) do
            if b.map then
                local ok, v = call("C_RaidLocks.IsEncounterComplete", b.map, tonumber(id) or id)
                out.raidLocks[#out.raidLocks + 1] = string.format("地圖 %s 首領 %s：%s", tostring(b.map), tostring(id),
                    ok and tostring(plain(v)) or tostring(v))
            end
        end
    end
    return out
end

function Live.readLocks()
    if Probe.inCombat() then return nil, "combat" end
    local s = Live.store(false)
    if not s then return nil, "nodb" end
    local t = { at = ns.now(), build = buildText(), fns = fnTable(Live.LOCK_FNS) }
    s.locks = t
    t.requested = (call("RequestRaidInfo"))
    t.now = readSaved()
    setActive("locks", true)
    t.missing = missingOf("locks")
    local at = t.at
    ns.after(Live.LOCK_SECONDS, function()
        local cur = (liveDB() or {}).locks
        if active.locks and type(cur) == "table" and cur.at == at then setActive("locks", false); changed() end
    end)
    changed()
    return t
end

Live.handlers.locks = function()
    local t = (liveDB() or {}).locks
    setActive("locks", false)
    if type(t) ~= "table" then return end
    t.event = (t.event or 0) + 1
    t.after = readSaved()
    changed()
end

---------------------------------------------------------------------------
-- P5、P6、P7 分裝訊息：拾取、擲骰、分裝方式
---------------------------------------------------------------------------

function Live.lootMethod()
    local path = firstFn("C_PartyInfo.GetLootMethod", "GetLootMethod")
    local ok, m, pm, rm = call(path)
    if not ok then return m end
    return string.format("%s/%s/%s", tostring(plain(m)), tostring(plain(pm)), tostring(plain(rm)))
end

-- One loot line -> a saved entry (no names, no link text).
function Live.lootEntry(text, sender)
    mem.lootPats = mem.lootPats or patterns(Live.LOOT_STRINGS) -- (also after a /reload)
    for _, p in ipairs(mem.lootPats) do
        local caps = { text:match(p.pat) }
        if #caps > 0 then
            local own = p.key:find("SELF", 1, true) or p.key:find("YOU", 1, true)
            local who = not own and caps[1] or nil
            local item = text:match("|Hitem:(%d+)")
            local color = text:match("|c(%x%x%x%x%x%x%x%x)|Hitem")
            return { e = "LOOT", key = p.key, item = tonumber(item), q = color and (Live.QUALITY[color:lower()] or color) or nil,
                who = who and Live.nameShape(who) or nil, self = own and true or isSelf(who), n = #caps,
                senderSame = (who and sender) and (ns.keyName(who) == ns.keyName(sender)) or nil, method = Live.lootMethod() }
        end
    end
    return nil
end

Live.handlers.loot = function(event, text, sender)
    if expired("loot") then return Live.setLoot(false) end
    local t = running("loot")
    if not t then return end
    tally("loot", event)
    if event == "PARTY_LOOT_METHOD_CHANGED" then
        addLog("loot", { e = "METHOD", method = Live.lootMethod() }, true)
        return
    end
    if type(text) ~= "string" or isSecret(text) then return end
    sender = plain(sender)
    if event == "CHAT_MSG_LOOT" then
        local entry = Live.lootEntry(text, sender)
        if entry then addLog("loot", entry, true); return end
        local raw = keepRaw(t, text, { type(sender) == "string" and sender or nil })
        if raw then addLog("loot", { e = "RAW", ev = "LOOT", text = raw }, true) end
    elseif event == "CHAT_MSG_SYSTEM" then
        mem.rollPat = mem.rollPat or Live.formatPattern(rawget(_G, Live.ROLL_STRING))
        local pat = mem.rollPat
        local name, roll, lo, hi
        if pat then name, roll, lo, hi = text:match(pat) end
        if name then
            addLog("loot", { e = "ROLL", who = Live.nameShape(name), self = isSelf(name), roll = tonumber(roll),
                lo = tonumber(lo), hi = tonumber(hi) }, true)
        elseif text:find("%(%s*%d+%s*%-%s*%d+%s*%)") then -- looks like a roll the pattern missed
            local raw = keepRaw(t, text)
            if raw then addLog("loot", { e = "RAW", ev = "ROLL", text = raw }, true) end
        end
    end
end

function Live.setLoot(on)
    local r, why = setToggle("loot", on, function(t)
        t.fns = fnTable(Live.LOOT_FNS)
        t.strings = gameStrings(Live.LOOT_STRINGS)
        t.strings[Live.ROLL_STRING] = gameStrings({ Live.ROLL_STRING })[Live.ROLL_STRING]
        t.method = Live.lootMethod()
    end)
    if on and r then
        mem.lootPats = patterns(Live.LOOT_STRINGS)
        mem.rollPat = Live.formatPattern(rawget(_G, Live.ROLL_STRING))
    end
    return r, why
end

---------------------------------------------------------------------------
-- Stop everything; 清除探測紀錄; after a /reload
---------------------------------------------------------------------------

function Live.stopAll()
    if mem.comm then Live.finishComm(nil) end
    if mem.rx then Live.stopReceive(nil) end
    local s = liveDB()
    for _, sec in ipairs(Live.TOGGLES) do
        if active[sec] then
            if s and type(s[sec]) == "table" then s[sec].on = false; s[sec].stoppedAt = ns.now() end
            active[sec] = nil
        end
    end
    active.locks = nil
    Live.sync()
end

-- Everything off and the saved results gone (the channel is left first).
function Live.clear()
    Live.stopAll()
    local p = ns.db and ns.db.probe
    if type(p) == "table" then p.live = nil end
    local hide = mem.hideName
    mem = { missing = mem.missing, hideName = hide }
    changed()
end

-- A /reload or logout cut a test: leave the channel 15 s after login and
-- mark the test cut; the probes that were on carry on (until AUTO_OFF).
function Live.onLogin()
    local s = liveDB()
    if not s then return end
    local c = s.comm
    if type(c) == "table" then
        if c.running then c.running = false; c.cut = true end
        local name = c.channel
        if name then
            mem.hideName = name:lower()
            installFilters()
            ns.after(Live.LEAVE_AFTER_LOGIN, function() leaveChannel(name) end)
        end
    end
    if type(s.rx) == "table" and not s.rx.endedAt then s.rx.endedAt = ns.now(); s.rx.cut = true end
    for _, sec in ipairs(Live.TOGGLES) do
        local t = s[sec]
        if type(t) == "table" and t.on then
            if expired(sec) then t.on = false; t.stoppedAt = ns.now()
            else active[sec] = true end
        end
    end
    Live.sync()
end

do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        ns.after(1, function() pcall(Live.onLogin) end)
    end)
end

---------------------------------------------------------------------------
-- What the window says (plain words; also the copy text)
---------------------------------------------------------------------------

local function codeText(r)
    if r == nil then return "沒送" end
    local m = Live.CODES[tostring(r)]
    return "遊戲回 " .. tostring(r) .. (m and ("（" .. m .. "）") or "")
end
Live.codeText = codeText

local function when(t)
    if type(t) ~= "number" then return "?" end
    return ns.localTime and ns.localTime(t) or tostring(t)
end
local function yn(v) return v == true and "是" or v == false and "否" or "不明" end
local function left(untilAt) return math.max(0, math.floor((untilAt or 0) - ns.now())) end

Live.KIND_TEXT = { Y = "喊", C1 = "隱藏頻道（按鈕送）", C2 = "隱藏頻道（計時器送）", W1 = "密語（只有名字）",
    W2 = "密語（名字 姓氏）", W3 = "密語（名字 姓氏-伺服器）" }

local function chanText(c, t, hint)
    local s
    if t.echo then s = "通（聽到自己的回音）"
    elseif not t.sent then s = c.running and hint or "沒測"
    elseif c.running then s = "已送出，等回音中"
    else s = "不通（沒有回音）" end
    if t.r ~= nil then s = s .. "，" .. codeText(t.r) end
    return s
end

function Live.commLines()
    local s = liveDB() or {}
    local c, rx = s.comm, s.rx
    local out, big = {}, nil
    if mem.comm and type(c) == "table" then
        big = string.format("外包通訊：測試中，剩 %d 秒", left((c.at or 0) + Live.COMM_SECONDS))
    elseif type(c) == "table" then
        big = "外包通訊：" .. when(c.endedAt or c.at) .. " 測完" .. (c.cut and "（被重新載入打斷）" or "")
    else
        big = "外包通訊：還沒測"
    end
    if type(c) == "table" then
        local y = c.yell or {}
        local yv
        if y.echo then yv = "通（聽到自己的回音）"
        elseif tostring(y.r) == "4" then yv = "不通"
        elseif c.running then yv = "等回音中"
        else yv = "沒聽到回音（看接收方有沒有收到）" end
        out[#out + 1] = "1 喊（YELL）：" .. yv .. "，" .. codeText(y.r)
        if c.join == "no-api" then
            out[#out + 1] = "2 隱藏頻道：這個用戶端沒有加入頻道的功能"
        elseif c.join == "err" then
            out[#out + 1] = "2 隱藏頻道：加入失敗"
        else
            out[#out + 1] = "2 隱藏頻道（按鈕送）：" .. chanText(c, c.chanClick or {}, "請按「頻道送」")
            out[#out + 1] = "3 隱藏頻道（計時器送）：" .. chanText(c, c.chanTimer or {}, "幾秒後自動送")
            local roster = type(c.roster) == "number" and (c.roster .. " 人") or c.roster == "no-api" and "沒有讀名單的功能" or "還沒讀"
            local notices = {}
            for k, n in sortedPairs(c.notices or {}) do notices[#notices + 1] = k .. " " .. n .. " 次" end
            out[#out + 1] = "頻道名單：" .. roster .. "｜頻道：" .. (c.channel and "還在（測完自動離開）" or "已離開")
                .. "｜伺服器通知：" .. (#notices > 0 and table.concat(notices, "、") or "沒有")
            -- Happy Camper (GF-020-C §2e) reads NOT_ALLOWED_IN_CHANNEL as a full
            -- channel turning newcomers away, not the server blocking addon messages.
            local refused = false
            for k in pairs(c.notices or {}) do if k:find("NOT_ALLOWED", 1, true) then refused = true end end
            if refused then out[#out + 1] = "頻道可能已滿或被拒（不一定是伺服器擋）" end
            if type(c.noticeText) == "table" and #c.noticeText > 0 then
                out[#out + 1] = "通知原文：" .. table.concat(c.noticeText, "；")
            end
        end
        local w = c.whisper or {}
        if w.none then
            out[#out + 1] = "4 密語：沒測。要測請先點選另一位玩家當目標，再按「開始」。"
        else
            local forms = mem.lastForms or {}
            for i = 1, 3 do
                local x = w[i]
                if x then
                    local name = forms[i] and ("「" .. forms[i] .. "」") or ""
                    out[#out + 1] = string.format("4-%d 密語（%s%s）：%s", i, x.form or "?", name,
                        x.skip and "沒測（讀不到這種寫法）" or (codeText(x.r) .. (x.notFound and ("，跳出「找不到玩家」" .. (x.notFoundAfter and ("（送出後 " .. x.notFoundAfter .. " 秒）") or "")) or "")))
                end
            end
            out[#out + 1] = "「找不到玩家」可能在測完後約 2 分鐘才出現，是正常的：3 分鐘內工具箱會記在上面，聊天框不顯示。"
            out[#out + 1] = "對方回覆：" .. (c.reply and ("收到（對方名字寫成 " .. c.reply .. "）")
                or c.running and "等待中（對方要先按「接收」）" or "沒收到")
        end
    end
    if mem.rx or type(rx) == "table" then
        local got = type(rx) == "table" and rx.got or {}
        out[#out + 1] = string.format("接收：%s，收到 %d 則", mem.rx and string.format("等待中，剩 %d 秒", left(mem.rx.untilAt))
            or ("已結束" .. ((type(rx) == "table" and rx.cut) and "（被重新載入打斷）" or "")), #got)
        local senders = mem.rxSenders or {}
        for i, e in ipairs(got) do
            out[#out + 1] = string.format("收到 %s（%s），寄件人寫成「%s」%s", Live.KIND_TEXT[e.kind] or tostring(e.kind),
                tostring(e.chatType), senders[i] or e.shape or "?", e.reply and ("，已回覆，" .. codeText(e.reply)) or "")
        end
    end
    if type(c) ~= "table" and type(rx) ~= "table" then
        out[#out + 1] = "一個人：直接按「開始」，測喊和隱藏頻道。"
        out[#out + 1] = "兩個人：請另一位也打開這頁、按「接收」；你點選他當目標，再按「開始」。"
    end
    return big, out
end

local function nearText(list)
    if type(list) ~= "table" then return "" end
    if #list == 0 then return "｜附近：沒有隊友" end
    local parts = {}
    for _, p in ipairs(list) do
        parts[#parts + 1] = string.format("%s 看得到 %s、40 碼內 %s、在線 %s、同地圖 %s", p.u, yn(p.visible), yn(p.inRange),
            yn(p.connected), yn(p.sameMap))
    end
    return "｜附近：" .. table.concat(parts, "；")
end

local function advEntry(e)
    local t, k = when(e.at), e.e
    local s
    if k == "ENCOUNTER_START" then
        s = string.format("首領戰開始 #%s「%s」難度 %s 人數 %s｜副本 %s", tostring(e.id), tostring(e.name), tostring(e.diff),
            tostring(e.size), tostring(e.inst))
    elseif k == "ENCOUNTER_END" then
        s = string.format("首領戰結束 #%s「%s」%s｜副本 %s", tostring(e.id), tostring(e.name),
            e.success == 1 and "擊殺" or ("沒打倒（" .. tostring(e.success) .. "）"), tostring(e.inst)) .. nearText(e.near)
    elseif k == "BOSS_KILL" then
        s = string.format("首領擊殺 #%s「%s」", tostring(e.id), tostring(e.name))
    elseif k == "BOSS_TARGET" then
        s = string.format("選取首領級目標：分類 %s，等級 %s，NPC #%s", tostring(e.cls), tostring(e.level), tostring(e.npc))
    elseif k == "BASE" then
        s = string.format("建底：任務日誌 %d 個任務（這些不算剛完成）", e.n or 0) .. (e.transit and "，過場中" or "")
    elseif k == "DONE" then
        s = string.format("任務 #%s「%s」未完成變完成%s%s%s", tostring(e.q), tostring(e.title or "?"),
            e.legacy and ("，舊式讀法 " .. e.legacy) or "", (e.order and e.order ~= "") and ("｜事件順序 " .. e.order) or "",
            e.info and ("｜訊息「" .. e.info .. "」") or "") .. (e.transit and "（過場中）" or "") .. nearText(e.near)
    elseif k == "UNDONE" then
        s = e.ignored and string.format("任務 #%s 過場時讀到未完成（不採信）", tostring(e.q))
            or string.format("任務 #%s「%s」完成變未完成", tostring(e.q), tostring(e.title or "?"))
    elseif k == "PLAYER_LEAVING_WORLD" then
        s = "離開世界（過場開始）"
    elseif k == "PLAYER_ENTERING_WORLD" then
        s = string.format("進入世界（登入 %s、重新載入 %s）", yn(e.login), yn(e.reload))
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

local function lastEntries(t, n, fmt)
    local out = {}
    local log = type(t) == "table" and t.log or {}
    for i = math.max(1, #log - n + 1), #log do out[#out + 1] = fmt(log[i]) end
    return out
end
Live.SHOW = 8 -- entries shown on screen (the copy has them all)

local function stateText(t, name, on)
    if type(t) ~= "table" then return name .. "：還沒開" end
    local n = type(t.log) == "table" and #t.log or 0
    return string.format("%s：%s（%d 筆%s）", name, on and "記錄中" or "已停止", n,
        (t.dropped or 0) > 0 and ("，滿了另有 " .. t.dropped .. " 筆沒記") or "")
end

Live.ON_NOTE = "已開啟：重新登入或重新載入後仍會記錄，3 小時後自動停；按「停止」就停。"
local function footer(t, out)
    if type(t) ~= "table" then return end
    if t.on then table.insert(out, 1, Live.ON_NOTE) end
    if type(t.missing) == "table" and #t.missing > 0 then
        out[#out + 1] = "這個用戶端沒有的事件：" .. table.concat(t.missing, "、")
    end
end

function Live.advLines(all)
    local t = (liveDB() or {}).adv
    local big = stateText(t, "冒險訊號", active.adv)
    local out = lastEntries(t, all and Live.MAX.adv or Live.SHOW, advEntry)
    if type(t) == "table" and type(t.counts) == "table" then
        local c = {}
        for k, n in sortedPairs(t.counts) do c[#c + 1] = k .. " " .. n end
        if #c > 0 then out[#out + 1] = "收到的事件：" .. table.concat(c, "、") end
    end
    footer(t, out)
    if type(t) ~= "table" then
        out[#out + 1] = "按「開始」後去打首領、做任務；過場、重新載入也照常記，關掉就停。"
    end
    return big, out
end

local SRC_TEXT = { target = "目標", mouseover = "滑鼠指著", soft = "互動提示" }
local function layerEntry(e)
    local t, k = when(e.at), e.e
    local s
    if k == "NPC" then
        s = string.format("%s %s #%s｜區域代號 %s｜伺服器 %s｜副本 %s｜第 7 段 %d 字｜地圖 %s｜要保密 %s",
            SRC_TEXT[e.src] or tostring(e.src), tostring(e.kind), tostring(e.npc), tostring(e.zone), tostring(e.server),
            tostring(e.inst), e.spawnLen or 0, tostring(e.map), tostring(e.secretFlag or "不明"))
    elseif k == "SECRET" then
        s = "讀到的是保密值，看不到代號（" .. (SRC_TEXT[e.src] or tostring(e.src)) .. "）"
    elseif k == "PHASE" then
        s = string.format("%s 的位面原因：%s", tostring(e.u), tostring(e.reason))
    elseif k == "ZONE" then
        s = "換區域，地圖 " .. tostring(e.map)
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

-- The zone code of the last NPC read on this map, and how many codes this map gave.
function Live.currentZone()
    local t = (liveDB() or {}).layer
    if type(t) ~= "table" or type(t.log) ~= "table" then return nil, 0 end
    local map = mapOf("player")
    local last, codes, n = nil, {}, 0
    for _, e in ipairs(t.log) do
        if e.e == "NPC" and (map == nil or e.map == map) then
            last = e.zone
            if not codes[e.zone] then codes[e.zone] = true; n = n + 1 end
        end
    end
    return last, n
end

function Live.layerLines(all)
    local t = (liveDB() or {}).layer
    local big = stateText(t, "位面", active.layer)
    local zone, n = Live.currentZone()
    if zone then big = big .. string.format("｜區域代號 %s%s", tostring(zone), n > 1 and ("（這張地圖讀到 " .. n .. " 種）") or "") end
    local out = lastEntries(t, all and Live.MAX.layer or Live.SHOW, layerEntry)
    if type(t) == "table" and type(t.counts) == "table" and (t.counts.skipped or 0) > 0 then
        out[#out + 1] = "戰鬥中或副本裡略過 " .. t.counts.skipped .. " 次"
    end
    footer(t, out)
    out[#out + 1] = "開著時點選或滑鼠指著 NPC 就會記。兩人站在一起點同一隻 NPC，比對上面的區域代號。"
    return big, out
end

local function kitText(k)
    if type(k) ~= "table" then return "不明" end
    local spell = (k.spell == "nil" and "沒有查物品法術的功能") or (k.spell == "err" and "讀取出錯")
        or ("法術「" .. tostring(k.spell) .. "」#" .. tostring(k.spellID))
    return string.format("%s，冷卻剩 %s，身上 %s 個", spell, k.cdLeft and (k.cdLeft .. " 秒") or "不明", tostring(k.count or "不明"))
end

local function fireEntry(e)
    local t, k = when(e.at), e.e
    local s
    if k == "CAST" then
        s = string.format("施放 #%s「%s」%s", tostring(e.id), tostring(e.name or "?"), e.camp and "（像營火或營地）" or "")
    elseif k == "AURA_ON" then
        s = "「營火在附近」出現" .. (e.since and ("，放火後 " .. mmss(e.since)) or "")
    elseif k == "AURA_OFF" then
        s = "「營火在附近」消失" .. (e.since and ("，放火後 " .. mmss(e.since)) or "")
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

function Live.fireLines(all)
    local t = (liveDB() or {}).fire
    local big = stateText(t, "營火法術", active.fire)
    local out = {}
    if type(t) == "table" then
        out[#out + 1] = string.format("營火套件 #%d（開始時）：%s｜「營火在附近」：%s", Live.KIT_ITEM, kitText(t.kit),
            t.auraAtStart == true and "有" or t.auraAtStart == false and "沒有" or "查不到")
        if t.kitAfter then out[#out + 1] = "營火套件（放下後）：" .. kitText(t.kitAfter) end
    end
    for _, line in ipairs(lastEntries(t, all and Live.MAX.fire or Live.SHOW, fireEntry)) do out[#out + 1] = line end
    footer(t, out)
    out[#out + 1] = "開著時做一個營火套件，再用套件放下營火，坐到火熄再按「停止」。"
    return big, out
end

-- 團本探測 (GF-028-B) on screen.
local function fnsText(f)
    if type(f) ~= "table" then return "不明" end
    local s = "有 " .. (#(f.have or {}) > 0 and table.concat(f.have, "、") or "（都沒有）")
    if #(f.none or {}) > 0 then s = s .. "｜沒有 " .. table.concat(f.none, "、") end
    return s
end
local function stringsText(keys, strings, out)
    if type(strings) ~= "table" then return end
    for _, k in ipairs(keys) do
        local v = strings[k]
        if v ~= nil then out[#out + 1] = k .. "＝" .. (v and ("「" .. v .. "」") or "（沒有）") end
    end
end
local function groupText(g)
    if type(g) ~= "table" then return "?" end
    return string.format("%s 人、%s、我%s隊長", tostring(g.n or "?"), g.raid and "團隊" or "小隊", g.lead and "是" or "不是")
end
local function lockText(e)
    local s = "聊天鎖定 " .. tostring(e.lock) .. "（戰鬥中 " .. yn(e.combat) .. "）"
    if e.lockLater then s = s .. "，" .. Live.LOCK_LATER .. " 秒後 " .. tostring(e.lockLater) .. "（戰鬥中 " .. yn(e.combatLater) .. "）" end
    return s
end

local function raidEntry(e)
    local t, k = when(e.at), e.e
    local s
    if k == "ENCOUNTER_START" then
        s = string.format("首領戰開始 #%s「%s」難度 %s 人數 %s｜地圖 #%s｜%s", tostring(e.id), tostring(e.name),
            tostring(e.diff), tostring(e.size), tostring(e.map), lockText(e))
    elseif k == "ENCOUNTER_END" then
        local r = e.success == "1" and "擊殺" or e.success == "0" and "滅團" or "看不懂"
        s = string.format("首領戰結束 #%s「%s」最後一個參數 %s（%s）＝%s｜地圖 #%s｜%s", tostring(e.id), tostring(e.name),
            tostring(e.success), tostring(e.successType), r, tostring(e.map), lockText(e))
    elseif k == "BOSS_KILL" then
        s = string.format("BOSS_KILL #%s「%s」地圖 #%s", tostring(e.id), tostring(e.name), tostring(e.map))
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

function Live.raidLines(all)
    local t = (liveDB() or {}).raid
    local big = stateText(t, "團本首領", active.raid)
    local out = {}
    if type(t) == "table" then
        out[#out + 1] = "聊天鎖定功能：" .. tostring(t.lockFn) .. "｜開始時讀到 " .. tostring(t.lockNow)
        local maps = {}
        for id, m in sortedPairs(t.maps or {}) do
            maps[#maps + 1] = string.format("「%s」地圖 #%s（%s，難度 %s %s，上限 %s 人）", tostring(m.zone), id,
                tostring(m.type), tostring(m.diff), tostring(m.diffName or ""), tostring(m.max))
        end
        out[#out + 1] = "進過的副本：" .. (#maps > 0 and table.concat(maps, "、") or "還沒有")
        local bosses = {}
        for id, b in sortedPairs(t.bosses or {}) do
            bosses[#bosses + 1] = string.format("#%s「%s」地圖 #%s：擊殺 %d、滅團 %d、看不懂 %d、BOSS_KILL %d", id,
                tostring(b.name), tostring(b.map), b.kill or 0, b.wipe or 0, b.other or 0, b.bossKill or 0)
        end
        out[#out + 1] = "首領：" .. (#bosses > 0 and table.concat(bosses, "；") or "還沒有")
    end
    for _, line in ipairs(lastEntries(t, all and Live.MAX.raid or Live.SHOW, raidEntry)) do out[#out + 1] = line end
    footer(t, out)
    out[#out + 1] = "按「開始」後進團本（沒有團本就五人副本）打首領；能滅團一次更好。打完截圖或按「複製」。"
    return big, out
end

local function memberText(m)
    if m.err then return "讀不到（" .. tostring(m.err) .. "）" end
    local s = m.unit and (m.unit .. " ") or ""
    s = s .. tostring(m.shape)
    if m.full then s = s .. "／完整 " .. m.full end
    if m.sub then s = s .. string.format("（第 %s 組、階級 %s、%s、等級 %s、在線 %s）", tostring(m.sub), tostring(m.rank),
        tostring(m.class), tostring(m.level), yn(m.online)) end
    if m.invited then s = s .. "＝邀請的那位" end
    return s
end

local function partyEntry(e)
    local t, k = when(e.at), e.e
    local s
    if k == "INVITE" then
        s = string.format("按「邀請目標」：用 %s 呼叫 %s，%s｜當時 %s", tostring(e.shape), tostring(e.fn),
            e.ok and ("呼叫成功，回傳 " .. tostring(e.r)) or ("呼叫失敗（" .. tostring(e.r) .. "）"), groupText(e.g))
    elseif k == "SYS" then
        s = string.format("系統訊息 %s：名字寫法 %s%s%s", tostring(e.key), tostring(e.shape or "（沒有名字）"),
            e.hyphen and "（有連字號）" or "", e.same == nil and "" or ("，跟邀請的名字" .. (e.same and "相同" or "不同")))
    elseif k == "RAW" then
        s = "沒對上的系統訊息：「" .. tostring(e.text) .. "」"
    elseif k == "CONVERT" then
        s = string.format("按「轉團隊」：呼叫 %s %s｜之前 %s｜1 秒後 %s", tostring(e.fn),
            e.ok and "成功" or ("失敗（" .. tostring(e.r) .. "）"), groupText(e.before), e.after and groupText(e.after) or "（還沒讀）")
    elseif k == "MOVE" then
        local cs = {}
        for _, c in ipairs(e.checks or {}) do cs[#cs + 1] = string.format("%s 秒後第 %s 隊", tostring(c.dt), tostring(c.sub)) end
        s = string.format("按「%s」：%s 從第 %s 隊到第 %s 隊%s，%s｜%s｜隊長 %s", tostring(e.label), tostring(e.fn),
            tostring(e.from), tostring(e.to), e.swap and "（交換）" or "",
            e.ok and ("呼叫成功，回傳 " .. tostring(e.r)) or ("呼叫失敗（" .. tostring(e.r) .. "）"),
            #cs > 0 and table.concat(cs, "、") or "（還沒讀）", yn(e.lead))
    elseif k == "GROUP" then
        s = "隊伍變動：" .. groupText(e.g) .. (e.since and string.format("（按鍵後 %d 秒）", e.since) or "")
    elseif k == "ROSTER" then
        local parts = {}
        for _, m in ipairs(e.members or {}) do parts[#parts + 1] = memberText(m) end
        s = string.format("讀名單（%s）：%s｜分裝方式 %s", groupText(e.g), table.concat(parts, "；"), tostring(e.method))
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

function Live.partyLines(all)
    local t = (liveDB() or {}).party
    local big = stateText(t, "隊伍邀請", active.party)
    local out = {}
    if type(t) == "table" then
        out[#out + 1] = "功能：" .. fnsText(t.fns)
        out[#out + 1] = "開始時：" .. groupText(t.g)
        if all then stringsText(Live.PARTY_STRINGS, t.strings, out)
        elseif type(t.strings) == "table" then stringsText({ "ERR_INVITE_PLAYER_S" }, t.strings, out) end
    end
    for _, line in ipairs(lastEntries(t, all and Live.MAX.party or Live.SHOW, partyEntry)) do out[#out + 1] = line end
    footer(t, out)
    out[#out + 1] = "要兩個帳號：A 按「開始」，選取 B，按「邀請目標」，B 接受。A 再按「轉團隊」，然後按「讀名單」。"
        .. "轉成團隊後回不到小隊，要回小隊只能解散重組；邀請送出後收不回，對方不理會會自己過期。"
        .. "分組（P8）：在團隊裡、戰鬥外，選取一位團員（不選就是自己）按「移動目標」，看幾秒後隊伍變了；再按「移回」放回原隊。"
    return big, out
end

local function savedText(r, label, out)
    if type(r) ~= "table" then return end
    out[#out + 1] = string.format("%s：GetNumSavedInstances＝%s", label, tostring(r.n))
    for i, it in ipairs(r.list or {}) do
        out[#out + 1] = string.format("  %d. %s", i, table.concat(it.vals or {}, "｜"))
        if #(it.enc or {}) > 0 then out[#out + 1] = "     首領：" .. table.concat(it.enc, "、") end
    end
    if #(r.raidLocks or {}) > 0 then
        out[#out + 1] = "  C_RaidLocks.IsEncounterComplete：" .. table.concat(r.raidLocks, "；")
    end
end

function Live.locksLines()
    local t = (liveDB() or {}).locks
    if type(t) ~= "table" then
        return "副本鎖定：還沒讀", { "按「讀取」。有團本鎖定時（打完一隻團本首領後）再按一次更好；先開「團本首領」打過首領，這裡會多查 C_RaidLocks。" }
    end
    local big = string.format("副本鎖定：%s 讀取｜RequestRaidInfo %s｜UPDATE_INSTANCE_INFO %s", when(t.at),
        t.requested and "有呼叫" or "沒有這個功能", (t.event or 0) > 0 and ("收到 " .. t.event .. " 次")
        or (active.locks and "等待中" or "沒收到"))
    local out = { "功能：" .. fnsText(t.fns) }
    out[#out + 1] = "每筆欄位：名稱｜編號｜重置剩秒｜難度｜鎖定｜延長｜－｜團本｜人數｜難度名｜首領數｜已殺｜－｜地圖"
    savedText(t.now, "按下時", out)
    savedText(t.after, "收到事件後", out)
    footer(t, out)
    return big, out
end

local function lootEntryText(e)
    local t, k = when(e.at), e.e
    local s
    if k == "LOOT" then
        s = string.format("拾取 %s：物品 #%s（%s）｜%s%s｜分裝方式 %s", tostring(e.key), tostring(e.item), tostring(e.q or "?"),
            e.self and "自己" or ("別人（" .. tostring(e.who) .. "）"),
            e.senderSame == nil and "" or (e.senderSame and "，事件的名字相同" or "，事件的名字不同"), tostring(e.method))
    elseif k == "ROLL" then
        s = string.format("擲骰：%s（%s）擲出 %s（%s-%s）", e.self and "自己" or "別人", tostring(e.who), tostring(e.roll),
            tostring(e.lo), tostring(e.hi))
    elseif k == "METHOD" then
        s = "分裝方式改了：" .. tostring(e.method)
    elseif k == "RAW" then
        s = (e.ev == "ROLL" and "像擲骰但沒對上" or "拾取訊息沒對上") .. "：「" .. tostring(e.text) .. "」"
    else
        s = tostring(k)
    end
    return t .. " " .. s
end

function Live.lootLines(all)
    local t = (liveDB() or {}).loot
    local big = stateText(t, "分裝訊息", active.loot)
    local out = {}
    if type(t) == "table" then
        out[#out + 1] = "功能：" .. fnsText(t.fns) .. "｜開始時分裝方式 " .. tostring(t.method)
        local keys = {}
        for _, k in ipairs(Live.LOOT_STRINGS) do keys[#keys + 1] = k end
        keys[#keys + 1] = Live.ROLL_STRING
        if all then stringsText(keys, t.strings, out)
        else stringsText({ "LOOT_ITEM", "LOOT_ITEM_SELF", Live.ROLL_STRING }, t.strings, out) end
        local c = t.counts or {}
        out[#out + 1] = string.format("收到：拾取訊息 %d、系統訊息 %d", c.CHAT_MSG_LOOT or 0, c.CHAT_MSG_SYSTEM or 0)
    end
    for _, line in ipairs(lastEntries(t, all and Live.MAX.loot or Live.SHOW, lootEntryText)) do out[#out + 1] = line end
    footer(t, out)
    out[#out + 1] = "按「開始」後在五人副本或團本實際分裝：需求／貪婪擲骰一次、隊長分配一次，再打 /roll 一次。"
        .. "看隊友撿到的有沒有記到。名字只記寫法、不記名字。"
    return big, out
end

---------------------------------------------------------------------------
-- GF-056-A (GF-054-A §5.4, §6 1A 探測 Q1, Q2): 伺服器時間. Does Forever have
-- C_DateAndTime.GetCurrentCalendarTime() and GetGameTime(), what do they
-- return, and do their minutes agree with GetServerTime() (UTC)? A one-off read
-- on a button: nothing listens, nothing is sent; the result stays on this
-- computer (db.probe.live.time, gone with 清除紀錄). Any of the calls may be missing.
---------------------------------------------------------------------------

Live.EVENTS.time = {}
Live.SECTIONS[#Live.SECTIONS + 1] = "time"
Live.TIME_FNS = { "C_DateAndTime.GetCurrentCalendarTime", "GetGameTime", "GetServerTime" }
Live.WEEKDAY = { "日", "一", "二", "三", "四", "五", "六" } -- 1 = Sunday (the calendar's and date()'s)

local function num(v) return type(v) == "number" and v or nil end
-- { has = type name or nil, ok = true / false, vals = { ... } } for one call.
local function timeCall(path)
    local fn = Probe.resolve(path)
    if fn == nil then return { has = nil } end
    if type(fn) ~= "function" then return { has = type(fn) } end
    local res = { pcall(fn) }
    if not res[1] then return { has = "function", ok = false, err = errText(res[2]) } end
    return { has = "function", ok = true, vals = { unpack(res, 2, table.maxn(res)) } }
end
local function dateOf(fmt, t)
    if type(date) ~= "function" then return nil end
    local ok, d = pcall(date, fmt, t)
    return ok and type(d) == "table" and d or nil
end

function Live.readTime()
    local s = Live.store(false)
    if not s then return nil, "nodb" end
    local t = { at = ns.now(), build = buildText() }
    local cal = timeCall(Live.TIME_FNS[1])
    t.calHas, t.calOk, t.calErr = cal.has, cal.ok, cal.err
    local c = cal.vals and cal.vals[1]
    if type(c) == "table" then
        t.cal = {}
        for _, k in ipairs({ "year", "month", "monthDay", "weekday", "hour", "minute" }) do t.cal[k] = num(c[k]) end
    elseif cal.ok then t.calType = type(c) end
    local game = timeCall(Live.TIME_FNS[2])
    t.gameHas, t.gameOk, t.gameErr = game.has, game.ok, game.err
    if game.vals then t.gameH, t.gameM = num(game.vals[1]), num(game.vals[2]) end
    local srv = timeCall(Live.TIME_FNS[3])
    t.serverHas, t.serverOk = srv.has, srv.ok
    t.server = srv.vals and num(srv.vals[1]) or nil
    local okT, lt0 = false, nil
    if type(time) == "function" then okT, lt0 = pcall(time) end
    local lt = okT and num(lt0) or nil
    t.pc = lt
    local d = lt and dateOf("*t", lt)
    if d then t.pcT = { year = d.year, month = d.month, day = d.day, wday = d.wday, hour = d.hour, min = d.min } end
    local u = t.server and dateOf("!*t", t.server)
    if u then t.utcT = { year = u.year, month = u.month, day = u.day, wday = u.wday, hour = u.hour, min = u.min } end
    local pu = lt and dateOf("!*t", lt)
    if pu then t.pcUtcT = { hour = pu.hour, min = pu.min } end
    s.time = t
    changed()
    return t
end

-- Minutes a - b on a 24-hour clock, from -720 to +719 (the date is left out).
function Live.minuteGap(ha, ma, hb, mb)
    if not (ha and ma and hb and mb) then return nil end
    local g = ((ha * 60 + ma) - (hb * 60 + mb)) % 1440
    if g >= 720 then g = g - 1440 end
    return g
end
function Live.gapText(g)
    if not g then return "算不出來" end
    local sign = g < 0 and "-" or "+"
    local a = math.abs(g)
    local q = math.floor(a / 15 + 0.5) * 15
    local out = string.format("%s%d:%02d", sign, math.floor(a / 60), a % 60)
    if q ~= a then out = out .. string.format("（四捨五入到 15 分鐘 %s%d:%02d）", sign, math.floor(q / 60), q % 60) end
    return out
end
local function hasText(has, okCall, err)
    if has == nil then return "沒有這個功能" end
    if has ~= "function" then return "有，但不是功能（" .. tostring(has) .. "）" end
    if okCall == false then return "有，但呼叫出錯（" .. tostring(err) .. "）" end
    return "有"
end
local function clockText(d, hk, mk)
    if not d then return "?" end
    return string.format("%02d:%02d", d[hk] or 0, d[mk] or 0)
end

function Live.timeLines()
    local t = (liveDB() or {}).time
    if type(t) ~= "table" then
        return "伺服器時間：還沒讀", { "按「讀取」。只讀這台電腦看到的時間，不送出任何資料。" }
    end
    local out = {}
    local W = Live.WEEKDAY
    local calText = hasText(t.calHas, t.calOk, t.calErr)
    if t.cal then
        calText = calText .. string.format("，回傳 %d-%02d-%02d 星期%s %02d:%02d", t.cal.year or 0, t.cal.month or 0,
            t.cal.monthDay or 0, W[t.cal.weekday or 0] or "?", t.cal.hour or 0, t.cal.minute or 0)
    elseif t.calType then calText = calText .. "，回傳的不是表格（" .. t.calType .. "）" end
    out[#out + 1] = "Q1 C_DateAndTime.GetCurrentCalendarTime：" .. calText
    local gameText = hasText(t.gameHas, t.gameOk, t.gameErr)
    if t.gameH and t.gameM then gameText = gameText .. string.format("，回傳 %02d:%02d", t.gameH, t.gameM) end
    out[#out + 1] = "Q1 GetGameTime：" .. gameText
    local u = t.utcT
    out[#out + 1] = "GetServerTime：" .. hasText(t.serverHas, t.serverOk) .. (t.server and string.format("，%d（UTC %s）",
        t.server, u and string.format("%d-%02d-%02d 星期%s %02d:%02d", u.year, u.month, u.day, W[u.wday] or "?", u.hour, u.min)
        or "?") or "")
    local pc = t.pcT
    out[#out + 1] = "這台電腦的時鐘：" .. (pc and string.format("%d-%02d-%02d 星期%s %02d:%02d", pc.year, pc.month, pc.day,
        W[pc.wday] or "?", pc.hour, pc.min) or "?") .. "（比 UTC " .. Live.gapText(pc and t.pcUtcT
        and Live.minuteGap(pc.hour, pc.min, t.pcUtcT.hour, t.pcUtcT.min)) .. "）"
    local gc = t.cal and u and Live.minuteGap(t.cal.hour, t.cal.minute, u.hour, u.min)
    local gg = t.gameH and u and Live.minuteGap(t.gameH, t.gameM, u.hour, u.min)
    out[#out + 1] = "Q2 行事曆時間比 UTC：" .. Live.gapText(gc)
    out[#out + 1] = "Q2 遊戲時間比 UTC：" .. Live.gapText(gg)
    local both = t.cal and t.gameH and Live.minuteGap(t.cal.hour, t.cal.minute, t.gameH, t.gameM)
    out[#out + 1] = "Q2 行事曆與遊戲時間：" .. (both == nil and "算不出來" or both == 0 and "分鐘一樣"
        or ("差 " .. Live.gapText(both)))
    out[#out + 1] = "把電腦時區改成別的、重開遊戲後再按一次「讀取」，看行事曆與遊戲時間有沒有跟著變。"
    return string.format("伺服器時間：%s 讀取｜用戶端 %s", when(t.at), tostring(t.build)), out
end

Live.LINES = { comm = Live.commLines, adv = Live.advLines, layer = Live.layerLines, fire = Live.fireLines,
    raid = Live.raidLines, party = Live.partyLines, locks = Live.locksLines, loot = Live.lootLines,
    time = Live.timeLines } -- GF-056-A

function Live.sectionText(sec, all)
    local fn = Live.LINES[sec]
    local ok, big, lines = pcall(fn, all)
    if not ok then return "讀取失敗：" .. errText(big) end
    return big .. "\n" .. table.concat(lines, "\n")
end

-- The whole copy text: what 總控 reads (the same values are in the saved file).
function Live.text()
    local out = { string.format("GFTK-PROBE2 schema %d｜工具箱 %s｜用戶端 %s", Live.SCHEMA, tostring(ns.VERSION), buildText()), Probe.iconLine() }
    for _, sec in ipairs(Live.SECTIONS) do out[#out + 1] = Live.sectionText(sec, true) end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local UI = {}
Live.ui = UI
UI.WINDOW_NAME = "GreenFangToolkit_ProbeLiveWindow"
UI.WIDTH, UI.HEIGHT, UI.BODY_W, UI.GAP = 720, 700, 640, 16
UI.SCROLL_TOP = 124 -- GF-026-A A2: under the note and the faction / picture line (was 84)
UI.CLEAR_LABEL = "清除紀錄"
UI.CLEAR_TIP = "清除探測紀錄：先停止所有探測、離開探測頻道，再刪掉這台電腦存的探測結果。按下去會先問一次。"
UI.NOTE = "這頁只讀遊戲資訊、只存在這台電腦，不分享、不上傳。每段按「開始」，結果直接寫在下面，截圖即可。"
UI.WHY = { combat = "戰鬥中不能開始，脫離戰鬥再按。", instance = "副本裡不測通訊，出副本再按。",
    running = "已經在測了。", nodb = "存檔還沒載入，等一下再按。", idle = "請先按「開始」。",
    nochannel = "頻道還沒加好，過兩秒再按一次。", target = "請先選取另一位玩家。",
    raid = "要在團隊裡才能測分組。", member = "團隊名單裡找不到這個人。", nomove = "請先按「移動目標」。" }
local window
local blocks = {}
UI.notes = {}

local function say(sec, why)
    UI.notes[sec] = why and UI.WHY[why] or nil
    changed()
end
local function run(sec, fn)
    return function()
        local r, why = fn()
        say(sec, (r == nil or r == false) and why or nil)
        UI.refresh()
    end
end
local function toggle(sec, fn)
    return function()
        local r, why = fn(not active[sec])
        say(sec, r == nil and why or nil)
        UI.refresh()
    end
end
local function copy(sec) return function() Probe.showCopy(Live.sectionText(sec, true)) end end

UI.SECTIONS = {
    { key = "comm", title = "外包通訊（喊、隱藏頻道、密語）", buttons = {
        { "開始", run("comm", Live.startComm) },
        { "頻道送", run("comm", Live.channelClick) },
        { "接收", run("comm", Live.startReceive) },
        { "停止", run("comm", function() Live.stopComm(); Live.stopReceive(nil); return true end) },
        { "複製", copy("comm") } } },
    { key = "adv", title = "冒險訊號（首領、任務）", toggle = Live.setAdv },
    { key = "layer", title = "位面（NPC 的區域代號）", toggle = Live.setLayer },
    { key = "fire", title = "營火法術（套件、法術編號）", toggle = Live.setFire },
    -- GF-028-B: 團本探測 (GF-028-A §11.3 P1–P7)
    { key = "raid", title = "團本首領（P1 地圖與首領編號、P2 首領戰中聊天鎖定）", toggle = Live.setRaid },
    { key = "party", title = "隊伍邀請（P3，要兩個帳號）", buttons = {
        { "開始", run("party", function() return Live.setParty(true) end) },
        { "邀請目標", run("party", Live.inviteTarget) },
        { "轉團隊", run("party", Live.convertToRaid) },
        { "讀名單", run("party", Live.readRoster) },
        { "移動目標", run("party", Live.moveTarget) },
        { "移回", run("party", Live.moveBack) },
        { "停止", run("party", function() Live.setParty(false); return true end) },
        { "複製", copy("party") } } },
    { key = "locks", title = "副本鎖定（P4）", buttons = {
        { "讀取", run("locks", Live.readLocks) },
        { "複製", copy("locks") } } },
    { key = "loot", title = "分裝訊息（P5 拾取、P6 擲骰、P7 分裝方式）", toggle = Live.setLoot },
    -- GF-056-A: 團本意願的時間 (GF-054-A §6 1A 探測)
    { key = "time", title = "伺服器時間（團本意願 Q1、Q2）", buttons = {
        { "讀取", run("time", Live.readTime) },
        { "複製", copy("time") } } },
}

local function button(parent, text, fn)
    return ns.OrdersUI.textButton(parent, text, fn)
end

function UI.layout()
    if not window then return 0 end
    local y = 0
    for _, b in ipairs(blocks) do
        b.head:ClearAllPoints(); b.head:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, -y)
        y = y + 26
        local x = 0
        for _, btn in ipairs(b.buttons) do
            btn:ClearAllPoints(); btn:SetPoint("TOPLEFT", window.content, "TOPLEFT", x, -y)
            x = x + btn.gfWidth + 8
        end
        y = y + ns.BUTTON_H + 8
        b.big:ClearAllPoints(); b.big:SetPoint("TOPLEFT", window.content, "TOPLEFT", 4, -y)
        local hb = ns.textHeight(b.big, UI.BODY_W)
        b.big:SetHeight(hb)
        y = y + hb + 4
        b.body:ClearAllPoints(); b.body:SetPoint("TOPLEFT", window.content, "TOPLEFT", 8, -y)
        local h = ns.textHeight(b.body, UI.BODY_W - 8)
        b.body:SetHeight(h)
        y = y + h + UI.GAP
    end
    window.content:SetHeight(math.max(1, y))
    return y
end

function UI.refresh()
    if not (window and window:IsShown()) then return end
    if ns.inCombat() then -- not drawn in combat; looked at again after it
        if not UI.waiting then
            UI.waiting = true
            ns.after(3, function() UI.waiting = false; UI.refresh() end)
        end
        return
    end
    if window.note then window.note:SetText(UI.NOTE .. "\n" .. Probe.iconLine()) end -- GF-026-A A2
    for _, b in ipairs(blocks) do
        local fn = Live.LINES[b.key]
        local ok, big, lines = pcall(fn)
        if not ok then big, lines = "讀取失敗", { errText(big) } end
        b.big:SetText(big)
        local note = UI.notes[b.key]
        if note then table.insert(lines, 1, "提醒：" .. note) end
        b.body:SetText(table.concat(lines, "\n"))
        if b.toggle then b.toggle:SetText(active[b.key] and "停止" or "開始") end
    end
    UI.layout()
end

local function create()
    if window then return window end
    local f = ns.popupWindow(UI.WINDOW_NAME, UI.WIDTH, UI.HEIGHT)
    ns.Theme.formPanel(f)
    f.gfEscLevel = ns.ESC_LEVEL.popup -- ESC closes this before 同步與診斷 under it
    f:SetPoint("CENTER", 20, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if f.TitleText then f.TitleText:SetText(ns.Themes.name() .. "｜探測") end
    f.note = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -38)
    f.note:SetWidth(UI.WIDTH - 40)
    f.note:SetJustifyH("LEFT")
    if f.note.SetWordWrap then f.note:SetWordWrap(true) end
    f.note:SetText(UI.NOTE .. "\n" .. Probe.iconLine())
    local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -UI.SCROLL_TOP)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -40, 60)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.BODY_W + 10, 1)
    scroll:SetScrollChild(content)
    f.scroll, f.content = scroll, content
    for _, sec in ipairs(UI.SECTIONS) do
        local b = { key = sec.key, buttons = {} }
        b.head = content:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        b.head:SetJustifyH("LEFT")
        b.head:SetText(sec.title)
        if sec.toggle then
            b.toggle = button(content, "開始", toggle(sec.key, sec.toggle))
            b.buttons[1] = b.toggle
            b.buttons[2] = button(content, "複製", copy(sec.key))
        else
            for _, it in ipairs(sec.buttons) do b.buttons[#b.buttons + 1] = button(content, it[1], it[2]) end
        end
        b.big = content:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT)
        b.big:SetWidth(UI.BODY_W)
        b.big:SetJustifyH("LEFT")
        if b.big.SetWordWrap then b.big:SetWordWrap(true) end
        b.body = content:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        b.body:SetWidth(UI.BODY_W - 8)
        b.body:SetJustifyH("LEFT")
        if b.body.SetJustifyV then b.body:SetJustifyV("TOP") end
        if b.body.SetWordWrap then b.body:SetWordWrap(true) end
        blocks[#blocks + 1] = b
    end
    -- [全部複製] [清除紀錄] ... [關閉]
    local x = 20
    UI.copyAllButton = button(f, "全部複製", function() Probe.showCopy(Live.text()) end)
    UI.copyAllButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 16)
    x = x + UI.copyAllButton.gfWidth + 10
    UI.clearButton = button(f, UI.CLEAR_LABEL, function() UI.askClear() end)
    UI.clearButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 16)
    UI.clearButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(UI.CLEAR_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    UI.clearButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.closeButton = button(f, "關閉", function() f:Hide() end)
    UI.closeButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:HookScript("OnShow", UI.refresh)
    f:Hide()
    window = f
    return f
end

function UI.askClear()
    local text = "清除探測紀錄？會先停止所有探測、離開探測頻道，再刪掉這台電腦存的探測結果。"
    local G = ns.GuildAdmin
    local shown = G and G.confirm and G.confirm(text, function() Live.clear(); UI.notes = {}; UI.refresh() end)
    if shown then return shown end
    Live.clear(); UI.notes = {}; UI.refresh()
    return nil
end

function UI.open()
    local w = create()
    if w:IsShown() then UI.refresh() else w:Show() end
    return w
end
function UI.isShown() return window ~= nil and window:IsShown() end
function UI.window() return window end
function UI.blocks() return blocks end

-- 同步與診斷's 功能探測 line points to the button.
do
    local diagText = Probe.diagText
    function Probe.diagText(...)
        local s = diagText(...)
        local on = {}
        for _, sec in ipairs(Live.SECTIONS) do
            if (sec == "comm" and (mem.comm or mem.rx)) or (sec ~= "comm" and active[sec]) then
                on[#on + 1] = ({ comm = "外包通訊", adv = "冒險訊號", layer = "位面", fire = "營火法術", raid = "團本首領",
                    party = "隊伍邀請", locks = "副本鎖定", loot = "分裝訊息", time = "伺服器時間" })[sec]
            end
        end
        return s .. "\n按左下「探測」：外包通訊、冒險訊號、位面、營火法術、團本（只存在這台電腦）"
            .. (#on > 0 and ("｜開著：" .. table.concat(on, "、")) or "｜都關著")
    end
end
