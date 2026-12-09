-- GF-035-B (docs/contracts/cross-guild.md §7.1, lane D1): the fixed recipe
-- list RecipeList (RecipeListData.lua). Only the data and its lookups; the
-- bitmap and the sending are lane X6 / X0. Offline only: the list comes from
-- the Forever client's tables (wago.tools export), nothing checked in game.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function load()
        wow.reset()
        return wow.loadAddon(ADDON_DIR)
    end

    test("GF-035-B: every profession of Recipes.CRAFTS has a list, and only those", function()
        local ns = load()
        local D, RL = ns.RecipeListData, ns.RecipeList
        ok(D and RL, "RecipeListData and RecipeList loaded")
        for skill in pairs(ns.Recipes.CRAFTS) do
            ok(type(D.lists[skill]) == "table" and #D.lists[skill] > 0, "list for " .. skill)
        end
        for skill in pairs(D.lists) do ok(ns.Recipes.CRAFTS[skill], "no list outside CRAFTS: " .. skill) end
        local skills = RL.skills()
        eq(#skills, 9, "nine professions")
        for i = 2, #skills do ok(skills[i - 1] < skills[i], "skills() sorted") end
    end)

    test("GF-035-B: version, build and the counts of every version", function()
        local ns = load()
        local D, RL = ns.RecipeListData, ns.RecipeList
        ok(type(D.lv) == "number" and D.lv >= 1 and D.lv == math.floor(D.lv), "lv is a whole number >= 1")
        eq(RL.version, D.lv, "RecipeList.version")
        ok(type(D.build) == "string" and D.build:match("^1%.%d+%.%d+%.%d+$"), "client build recorded")
        for v = 1, D.lv do ok(type(D.n[v]) == "table", "counts of version " .. v) end
        for skill, list in pairs(D.lists) do
            eq(D.n[D.lv][skill], #list, "current count of " .. skill)
            local prev = 0
            for v = 1, D.lv do
                local c = D.n[v][skill] or 0
                ok(c >= prev and c <= #list, "counts only grow, " .. skill .. " v" .. v)
                prev = c
            end
        end
    end)

    test("GF-035-B: no profession lists an ID twice; IDs are whole positive numbers", function()
        local ns = load()
        local total = 0
        for skill, list in pairs(ns.RecipeListData.lists) do
            local seen = {}
            for i, id in ipairs(list) do
                ok(type(id) == "number" and id > 0 and id == math.floor(id), "ID " .. skill .. "#" .. i)
                ok(not seen[id], "duplicate " .. tostring(id) .. " in " .. skill)
                seen[id] = true
            end
            total = total + #list
        end
        ok(total > 1500, "about 2,000 recipes in all (" .. total .. ")")
    end)

    test("GF-035-B: index / idAt / size", function()
        local ns = load()
        local RL, D = ns.RecipeList, ns.RecipeListData
        for skill, list in pairs(D.lists) do
            for i, id in ipairs(list) do
                if RL.index(skill, id) ~= i then error("index of " .. id .. " in " .. skill) end
                if RL.idAt(skill, i) ~= id then error("idAt " .. i .. " in " .. skill) end
            end
            eq(RL.size(skill), #list, "size " .. skill)
            eq(RL.size(tostring(skill)), #list, "size takes a string skill")
            eq(RL.size(skill, D.lv), #list, "size at the current version")
            eq(RL.size(skill, 1), D.n[1][skill], "size at version 1")
            eq(RL.idAt(skill, #list + 1), nil, "past the end")
        end
        eq(RL.index(164, 2660), 1, "Rough Sharpening Stone is the first blacksmithing recipe")
        eq(RL.index("164", "2660"), 1, "strings work")
        eq(RL.index(164, 999999999), nil, "an ID not on the list")
        eq(RL.index(185, 2660), nil, "a recipe of another profession")
        eq(RL.index(356, 1), nil, "a profession without a list")
        eq(RL.index(nil, 2660), nil, "no skill")
        eq(RL.size(356), 0, "no list: size 0")
        eq(RL.size(164, D.lv + 1), 0, "an unknown newer version: 0")
        eq(RL.idAt(164, 0), nil, "place 0")
    end)

    test("GF-035-B: coverage of the recipes the AddOn already knows (camp objects, campfires, classic samples)", function()
        local ns = load()
        local RL, CD = ns.RecipeList, ns.CampData
        -- CampData's profession names -> skill line (only the CRAFTS ones;
        -- fishing, herbalism and skinning are not crafting professions here).
        local SKILL = { ["鍊金術"] = 171, ["鍛造"] = 164, ["附魔"] = 333, ["工程學"] = 202, ["急救"] = 129,
            ["製皮"] = 165, ["採礦"] = 186, ["裁縫"] = 197, ["烹飪"] = 185 }
        local known, missing = 0, {}
        local function check(skill, id)
            known = known + 1
            if not RL.index(skill, id) then missing[#missing + 1] = skill .. ":" .. id end
        end
        for _, p in ipairs(CD.PROFESSIONS) do
            local skill = SKILL[p.prof]
            if skill then
                for _, t in ipairs(p.tiers) do
                    check(skill, t[1])
                    if t.horde then check(skill, t.horde) end
                end
            end
        end
        for _, f in ipairs(CD.FIRES) do check(185, f.recipe) end
        -- Well-known 1.12 recipes, one or two per profession.
        local classic = { { 164, 2660 }, { 164, 16741 }, { 165, 2149 }, { 165, 19102 }, { 197, 2385 }, { 197, 18560 },
            { 202, 3918 }, { 202, 19830 }, { 171, 2329 }, { 171, 17635 }, { 333, 7418 }, { 333, 20025 },
            { 185, 2538 }, { 185, 18247 }, { 129, 3275 }, { 129, 18630 }, { 186, 2657 }, { 186, 16153 } }
        for _, c in ipairs(classic) do check(c[1], c[2]) end
        T.realPrint(string.format("     GF-035-B coverage: %d of %d known recipes on the list%s", known - #missing, known,
            #missing > 0 and (", missing " .. table.concat(missing, " ")) or ""))
        eq(#missing, 0, "every known recipe is on the list")
    end)

    test("GF-035-B: the data file is loaded, listed in the TOC once, and sends nothing", function()
        local f = assert(io.open(ADDON_DIR .. "/GreenFangToolkit.toc", "rb"))
        local toc = f:read("*a"); f:close()
        local _, count = toc:gsub("\nRecipeListData%.lua\r?\n", "")
        eq(count, 1, "RecipeListData.lua once in the TOC")
        local fh = assert(io.open(ADDON_DIR .. "/RecipeListData.lua", "rb"))
        local src = fh:read("*a"); fh:close()
        for _, word in ipairs({ "SendAddonMessage", "C_ChatInfo", "CreateFrame", "RegisterEvent", "C_Timer" }) do
            ok(not src:find(word, 1, true), "no " .. word)
        end
    end)
end
