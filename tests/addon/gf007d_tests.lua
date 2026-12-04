-- GF-007-D 野外營地「營地物品對照」 (owner's in-game screenshot, 0.16.32:
-- 「重疊，且我覺得最好有圖示?」). In both views (first tier, all three) no
-- head or name wraps or is cut, nothing overlaps, everything stays inside
-- the panel and the three notes stay under the table; with our names (the
-- longest: 9 characters) and with the game's (the screenshot's, up to 7).
-- Every object has an icon from its spell (the question mark while the
-- client has none, filled in on a later redraw), the profession its own
-- icon, and the game's spell tooltip on the mouse. Offline only.
--
-- Why the old layout tests did not see it: the camp page is in none of them,
-- and their rectangle check (layout_tests.lua) takes a fixed-width text as
-- one line of its natural width: a text that wraps is never a second line
-- there, and one that runs into empty space overlaps nothing. Here a fixed
-- width that is narrower than the text fails by itself (the mock's widths:
-- 16 px a Chinese character, 8 a digit, at the toolkit's 16 px fonts).

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    -- The game's names in the owner's screenshot (zhTW client, 0.16.32), by spell.
    local GAME_NAMES = {
        [1230564] = "法力井", [1263005] = "發酵罐", [1263078] = "鍊金實驗室",
        [1230171] = "砂輪", [1263041] = "鐵砧", [1263073] = "主熔爐",
        [1230643] = "附魔魯特琴", [1263056] = "秘法回收機", [1263082] = "秘法熔爐",
        [1230656] = "材料機器人", [1263034] = "修理機器人", [1263083] = "叛亂者的工作臺",
        [1230117] = "急救箱", [1262996] = "毒素研究區", [1263001] = "瘟疫醫生實驗室",
        [1229745] = "魚缸", [1262990] = "釣魚架", [1262998] = "釣魚小屋",
        [1229705] = "薰香蠟燭", [1262980] = "溫室", [1263070] = "種子雜交機",
        [1229432] = "營地帳篷", [1263031] = "製皮架", [1263079] = "縫紉機",
        [1230161] = "磁石", [1262975] = "奇石園", [1263071] = "熔岩鑄造場",
        [1229517] = "營地椅子", [1262985] = "野外指南", [1262982] = "陷捕者的工作臺",
        [1263425] = "陣營旗幟", [1263032] = "紡車", [1263080] = "織布機",
        [1229737] = "基礎營火", [1262978] = "餅乾之宴", [1263067] = "鐵爐",
    }
    local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

    local function login()
        wow.reset()
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local function openPage(ns, wide)
        ns.Framework.open("camp")
        if (ns.CampUI.wide and true or false) ~= (wide and true or false) then wow.click(ns.CampUI.widgets.more) end
        eq(ns.CampUI.wide and true or false, wide and true or false, "the view")
        return ns.CampUI.widgets
    end
    -- The game gives its names (and keeps the mock's other answers).
    local function gameNames(ns)
        local old = C_Spell.GetSpellName
        C_Spell.GetSpellName = function(id) return GAME_NAMES[id] or old(id) end
        ns.CampData.resetNames()
    end

    local function shown(o)
        while o do
            if o._shown == false then return false end
            o = o._parent
        end
        return true
    end
    local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function fontSize(fs)
        local f = fs._font
        local obj = type(f) == "string" and rawget(_G, f) or f
        return type(obj) == "table" and obj._fontSize or 16
    end
    -- A part's rectangle in the panel (left, top, right, bottom; y down), from
    -- its anchor to the panel. A text takes the width it needs, not the one it
    -- is given; one line per line break, 20 px each.
    local function rect(o, panel)
        local pt = o._points and o._points[#o._points]
        if not pt or pt[2] ~= panel then return nil end
        local w, h = o._w or 0, o._h or 0
        if o._kind == "FontString" then
            w, h = 0, 0
            for line in (tostring(o._text or "") .. "\n"):gmatch("(.-)\n") do
                w = math.max(w, wow.textWidth(line, o._font))
                h = h + (h == 0 and fontSize(o) or 20)
            end
        end
        local x, y = pt[4] or 0, -(pt[5] or 0)
        local ax = pt[3] == "TOPRIGHT" and panel._w or 0
        local left = ax + x
        if pt[1] == "TOPRIGHT" then left = left - w end
        return { l = left, t = y, r = left + w, b = y + h, o = o }
    end
    local function nameOf(o) return o._kind == "FontString" and plain(o._text) or (o._texture and ("icon " .. tostring(o._texture))) or o._kind end

    -- Everything of the table that is drawn now.
    local function tableParts(ns)
        local wd, p = ns.CampUI.widgets, ns.CampUI.widgets.tableHead._parent
        local list = { wd.tableHead, wd.more, wd.note }
        for _, h in ipairs(wd.heads) do list[#list + 1] = h end
        for i = 1, #wd.cells do
            for j = 1, #wd.cells[i] do
                list[#list + 1] = wd.cells[i][j]
                list[#list + 1] = wd.icons and wd.icons[i][j] or nil -- 0.16.32 had none
            end
        end
        local out = {}
        for _, o in ipairs(list) do
            if shown(o) and not (o._kind == "FontString" and plain(o._text) == "") then
                local r = rect(o, p)
                ok(r ~= nil, "a part with a place: " .. nameOf(o))
                out[#out + 1] = r
            end
        end
        return out, p
    end

    local function checkLayout(ns, what)
        local wd = ns.CampUI.widgets
        local parts, p = tableParts(ns)
        local F = ns.Framework
        -- One line, never cut: a head or a cell's fixed width holds its whole text.
        local cut = {}
        local texts = {}
        for _, h in ipairs(wd.heads) do texts[#texts + 1] = h end
        for i = 1, #wd.cells do for j = 1, #wd.cells[i] do texts[#texts + 1] = wd.cells[i][j] end end
        for _, fs in ipairs(texts) do
            if plain(fs._text) ~= "" then
                if fs._wordWrap ~= false then cut[#cut + 1] = plain(fs._text) .. " (wraps)" end
                if fs:IsTruncated() then
                    cut[#cut + 1] = string.format("%s (%d px > %s)", plain(fs._text), wow.textWidth(fs._text, fs._font), tostring(fs._fixedWidth))
                end
            end
        end
        eq(table.concat(cut, ", "), "", what .. ": every head and name on one line, whole")
        -- Nothing overlaps.
        local hits = {}
        for a = 1, #parts do
            for b = a + 1, #parts do
                local A, B = parts[a], parts[b]
                if A.l < B.r - 1 and B.l < A.r - 1 and A.t < B.b - 1 and B.t < A.b - 1 then
                    hits[#hits + 1] = nameOf(A.o) .. " × " .. nameOf(B.o)
                end
            end
        end
        eq(table.concat(hits, " | "), "", what .. ": nothing overlaps")
        -- Inside the panel, right of the left column, the notes under the table.
        local out = {}
        local lastRow = 0
        for _, r in ipairs(parts) do
            if r.l < ns.CampUI.TABLE_X - 1 or r.r > F.PANEL_WIDTH or r.t < 0 or r.b > F.PANEL_HEIGHT then out[#out + 1] = nameOf(r.o) end
            if r.o ~= wd.note then lastRow = math.max(lastRow, r.b) end
        end
        eq(table.concat(out, ", "), "", what .. ": inside the panel, right of 我的營火／會友的營火")
        local note = rect(wd.note, p)
        ok(note.t >= lastRow, what .. ": the notes under the table (" .. note.t .. " >= " .. lastRow .. ")")
        -- The left column ends before the table.
        local left = { wd.mineHead, wd.mine, wd.friendsHead, wd.empty }
        for _, r in ipairs(wd.rows) do left[#left + 1] = r end
        for _, o in ipairs(left) do
            local x = o._points[#o._points][4] or 0
            local w = o._kind == "FontString" and o._fixedWidth or o._w
            ok(x + w <= ns.CampUI.TABLE_X, what .. ": the left column ends before the table")
        end
        return #parts
    end

    test("gf007d GF-007-D 1 the object table, first tier and all three: one line each, nothing overlaps, inside the panel", function()
        local ns = login()
        openPage(ns, false)
        ok(checkLayout(ns, "first tier, our names") >= 12 * 4, "parts measured")
        openPage(ns, true)
        ok(checkLayout(ns, "all three, our names") >= 12 * 5, "parts measured")
        eq(ns.CampUI.widgets.heads[4]:GetText(), "第三階（300）", "the third tier's head")
        -- The longest of our names (9 characters) is there, whole.
        local longest = ""
        for _, row in ipairs(ns.CampUI.widgets.cells) do
            for _, fs in ipairs(row) do if #fs:GetText() > #longest then longest = fs:GetText() end end
        end
        eq(longest, "無政府主義者工作台", "our longest name")
        -- The game's names (the screenshot's): 「叛亂者的工作臺」 and the others of 7.
        gameNames(ns)
        ns.CampUI.refresh()
        eq(ns.CampUI.widgets.cells[4][4]:GetText(), "叛亂者的工作臺", "the game's name")
        checkLayout(ns, "all three, the game's names")
        wow.click(ns.CampUI.widgets.more)
        checkLayout(ns, "first tier, the game's names")
    end)

    test("gf007d GF-007-D 2 an icon before every object (its spell's), the profession's before its name", function()
        local ns = login()
        local asked = 0
        C_Spell.GetSpellTexture = function(id) asked = asked + 1; return 100000 + id % 100000 end
        local wd = openPage(ns, true)
        local D = ns.CampData
        for i, p in ipairs(D.PROFESSIONS) do
            local prof = wd.icons[i][1]
            ok(shown(prof) and prof._texture == ns.Icons.professionIcon(p.prof), p.prof .. ": the profession's icon")
            for tier = 1, 3 do
                local tex, fs = wd.icons[i][tier + 1], wd.cells[i][tier + 1]
                local spell = D.tierSpell(p.tiers[tier]) -- GF-007-G: the Horde banner for a Horde player
                ok(shown(tex), p.prof .. " " .. tier .. ": an icon")
                eq(tex._texture, 100000 + spell % 100000, p.prof .. " " .. tier .. ": its spell's icon")
                local ti, tt = tex._points[#tex._points], fs._points[#fs._points]
                eq(tt[4], ti[4] + ns.CampUI.ICON + ns.CampUI.ICON_GAP, p.prof .. " " .. tier .. ": the name after the icon")
            end
        end
        -- First tier: the icon on 物品 only; 效果／學習 have none and start at the column's edge.
        wow.click(wd.more)
        for i = 1, #D.PROFESSIONS do
            ok(shown(wd.icons[i][2]), "first tier: 物品 has an icon")
            ok(not shown(wd.icons[i][3]) and not shown(wd.icons[i][4]), "first tier: 效果／學習 have none")
            eq(wd.cells[i][3]._points[#wd.cells[i][3]._points][4], ns.CampUI.column(3), "效果 at the column's edge")
        end
        -- Known icons are kept: a redraw asks the client nothing again.
        local before = asked
        ns.CampUI.refresh()
        wow.click(wd.more)
        eq(asked, before, "no new GetSpellTexture calls for known icons")
    end)

    test("gf007d GF-007-D 3 no icon from the client: the question mark in its place, the right one on a later redraw", function()
        local ns = login()
        -- No GetSpellTexture at all: question marks, no error.
        C_Spell.GetSpellTexture = nil
        local wd = openPage(ns, true)
        for i = 1, #ns.CampData.PROFESSIONS do
            for j = 2, 4 do
                ok(shown(wd.icons[i][j]) and wd.icons[i][j]._texture == QUESTION, "the question mark " .. i .. "," .. j)
            end
        end
        checkLayout(ns, "question marks")
        -- One spell not loaded yet (nil), one wrong answer (0): question marks, then filled in.
        local ready = false
        C_Spell.GetSpellTexture = function(id)
            if id == 1263083 and not ready then return nil end
            if id == 1263001 and not ready then return 0 end
            return 7000 + id % 1000
        end
        ns.CampUI.refresh()
        eq(wd.icons[4][4]._texture, QUESTION, "工程學 3: not loaded, the question mark")
        eq(wd.icons[5][4]._texture, QUESTION, "急救 3: a wrong answer, the question mark")
        eq(wd.icons[4][3]._texture, 7000 + 1263034 % 1000, "the others have theirs")
        ready = true
        wow.advance(61) -- the page's own minute redraw (no event, no timer of its own)
        eq(wd.icons[4][4]._texture, 7000 + 1263083 % 1000, "filled in on the next redraw")
        eq(wd.icons[5][4]._texture, 7000 + 1263001 % 1000, "filled in on the next redraw")
        -- A texture the client does not have: the question mark, never an empty frame.
        ns.CampUI.resetIcons()
        wow.state.missingFiles = { [7000 + 1263067 % 1000] = true }
        ns.CampUI.refresh()
        eq(wd.icons[12][4]._texture, QUESTION, "a file the client does not have: the question mark")
        ok(shown(wd.icons[12][4]), "still shown")
        -- The old global function when C_Spell has none.
        ns.CampUI.resetIcons()
        wow.state.missingFiles = nil
        C_Spell.GetSpellTexture = nil
        GetSpellTexture = function(id) return 9000 + id % 1000 end
        ns.CampUI.refresh()
        eq(wd.icons[1][2]._texture, 9000 + 1230564 % 1000, "GetSpellTexture without C_Spell's")
        GetSpellTexture = nil
    end)

    test("gf007d GF-007-D 4 the mouse on an object: the game's spell tooltip; else its name", function()
        local ns = login()
        local wd = openPage(ns, true)
        local asked
        GameTooltip.SetSpellByID = function(self, id) asked = id end
        local hit = wd.hits[4][4]
        ok(shown(hit), "a mouse area on the object")
        hit._scripts.OnEnter(hit)
        eq(asked, 1263083, "the object's spell tooltip")
        hit._scripts.OnLeave(hit)
        GameTooltip.SetSpellByID = function() error("no spell tooltip here") end
        hit._scripts.OnEnter(hit)
        eq(GameTooltip._lines[1] and GameTooltip._lines[1].text, ns.CampData.nameOf(ns.CampData.BY_SPELL[1263083]), "else its name")
        -- First tier: no mouse area on 效果／學習.
        wow.click(wd.more)
        ok(shown(wd.hits[1][2]) and not shown(wd.hits[1][3]) and not shown(wd.hits[1][4]), "first tier: only 物品")
    end)
end
