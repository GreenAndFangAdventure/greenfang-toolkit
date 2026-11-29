-- GF-UI-W: owner on 0.16.29 (工匠配方 → 專業): 「全選，全部選應該是可以勾選看出」.
-- The 全選 line of every check-box drop-down (ns.multiChoiceButton: 工匠配方
-- 專業 / 會做的人, 冒險 區域, 會員名冊 專業 / 職業) now has a box like the
-- options under it: ticked when every option is on, empty otherwise. Clicked:
-- everything on; clicked again when everything is on: everything off.
-- 全不選 stays (one click from "some" to "none"). Offline, made-up options.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local OPTIONS = {
        { value = 186, text = "採礦" }, { value = 197, text = "裁縫" }, { value = 202, text = "工程學" },
        { value = 129, text = "急救" }, { value = 185, text = "烹飪" },
    }
    -- A drop-down like 工匠配方's 專業, and the list it filters.
    local function setup()
        local ns = login()
        local shown = {}
        local b
        b = ns.multiChoiceButton(UIParent, 130, 0, 0, function() return OPTIONS end, function()
            for k in pairs(shown) do shown[k] = nil end
            for _, o in ipairs(OPTIONS) do if b.isOn(o.value) then shown[#shown + 1] = o.text end end
        end, function(self)
            if not self.selected then return "全部專業" end
            return self.count() .. " 個專業"
        end)
        wow.click(b) -- the list open
        return ns, b, function() return table.concat(shown, ",") end
    end
    local function line(b, text)
        for _, it in ipairs(b.menu.items) do
            if it:IsShown() and it.label:GetText() == text then return it end
        end
    end
    local function ticked(it) return it.isOption and it.checked and it.check:IsShown() end
    local function empty(it) return it.isOption and not it.checked and it.check:IsShown() end

    test("GF-UI-W 1 全選 has a box like the options: ticked when every option is on", function()
        local ns, b = setup()
        ok(b.menu:IsShown(), "list open")
        local all = line(b, "全選")
        ok(all and ticked(all), "everything on (the default): 全選 ticked")
        eq(all.check._texture, line(b, "採礦").check._texture, "the same box as the options")
        eq(all.label._points[1][4], line(b, "採礦").label._points[1][4], "its name starts where the options' do")
        eq(all.check._points[1][4], line(b, "採礦").check._points[1][4], "its box sits where the options' do")
        ok(all.gfMenuHover, "lights under the mouse like the options")
        local none = line(b, "全不選")
        ok(none and not none.isOption and not none.check:IsShown(), "全不選 stays a plain line (no box)")
        local order = {}
        for _, it in ipairs(b.menu.items) do if it:IsShown() then order[#order + 1] = it.label:GetText() end end
        eq(table.concat(order, "|"), "全選|全不選|採礦|裁縫|工程學|急救|烹飪", "全選, 全不選, then the options")
    end)

    test("GF-UI-W 2 one option off: 全選 empty; ticked back: 全選 ticked again", function()
        local ns, b, shown = setup()
        wow.click(line(b, "工程學"))
        ok(b.menu:IsShown(), "still open")
        ok(empty(line(b, "全選")), "one off: 全選 empty")
        ok(empty(line(b, "工程學")), "工程學 empty")
        eq(shown(), "採礦,裁縫,急救,烹飪", "the list follows")
        eq(b:GetText(), "4 個專業", "the button follows")
        wow.click(line(b, "工程學"))
        ok(ticked(line(b, "全選")), "every one ticked by hand: 全選 ticked")
        eq(b.selected, nil, "stored as everything")
        eq(shown(), "採礦,裁縫,工程學,急救,烹飪", "all listed")
    end)

    test("GF-UI-W 3 全選 clicked when some are off: everything on", function()
        local ns, b, shown = setup()
        wow.click(line(b, "採礦")); wow.click(line(b, "烹飪"))
        eq(shown(), "裁縫,工程學,急救", "two off")
        wow.click(line(b, "全選"))
        ok(b.menu:IsShown(), "still open")
        ok(ticked(line(b, "全選")), "全選 ticked")
        for _, o in ipairs(OPTIONS) do ok(ticked(line(b, o.text)), o.text .. " ticked") end
        eq(shown(), "採礦,裁縫,工程學,急救,烹飪", "the list: everything")
        eq(b:GetText(), "全部專業", "the button: everything")
        -- From none, too.
        wow.click(line(b, "全不選"))
        eq(shown(), "", "全不選: nothing")
        ok(empty(line(b, "全選")), "全選 empty")
        wow.click(line(b, "全選"))
        eq(shown(), "採礦,裁縫,工程學,急救,烹飪", "全選 from none: everything")
    end)

    test("GF-UI-W 4 全選 clicked when everything is on: everything off", function()
        local ns, b, shown = setup()
        ok(ticked(line(b, "全選")), "everything on")
        wow.click(line(b, "全選"))
        ok(b.menu:IsShown(), "still open")
        ok(empty(line(b, "全選")), "全選 empty")
        for _, o in ipairs(OPTIONS) do ok(empty(line(b, o.text)), o.text .. " empty") end
        eq(shown(), "", "the list: nothing")
        eq(b:GetText(), "0 個專業", "the button: none")
        wow.click(line(b, "裁縫"))
        eq(shown(), "裁縫", "then one ticked: only it")
        ok(empty(line(b, "全選")), "全選 still empty")
        wow.click(line(b, "全選")); wow.click(line(b, "全選"))
        eq(shown(), "", "on, then off again")
    end)

    test("GF-UI-W 5 every check-box drop-down has the 全選 box (配方 專業 / 會做的人, 冒險 區域, 名冊 專業 / 職業)", function()
        local ns = login()
        local menus = {}
        ns.Framework.open("recipes")
        menus["配方 專業"] = ns.Recipes.skillChoice
        menus["配方 會做的人"] = ns.Recipes.whoChoice
        ns.Framework.open("roster")
        menus["名冊 專業"] = ns.UI.skillChoice
        menus["名冊 職業"] = ns.UI.classChoice
        ns.Framework.open("adventure")
        menus["冒險 區域"] = ns.AdventureUI and ns.AdventureUI.zoneButton
        for name, b in pairs(menus) do
            ok(b and b.toggleAll, name .. ": the shared drop-down")
            b.drawItems()
            local all = b.menu.items[1]
            eq(all.label:GetText(), "全選", name .. ": 全選 first")
            eq(all.isOption, true, name .. ": 全選 has a box")
            eq(all.checked, b.allOn(), name .. ": ticked = every option on")
            eq(b.menu.items[2].isOption, false, name .. ": 全不選 has none")
            ns.closeMenus()
        end
    end)
end
