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
    for _, id in ipairs(I.PORTRAIT_FEMALE_RACES) do out["race" .. id] = I.raceFile(id) or "nil" end
    for _, sex in ipairs({ I.SEX_MALE, I.SEX_FEMALE }) do
        for _, name in ipairs(I.portraitAtlases(sex)) do out[name] = I.atlasExists(name) and "yes" or "no" end
    end
    return out
end
Probe.portraits = portraits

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
    for _, name in ipairs({ "talents", "inspect", "questLog", "professions", "mail", "bank", "portraits" }) do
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
        if f.TitleText then f.TitleText:SetText("綠皮冒險工具箱｜探測結果") end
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
    local gs = state == "target" and "在綠皮公會裡" or state == "loading" and "公會資料載入中"
        or state == "other" and "在別的公會" or "不在公會"
    local blocked = (ah.blocked or 0) > 0 and string.format("｜開啟被擋下 %d 次（%s）", ah.blocked,
        ah.blockedState == "loading" and "公會資料載入中" or "不在綠皮公會") or ""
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
