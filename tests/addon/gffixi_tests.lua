-- GF-FIX-I: the owner's 0.16.51 report 「調度所的收集組篩選器無法用」. With
-- 自動集料 off, Supply.activeRules() is empty, so 收集組 was grey with only
-- 全部. Owner 2026-12-07: 收集組 is a filter of 調貨看板 and lists the guild's
-- enabled rules whether 自動集料 is on or off (an experimental rule only after
-- the player's own 試用). The filter itself reads rule.items (the rule's own
-- data), not the automatic collection. Offline only; made-up names only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function page(n) return 2724 + n end
    local CLOTH = 990901 -- an item in no rule

    local G
    local function installGame()
        G = { items = { [CLOTH] = { name = "測試布" } } }
        for n = 1, 27 do G.items[page(n)] = { name = "荊棘谷的青山第" .. n .. "頁" } end
        C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end }
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 20 or 0 end,
            GetContainerItemInfo = function() return nil end,
        }
        GetItemInfo = function(id)
            local it = G.items[id]
            if not it then return nil end
            return it.name, "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. it.name .. "]|h|r", 1, 1, 1, "", "", 20, "", 134939, 0, 15, 0, 0
        end
        C_Item = {
            GetItemIconByID = function(id) return G.items[id] and 134939 or nil end,
            GetItemNameByID = function(id) return G.items[id] and G.items[id].name or nil end,
            RequestLoadItemDataByID = function() end,
        }
        ChatFrame_SendTellWithMessage = function() end
    end
    local function removeGame()
        C_QuestLog, C_Container, GetItemInfo, C_Item, ChatFrame_SendTellWithMessage = nil, nil, nil, nil, nil
    end
    local function done(fn) return function() local okRun, err = pcall(fn); removeGame(); if not okRun then error(err, 0) end end end

    -- A player who turned 自動集料 off (the owner's saved supply.auto = false).
    local function loginAutoOff()
        wow.reset()
        installGame()
        local ns = wow.loadAddon(ADDON_DIR)
        ns.Share.rand = function(a) return a end
        ns.Supply.rand = function(a) return a end
        ns.Supply.resetSession(); ns.SupplyListings.resetSession()
        if ns.Supply.db() then ns.Supply.db().auto = false end
        wow.fire("PLAYER_LOGIN")
        wow.fire("PLAYER_ENTERING_WORLD")
        wow.advance(40)
        wow.state.sent = {}
        return ns
    end
    local function ids(UI)
        local out = {}
        for _, d in ipairs(UI.state.items) do out[#out + 1] = d.itemID end
        table.sort(out)
        return table.concat(out, ",")
    end

    test("GF-FIX-I 收集組 with 自動集料 off: lists the enabled rules, can be pressed, filters by the rule", done(function()
        local ns = loginAutoOff()
        local S, Rules, UI = ns.Supply, ns.SupplyRules, ns.SupplyUI
        eq(S.autoOn(), false, "自動集料 off")
        eq(#S.activeRules(), 0, "no rule collects (the automatic collection is untouched)")
        local enabled = Rules.active(false)
        ok(#enabled > 0, "the guild has enabled rules")
        eq(#S.boardRules(), #enabled, "the board's rules are the enabled ones")
        -- Two manual needs: one in 荊棘谷書頁, one in no rule.
        local L = ns.SupplyListings
        ok(L.create({ direction = "need", itemID = page(1), quantity = 1, days = 14, note = "", category = "other" }), "a page need")
        ok(L.create({ direction = "need", itemID = CLOTH, quantity = 2, days = 14, note = "", category = "other" }), "a cloth need")
        ns.Framework.open("supply")
        UI.setTab("guild")
        UI.refresh()
        -- The menu: 全部, then every enabled rule.
        local opts = UI.groupOptions()
        eq(#opts, 1 + #enabled, "全部 and the enabled rules")
        eq(opts[1].text, "全部", "全部 first")
        local found
        for _, o in ipairs(opts) do if o.value == "green_hills_pages" then found = o end end
        ok(found, "荊棘谷書頁 is in the menu")
        -- drawFilters leaves the button pressable.
        ok(UI.groupButton:IsShown(), "收集組 on 調貨看板")
        ok(not UI.groupButton.disabled, "not grey with 自動集料 off")
        eq(ids(UI), page(1) .. "," .. CLOTH, "全部: both needs")
        -- Choosing it filters (rule.items, not the automatic collection).
        ok(UI.setGroup("green_hills_pages"), "chosen")
        eq(UI.groupRule() and UI.groupRule().collectionID, "green_hills_pages", "the chosen rule")
        eq(ids(UI), tostring(page(1)), "only the page")
        -- A refresh keeps it (drawFilters no longer drops it as inactive).
        UI.refresh()
        eq(UI.state.group, "green_hills_pages", "still chosen after a refresh")
        eq(ids(UI), tostring(page(1)), "still only the page")
        -- Undo: back to 全部 shows everything again.
        UI.setGroup(nil)
        eq(ids(UI), page(1) .. "," .. CLOTH, "全部 again")
        -- Turning 自動集料 on and off does not move the filter.
        UI.setGroup("green_hills_pages")
        S.setAuto(true); UI.refresh()
        eq(UI.state.group, "green_hills_pages", "kept with 自動集料 on")
        S.setAuto(false); UI.refresh()
        eq(UI.state.group, "green_hills_pages", "kept with 自動集料 off again")
        ok(not UI.groupButton.disabled, "still pressable")
    end))

    test("GF-FIX-I 收集組: an experimental rule only after the player's 試用; no enabled rule = grey", done(function()
        local ns = loginAutoOff()
        local S, Rules, UI = ns.Supply, ns.SupplyRules, ns.SupplyUI
        local x = { collectionID = "x_exp", num = 95, rulesVersion = 1, state = "experimental", title = "測試試用組",
            chapters = { { questID = 1, title = "x", list = { { itemID = 990950, need = 1 } } } } }
        Rules.list[#Rules.list + 1] = x
        Rules.validate()
        ok(x.usable, "the experimental rule is valid")
        local n = #Rules.active(false)
        ns.Framework.open("supply")
        UI.setTab("guild")
        eq(#UI.groupOptions(), 1 + n, "experimental left out without 試用")
        S.db().auto = true
        eq(#UI.groupOptions(), 2 + n, "experimental in after 試用")
        S.db().auto = false
        -- No enabled rule at all: grey, only 全部, a chosen group falls back to 全部.
        UI.setGroup("green_hills_pages")
        local saved = {}
        for i, r in ipairs(Rules.list) do saved[i] = r.state; r.state = "disabled" end
        UI.refresh()
        eq(#UI.groupOptions(), 1, "only 全部")
        ok(UI.groupButton.disabled, "grey")
        eq(UI.state.group, nil, "back to 全部")
        for i, r in ipairs(Rules.list) do r.state = saved[i] end
        table.remove(Rules.list); Rules.validate()
    end))
end
