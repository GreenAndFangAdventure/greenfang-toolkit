-- GF-TEST-L: layout checks the older tests could not make, on the 冒險指南
-- pages (睡袋路線 every step, 野外營地 its three blocks, both table views)
-- and, for the fit of fixed-width texts, every page of the window.
--
--   1. No two shown texts / buttons / icons of a page overlap, and none leaves
--      the panel (or the box it sits in). A text with a fixed width and word
--      wrap on takes as many lines as it needs (the client does; the older
--      rectangle checks always took one line).
--   2. A text that may not wrap (SetWordWrap(false), a button's words, a
--      text centred on a button) fits the width it is given; else the
--      client cuts it to "…".
--   3. Every button of the two guide pages takes a click at its middle (the
--      frame on top there, by strata / level / order, as in gfuiy_tests.lua).
--
-- Widths are the mock's (mock.lua textWidth: at the toolkit's 16 px fonts
-- 16 px a Chinese character, 8 px an ASCII one; GF-007-D compared that with
-- the owner's screenshot). What the mock cannot tell is listed in the notes
-- of GF-TEST-L (kerning, word wrap of Latin words, the client's line gap).
--
-- Problems found by these checks are not fixed here: they are KNOWN below,
-- printed on every run, and the test fails only on a problem not in the list
-- (or on a listed one that is gone: then take it out of the list).
-- Made-up names only; offline only.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR
    local say = T.realPrint or print

    ---------------------------------------------------------------------------
    -- Problems these checks found on 0.16.34 (GF-TEST-L), left for the owner
    -- to decide. Exact strings as the checks print them.
    ---------------------------------------------------------------------------
    -- Found on 0.16.34 and fixed in GF-TEST-L (owner 2026-12-01 「兩個都修」):
    -- (1) 野外營地「會友的營火」 a row's text (330 px, word wrap on) took two
    --     lines in its 32 px row (416 px of text) and the last ran into
    --     「另有 N 個」 -> one line now, cut on purpose (see CUT_OK);
    -- (2) 職工名冊 角色 cut 「名字-伺服器」 in 120 px -> my realm's members by
    --     name alone (UI.displayName); a long other-realm name is still cut.
    local KNOWN = {
    }
    -- One-line texts that may end in "…" on purpose: the full text is in
    -- their tooltip (each is checked by a test below). Printed as CUT-OK.
    local CUT_OK = {
        { why = "營地 member fire row (rowTip has names, map, time)",
          is = function(o) local r = o._parent; return r and r.fire ~= nil and r.text == o end },
        -- GF-007-E: the map name has a column of its own (rowTip has it whole);
        -- the time column is never on this list.
        { why = "營地 member fire row, map column (rowTip has the map)",
          is = function(o) local r = o._parent; return r and r.fire ~= nil and r.where == o end },
        -- GF-UI-Z: 角色 fits 8 full-width characters and a space; only a
        -- longer name (e.g. another realm's "名字-伺服器") is cut.
        { why = "名冊 角色 cell, past 8 characters (the roster card has the full name)",
          is = function(o) local r = o._parent; return r and r.cell ~= nil and r.cell.name == o end },
        -- GF-010-E: 主分身 window, a row's name (Alts.rowTip has the full name).
        { why = "主分身 row name (Alts.rowTip has the full name)",
          is = function(o) local r = o._parent; return r and r.b1 ~= nil and r.note ~= nil and r.name == o end },
        -- GF-010-E: a 主分身 notice: 「說是你的分身：」 first, a long name cut at its end (a click opens the page).
        { why = "主分身 notice (meaning first; the page has the full name)",
          is = function(o) local r = o._parent; return r and r.entry ~= nil and r.entry.module == "alts" and r.text == o end },
        -- GF-UI-Z: the notes columns are narrow; the roster card has each note whole.
        { why = "名冊 註記 cell (the roster card has the whole note)",
          is = function(o) local r = o._parent
              return r and r.cell ~= nil and (r.cell.note == o or r.cell.officerNote == o) end },
    }
    local cutSaid = {}
    local function cutOk(o)
        for _, c in ipairs(CUT_OK) do if c.is(o) then return c.why end end
    end
    local function known(list, what)
        local set, out, seen = {}, {}, {}
        for _, k in ipairs(KNOWN) do set[k] = true end
        for _, p in ipairs(list) do
            local key = what .. ": " .. p
            if set[key] then
                if not seen[key] then say("     KNOWN " .. key) end
            else
                out[#out + 1] = p
            end
            seen[key] = true
        end
        return out, seen
    end
    local everSeen = {}
    -- Compare the found problems with the known ones: a new one fails.
    local function report(list, what)
        local new, seen = known(list, what)
        for k in pairs(seen) do everSeen[k] = true end
        -- GFTESTL_LIST=1: print every new problem instead of failing (to write KNOWN).
        if os.getenv("GFTESTL_LIST") then for _, x in ipairs(new) do say("NEW " .. what .. ": " .. x) end return end
        eq(table.concat(new, " | "), "", what)
    end

    ---------------------------------------------------------------------------
    -- Geometry: a part's rectangle on the screen (y up, 1920 x 1080).
    ---------------------------------------------------------------------------
    local SW, SH = 1920, 1080
    local function plain(t) return (tostring(t or ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local function fontSize(font)
        local obj = type(font) == "string" and rawget(_G, font) or font
        if type(obj) == "table" and obj._fontSize then return obj._fontSize end
        local f = tostring(font or "")
        if f:find("Small") then return 13 end
        if f:find("Large") or f:find("Huge") then return 18 end
        return 15
    end
    -- One line's height and the step to the next (the client's line gap is
    -- not known offline: a fifth of the size, plus SetSpacing).
    local function lineStep(fs) return math.floor(fontSize(fs._font) * 1.2 + 0.5) + (fs._spacing or 0) end
    local function fixedOf(fs)
        local w = fs._fixedWidth
        if type(w) == "number" and w > 0 then return w end
    end
    local function wraps(fs) return fs._wordWrap ~= false end
    -- Lines of a text in a box of width w (nil: no box, one line per line break).
    local function lineCount(fs, w)
        local n = 0
        for line in (plain(fs._text) .. "\n"):gmatch("(.-)\n") do
            local need = wow.textWidth(line, fs._font)
            if w and wraps(fs) and need > w then n = n + math.ceil(need / w) else n = n + 1 end
        end
        if fs._maxLines and fs._maxLines > 0 then n = math.min(n, fs._maxLines) end
        return n
    end
    local function textWidthOf(fs)
        local w = 0
        for line in (plain(fs._text) .. "\n"):gmatch("(.-)\n") do w = math.max(w, wow.textWidth(line, fs._font)) end
        return w
    end

    local rectOf
    local function anchorXY(rel, relPoint, seen)
        local r = rectOf(rel, seen)
        if not r then return nil end
        relPoint = relPoint or "CENTER"
        local x = relPoint:find("LEFT") and r.l or relPoint:find("RIGHT") and r.r or (r.l + r.r) / 2
        local y = relPoint:find("TOP") and r.t or relPoint:find("BOTTOM") and r.b or (r.t + r.b) / 2
        return x, y
    end
    rectOf = function(f, seen)
        if f == UIParent then return { l = 0, r = SW, b = 0, t = SH } end
        if type(f) ~= "table" then return nil end
        seen = seen or {}
        if seen[f] then return nil end
        seen[f] = true
        local all = f._allPoints
        if all then
            local r = rectOf(all == true and f._parent or all, seen)
            seen[f] = nil
            return r
        end
        -- A scroll child without points sits at its scroll frame's top left.
        if f._scrollParent and not (f._points and f._points[1]) then
            local p = rectOf(f._scrollParent, seen)
            seen[f] = nil
            if not p then return nil end
            return { l = p.l, t = p.t, r = p.l + (f._w or 0), b = p.t - (f._h or 0) }
        end
        local pts = {}
        for _, p in ipairs(f._points or {}) do
            local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
            if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint end
            if type(rel) == "string" then rel = rawget(_G, rel) end
            pts[point] = { rel or f._parent or UIParent, relPoint or point, x or 0, y or 0 }
        end
        local l, r, t, b, cx, cy
        for point, p in pairs(pts) do
            local ax, ay = anchorXY(p[1], p[2], seen)
            if not ax then seen[f] = nil; return nil end
            ax, ay = ax + p[3], ay + p[4]
            if point:find("LEFT") then l = ax elseif point:find("RIGHT") then r = ax else cx = ax end
            if point:find("TOP") then t = ay elseif point:find("BOTTOM") then b = ay else cy = ay end
        end
        seen[f] = nil
        local w, h
        if f._kind == "FontString" then
            w = (l and r) and (r - l) or fixedOf(f) or textWidthOf(f)
            local box = (l and r) and (r - l) or fixedOf(f)
            local n = lineCount(f, box)
            h = fontSize(f._font) + (n - 1) * lineStep(f)
        else
            w, h = f._w or f._fixedWidth, f._h
        end
        if not (l and r) then
            if not w then return nil end
            if l then r = l + w elseif r then l = r - w elseif cx then l, r = cx - w / 2, cx + w / 2 else return nil end
        end
        if not (t and b) then
            if not h then return nil end
            if t then b = t - h elseif b then t = b + h elseif cy then t, b = cy + h / 2, cy - h / 2 else return nil end
        end
        return { l = l, r = r, t = t, b = b }
    end

    local function shown(f, stop)
        while f and f ~= stop and f ~= UIParent do
            if f._shown == false then return false end
            f = f._parent
        end
        return true
    end
    local function under(f, root)
        f = f and f._parent
        while f do
            if f == root then return true end
            f = f._parent
        end
        return false
    end
    local function ancestorOf(a, b) return under(b, a) end
    local function scrollOf(f)
        f = f._parent
        while f do
            if f._kind == "ScrollFrame" then return f end
            f = f._parent
        end
    end
    local CLICKABLE = { Button = true, CheckButton = true, EditBox = true, Slider = true }
    local function nameOf(o)
        if o._kind == "FontString" then
            local t = plain(o._text):gsub("\n.*", "…")
            if #t > 60 then t = t:sub(1, 57):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…" end
            return "「" .. t .. "」"
        end
        if o._text and plain(o._text) ~= "" then return o._kind .. "「" .. plain(o._text) .. "」" end
        if o.text and o.text._text then return o._kind .. "「" .. plain(o.text._text) .. "」" end
        if o.label and o.label._text then return o._kind .. "「" .. plain(o.label._text) .. "」" end
        if o._texture then return "icon " .. tostring(o._texture):gsub(".*\\", "") end
        return o._kind
    end

    -- Where a part is kept: "field" or "field.sub" of a frame above it (for
    -- the messages; "" when no field holds it).
    local function whereOf(o)
        local f, depth = o._parent, 0
        while f and depth < 4 do
            for k, v in pairs(f) do
                if type(k) == "string" and k:sub(1, 1) ~= "_" then
                    if v == o then return k end
                    if type(v) == "table" and not v._kind then
                        for k2, v2 in pairs(v) do if v2 == o then return k .. "." .. tostring(k2) end end
                    end
                end
            end
            o, f, depth = f, f._parent, depth + 1
        end
        return ""
    end
    -- A text drawn on its button (centred or inside it), not beside it.
    local function onButton(o)
        local p = o._parent
        if not (p and CLICKABLE[p._kind]) then return false end
        local pt = o._points and o._points[1]
        if not pt then return true end
        local rel = pt[2]
        if rel ~= nil and rel ~= p then return false end
        return pt[3] == nil or pt[1] == pt[3]
    end

    -- The parts of a page that must not touch: shown texts, buttons and
    -- icons under root (a button's own words and textures belong to it).
    local function parts(root)
        local out = {}
        for _, o in ipairs(wow.allObjects()) do
            if under(o, root) and shown(o, root) and o._shown ~= false and not o.gfOutside then
                local kind, p = o._kind, o._parent
                local inButton = kind == "FontString" and onButton(o) or (kind ~= "FontString" and p and CLICKABLE[p._kind])
                local want = (kind == "FontString" and plain(o._text) ~= "" and not inButton)
                    or CLICKABLE[kind]
                    or (kind == "Texture" and not inButton and not o._allPoints and o._texture ~= nil and o._w ~= nil)
                if want then
                    local r = rectOf(o)
                    if r then
                        local sc = scrollOf(o)
                        if sc then
                            -- Inside a scroll frame: only what is in view counts.
                            local v = rectOf(sc)
                            if v then
                                r = { l = r.l, r = r.r, t = math.min(r.t, v.t), b = math.max(r.b, v.b), scroll = v }
                            end
                        end
                        if r.t > r.b then out[#out + 1] = { o = o, l = r.l, r = r.r, t = r.t, b = r.b, scroll = r.scroll } end
                    else
                        out[#out + 1] = { o = o, unplaced = true }
                    end
                end
            end
        end
        return out
    end

    -- 1: overlaps and edges. Returns a list of problems (strings).
    local function layoutProblems(root)
        local list, out = parts(root), {}
        local box = rectOf(root)
        local placed = {}
        for _, p in ipairs(list) do
            if p.unplaced then out[#out + 1] = nameOf(p.o) .. " has no place" else placed[#placed + 1] = p end
        end
        for i = 1, #placed do
            for j = i + 1, #placed do
                local a, b = placed[i], placed[j]
                if not ancestorOf(a.o, b.o) and not ancestorOf(b.o, a.o)
                    and a.l < b.r - 1 and b.l < a.r - 1 and a.b < b.t - 1 and b.b < a.t - 1 then
                    out[#out + 1] = string.format("%s × %s", nameOf(a.o), nameOf(b.o))
                end
            end
        end
        for _, p in ipairs(placed) do
            local edge = p.scroll or box
            if p.l < edge.l - 1 or p.r > edge.r + 1 or p.b < edge.b - 1 or p.t > edge.t + 1 then
                out[#out + 1] = string.format("%s leaves the %s (%d..%d × %d..%d in %d..%d × %d..%d)", nameOf(p.o),
                    p.scroll and "scroll area" or "panel",
                    p.l - box.l, p.r - box.l, box.t - p.t, box.t - p.b, edge.l - box.l, edge.r - box.l, box.t - edge.t, box.t - edge.b)
            end
            -- A text in a frame of its own (a row) stays inside that frame.
            local o = p.o
            if o._kind == "FontString" and o._parent ~= root and not CLICKABLE[o._parent._kind] and not p.scroll then
                local fr = rectOf(o._parent)
                if fr and (fr.l - p.l > 1 or p.r - fr.r > 1 or fr.b - p.b > 1 or p.t - fr.t > 1) then
                    out[#out + 1] = string.format("%s leaves its row (%d px high, the row %d; the text %d px in %s) [%s]", nameOf(o),
                        p.t - p.b, fr.t - fr.b, textWidthOf(o), tostring(fixedOf(o) or "no width"), whereOf(o))
                end
            end
        end
        table.sort(out)
        return out, #placed
    end

    -- 2: texts that may not wrap, in the width they are given. The button
    -- words: the mock's width + 4 px each side within the button.
    local PAD = 8
    local function fitProblems(root)
        local out, n = {}, 0
        local Th = root._gfTheme
        for _, o in ipairs(wow.allObjects()) do
            if under(o, root) and shown(o, root) and o._shown ~= false then
                if o._kind == "FontString" and plain(o._text) ~= "" then
                    local fixed, p = fixedOf(o), o._parent
                    if (fixed and not wraps(o)) or (not fixed and onButton(o)) then n = n + 1 end
                    if fixed and not wraps(o) and o:IsTruncated() and cutOk(o) then
                        local line = string.format("     CUT-OK %s (%d px > %d): %s", nameOf(o), wow.textWidth(o._text, o._font), fixed, cutOk(o))
                        if not cutSaid[line] then cutSaid[line] = true; say(line) end
                    elseif fixed and not wraps(o) and o:IsTruncated() then
                        out[#out + 1] = string.format("%s cut (%d px > %d) [%s]", nameOf(o), wow.textWidth(o._text, o._font), fixed, whereOf(o))
                    elseif not fixed and onButton(o) and p._w and (p._w > 0) then
                        local need = textWidthOf(o) + PAD
                        if need > p._w then
                            out[#out + 1] = string.format("%s on its button (%d + %d px > %d) [%s]", nameOf(o), need - PAD, PAD, p._w, whereOf(p))
                        end
                    end
                elseif o._kind == "Button" and plain(o._text) ~= "" and o._w and o._w > 0 then
                    n = n + 1
                    local need = wow.textWidth(o._text, Th) + PAD
                    if need > o._w then
                        out[#out + 1] = string.format("%s words (%d + %d px > %d) [%s]", nameOf(o), need - PAD, PAD, o._w, whereOf(o))
                    end
                end
            end
        end
        table.sort(out)
        return out, n
    end

    ---------------------------------------------------------------------------
    -- 3: the mouse (as gfuiy_tests.lua: strata, level, the frame made last).
    ---------------------------------------------------------------------------
    local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
        FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
    local function mouseOn(f)
        if f._mouse ~= nil then return f._mouse end
        return CLICKABLE[f._kind] == true
    end
    local function hitRect(f)
        local r = rectOf(f)
        if not r then return nil end
        local i = f._hitInsets
        if i then r = { l = r.l + i[1], r = r.r - i[2], t = r.t - i[3], b = r.b + i[4] } end
        return r
    end
    local function hitAt(x, y)
        local best, bestKey
        for order, f in ipairs(wow.allObjects()) do
            if f._kind ~= "Texture" and f._kind ~= "FontString" and f._kind ~= "Font" and mouseOn(f) and shown(f) then
                local r = hitRect(f)
                if r and x >= r.l and x <= r.r and y >= r.b and y <= r.t then
                    local key = { STRATA[f._lstrata or "MEDIUM"] or 3, f._llevel or 0, order }
                    if not bestKey or key[1] > bestKey[1] or (key[1] == bestKey[1] and (key[2] > bestKey[2]
                        or (key[2] == bestKey[2] and key[3] > bestKey[3]))) then best, bestKey = f, key end
                end
            end
        end
        return best
    end
    -- Every shown button of root with a click: its middle (and a check box's
    -- words) must reach it.
    local function hitProblems(root)
        local out, n = {}, 0
        for _, o in ipairs(wow.allObjects()) do
            if (o._kind == "Button" or o._kind == "CheckButton") and under(o, root) and shown(o)
                and o._scripts.OnClick and mouseOn(o) then
                local r = rectOf(o)
                if not r then
                    out[#out + 1] = nameOf(o) .. " has no place"
                else
                    n = n + 1
                    local x, y = (r.l + r.r) / 2, (r.t + r.b) / 2
                    local got = hitAt(x, y)
                    if got ~= o then out[#out + 1] = string.format("%s: the click goes to %s", nameOf(o), got and nameOf(got) or "nothing") end
                    if o.label and o.label._text and o._hitInsets then
                        local lr = rectOf(o.label)
                        if lr then
                            got = hitAt((lr.l + lr.r) / 2, (lr.t + lr.b) / 2)
                            if got ~= o then out[#out + 1] = string.format("%s words: the click goes to %s", nameOf(o), got and nameOf(got) or "nothing") end
                        end
                    end
                end
            end
        end
        table.sort(out)
        return out, n
    end

    -- GF-006-G: the same three checks for other test files (loaded after this one).
    GFTESTL_KIT = { layoutProblems = layoutProblems, fitProblems = fitProblems, hitProblems = hitProblems,
        hitAt = hitAt, rectOf = rectOf }

    ---------------------------------------------------------------------------
    -- Pages
    ---------------------------------------------------------------------------
    -- GF-UI-Z: every page is measured with a member as long as the owner's
    -- real roster (wow.longMember: name, rank, zone).
    local function login()
        local list = wow.defaultRoster()
        list[#list + 1] = wow.longMember()
        wow.reset({ roster = list })
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        return ns
    end
    local function panelOf(ns, id)
        ns.Framework.open(id)
        local p = ns.Framework.panel(id)
        assert(p, "no panel for " .. id)
        p._gfTheme = ns.Theme.FONT.button
        return p
    end
    local function checkAll(p, what, opts)
        opts = opts or {}
        local lay, n = layoutProblems(p)
        report(lay, what .. " layout")
        ok(n >= (opts.min or 5), what .. ": parts measured (" .. n .. ")")
        report(fitProblems(p), what .. " fit")
        if opts.mouse then
            local hits, m = hitProblems(p)
            report(hits, what .. " mouse")
            ok(m >= (opts.buttons or 1), what .. ": buttons pressed (" .. m .. ")")
        end
    end

    -- The checks themselves: each finds what it is for (a made-up panel).
    test("gftestl GF-TEST-L 0 the checks find a wrapped text over a button, a cut text, cut button words and a covered button", function()
        wow.reset()
        local p = CreateFrame("Frame", nil, UIParent)
        p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
        p:SetSize(400, 300)
        local font = CreateFont("GFTestL16"); font:SetFont("x", 16)
        local fs = p:CreateFontString(nil, "ARTWORK", font)
        fs:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -10)
        fs:SetWidth(100)
        fs:SetText("一二三四五六七八九十") -- 160 px in 100: two lines, 16 + 19 high
        local b = CreateFrame("Button", nil, p)
        b:SetSize(80, 20)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -30)
        b:SetScript("OnClick", function() end)
        b:SetText("按鈕")
        local lay = layoutProblems(p)
        eq(#lay, 1, "the second line over the button: " .. table.concat(lay, " | "))
        fs:SetWordWrap(false)
        eq(#layoutProblems(p), 0, "one line: no overlap")
        local fit = fitProblems(p)
        eq(#fit, 1, "cut: " .. table.concat(fit, " | "))
        b:SetText("一二三四五") -- 80 + 8 > 80
        p._gfTheme = font
        eq(#fitProblems(p), 2, "the button's words too")
        local hits = hitProblems(p)
        eq(#hits, 0, "the button takes its click")
        local cover = CreateFrame("Frame", nil, p)
        cover:SetAllPoints(b)
        cover:EnableMouse(true)
        hits = hitProblems(p)
        eq(#hits, 1, "covered: " .. table.concat(hits, " | "))
        local edge = p:CreateFontString(nil, "ARTWORK", font)
        edge:SetPoint("TOPLEFT", p, "TOPLEFT", 350, -200)
        edge:SetText("出界的字")
        lay = layoutProblems(p)
        ok(table.concat(lay, " "):find("leaves the panel"), "out of the panel: " .. table.concat(lay, " | "))
        p:Hide()
    end)

    test("gftestl GF-TEST-L 1 睡袋路線: every step, the end, every text size: nothing overlaps, cut or covered", function()
        local ns = login()
        local SB = ns.SleepingBag
        -- A world map this client can show (as sleepingbag_map_tests.lua), so
        -- 看地圖 is on the page too; its pins are on the map, not the page.
        local wm = CreateFrame("Frame", "WorldMapFrame", UIParent)
        wm:Hide()
        local canvas = CreateFrame("Frame", nil, wm)
        wm.GetCanvas = function() return canvas end
        wm.SetMapID = function(self, id) self.mapID = id end
        wm.GetMapID = function(self) return self.mapID end
        _G.OpenWorldMap = function(id) wm:Show(); wm:SetMapID(id) end
        local NAMES = { [1413] = "貧瘠之地", [1434] = "荊棘谷", [1436] = "西部荒野", [1442] = "石爪山脈",
            [1432] = "洛克莫丹", [1424] = "希爾斯布萊德丘陵" }
        _G.C_Map = { GetMapInfo = function(id) return NAMES[id] and { mapID = id, name = NAMES[id] } or nil end,
            GetMapChildrenInfo = function() return {} end, GetBestMapForUnit = function() return 1413 end }
        ns.SleepingBagMap.resetSession()
        local p = panelOf(ns, SB.ID)
        local route = SB.route()
        ok(route and #route.steps >= 3, "a route")
        local sizes = ns.Theme.READ_SIZES
        for _, size in ipairs({ sizes[1], sizes[#sizes] }) do
            SB.setTextSize(size)
            SB.reset()
            for i = 1, #route.steps + 1 do
                SB.refresh()
                local what = string.format("睡袋 size %d step %d", size, i)
                eq(SB.state().step, i, what .. ": on the step")
                if i <= #route.steps then ok(SB.mapButton:IsShown(), what .. ": 看地圖 on the page") end
                checkAll(p, what, { mouse = true, buttons = 5 })
                if i <= #route.steps then SB.complete() end
            end
        end
        -- The quest log says another step: the hint and 跳到第 N 步 (the longest).
        local hint = SB.hint
        SB.hint = function() return "任務進度：依任務記錄，你實際大概在第 " .. #route.steps .. " 步（目前顯示第 1 步）。", #route.steps end
        SB.reset()
        SB.refresh()
        ok(SB.jumpButton:IsShown(), "跳到 shown")
        checkAll(p, "睡袋 with 跳到", { mouse = true, buttons = 6 })
        SB.hint = function() return "任務進度：依任務記錄，你已經做完整條任務（目前顯示第 1 步）。", #route.steps + 1 end
        SB.refresh()
        checkAll(p, "睡袋 with 跳到完成", { mouse = true, buttons = 6 })
        SB.hint = hint
        _G.WorldMapFrame, _G.OpenWorldMap, _G.C_Map = nil, nil, nil
    end)

    -- The camp page with every block full: my fire and its buffs, eight
    -- members' fires (long names, an estimate) and 另有 N 個.
    local function fillCamp(ns)
        local C = ns.Camp
        local saved = { fires = C.fires, mapName = C.mapName, auras = C.auras, mine = C.mine }
        local now = C.now()
        C.fires = function()
            local out = {}
            for i = 1, C.MAX_ROWS + 2 do
                out[i] = { a = "Player-0000-0000" .. string.format("%04d", i), authors = {}, names = { "綠皮獠牙隊長", "乙", "丙" },
                    name = "綠皮獠牙隊長 等 3 人", mapID = 1400 + i, x = 500, y = 500, endAt = now + 3540,
                    estimate = now + 3540, objects = {}, tier = 1 }
            end
            return out
        end
        C.mapName = function() return "東瘟疫之地" end
        C.mine = function() return { placedAt = now - 60, endAt = now + 3540, mapID = 1423, how = "b" } end
        C.auras = function()
            return { { id = 1, name = "營火的溫暖", left = 3500 }, { id = 2, name = "坐在營火旁的專注", left = 3500 },
                { id = 3, name = "營地的歡愉", left = 3500 } }
        end
        return function() for k, v in pairs(saved) do C[k] = v end end
    end

    test("gftestl GF-TEST-L 2 野外營地: three blocks full, both table views: nothing overlaps, cut or covered", function()
        local ns = login()
        local p = panelOf(ns, ns.Camp.ID)
        local U = ns.CampUI
        -- Empty (as after login), then full.
        for _, full in ipairs({ false, true }) do
            local restore = full and fillCamp(ns) or function() end
            for _, wide in ipairs({ false, true }) do
                U.wide = wide
                U.refresh()
                local what = string.format("營地 %s %s", full and "full" or "empty", wide and "三階" or "第一階")
                checkAll(p, what, { mouse = true, buttons = 3, min = 20 })
            end
            restore()
        end
        U.wide = false
        U.refresh()
        -- A cut member row: its tooltip has every name, the map and the time.
        local restore = fillCamp(ns)
        U.refresh()
        local row = U.widgets.rows[1]
        ok(row:IsShown() and row.text._wordWrap == false, "the row is one line")
        ok(row.text:IsTruncated(), "and this one is cut (" .. wow.textWidth(row.text._text, row.text._font) .. " px in " .. row.text._fixedWidth .. ")")
        ok(not row.time:IsTruncated(), "GF-007-E: the time is whole: " .. row.time:GetText())
        eq(layoutProblems(p)[1], nil, "nothing leaves its row now")
        row._scripts.OnEnter(row)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = l.text end
        local tip = table.concat(lines, "\n")
        for _, want in ipairs({ "綠皮獠牙隊長", "乙", "丙", "東瘟疫之地", ns.Camp.fireTimeText(row.fire) }) do
            ok(tip:find(want, 1, true), "the tooltip has " .. want .. ": " .. tip)
        end
        restore()
    end)

    test("gftestl GF-TEST-L 3 物資調度 ON｜OFF switches and their lines fit", function()
        local ns = login()
        local p = panelOf(ns, "supply")
        local UI = ns.SupplyUI
        local out = {}
        -- GF-067-A: the switches are on 個人設定 → 物資調度; 調貨所 keeps its line.
        if UI.personalHint.text:IsTruncated() then out[#out + 1] = "調貨所's line cut: " .. plain(UI.personalHint.text._text) end
        ns.SettingsUI.open("supply")
        for _, r in ipairs(ns.SettingsUI.controls.supply) do
            local c = r.pair
            for _, on in ipairs({ true, false }) do
                c.setOn(on)
                r.desc:SetText(r.def.desc(on))
                for _, b in ipairs({ c.cells.on, c.cells.off }) do
                    local need = wow.textWidth(b.text._text, b.text._font) + PAD
                    if need > b._w then out[#out + 1] = string.format("%s (%d + %d px > %d)", b.text._text, need - PAD, PAD, b._w) end
                end
                if r.desc:IsTruncated() then
                    out[#out + 1] = string.format("%s cut (%d px > %d)", plain(r.desc._text), wow.textWidth(r.desc._text, r.desc._font), r.desc._fixedWidth)
                end
            end
        end
        ns.SettingsUI.refresh()
        ns.Framework.open("supply")
        report(out, "物資調度 switches")
        report(fitProblems(p), "物資調度 fit")
    end)

    test("gftestl GF-TEST-L 4 every page: no button's words and no one-line fixed-width text is cut", function()
        local ns = login()
        local F = ns.Framework
        local n = 0
        for _, def in ipairs(F.availableModules()) do
            local p = panelOf(ns, def.id)
            if def.show then pcall(def.show) end
            n = n + 1
            local found, m = fitProblems(p)
            say(string.format("     page %s: %d one-line texts and button words measured", def.id, m))
            report(found, "page " .. def.id .. " fit")
        end
        ok(n >= 8, "pages checked (" .. n .. ")")
    end)

    test("gftestl GF-TEST-L 6 職工名冊 角色: my realm by name only, another realm or an unknown realm in full; the rest unchanged", function()
        -- The rule by itself.
        local ns = login()
        local UI = ns.UI
        eq(UI.displayName("測試甲-測試伺服器"), "測試甲", "my realm")
        eq(UI.displayName("測試甲-測試 伺服器"), "測試甲", "my realm, with a space (the normalized name has none)")
        eq(UI.displayName("測試甲-另一個伺服器"), "測試甲-另一個伺服器", "another realm")
        eq(UI.displayName("Abc-Azjol-Nerub"), "Abc-Azjol-Nerub", "another realm with a hyphen")
        eq(UI.displayName("測試甲"), "測試甲", "no realm in the name")
        eq(UI.displayName(nil), "", "nothing")
        -- The page: two members of another realm (one long).
        local LONG = "跨服名字很長-另一個很遠的伺服器"
        -- Four members (the mock's view shows five rows): 甲, 乙 and two of another realm.
        local list = wow.defaultRoster()
        list = { list[1], list[2] }
        local given = {}
        for _, m in ipairs(list) do given[m.name] = true end
        for k, nm in ipairs({ LONG, "跨服乙-另一個伺服器" }) do
            local m = {}
            for key, v in pairs(list[1]) do m[key] = v end
            m.name, m.guid = nm, string.format("Player-0000-%08X", 0x900 + k)
            list[#list + 1] = m
            given[nm] = true
        end
        wow.reset({ roster = list })
        ns = wow.login(ADDON_DIR)
        wow.advance(130)
        UI = ns.UI
        local p = panelOf(ns, "roster")
        local function shownRows()
            local rows = {}
            for _, r in ipairs(UI.rows()) do if r:IsShown() and r.memberName then rows[#rows + 1] = r end end
            table.sort(rows, function(a, b) return a.index < b.index end)
            return rows
        end
        local function snapshot()
            local names, texts = {}, {}
            for _, r in ipairs(shownRows()) do names[#names + 1] = r.memberName; texts[r.memberName] = r.cell.name:GetText() end
            return names, texts
        end
        local names, texts = snapshot()
        eq(#names, 4, "members listed")
        for _, nm in ipairs(names) do
            -- (裸名字模式: the roster gives my realm's members without a realm,
            -- and run.lua takes "-測試伺服器" out of this file's text, so the
            -- realm is compared on its own here, never as a "-realm" literal.)
            local short, realm = nm:match("^([^-]+)%-(.+)$")
            local want = (realm == "測試伺服器") and short or nm
            eq(texts[nm], want, "角色 of " .. nm)
            ok(given[nm], "the member's own name stays as the roster gave it: " .. nm)
        end
        eq(texts[LONG], LONG, "another realm in full")
        report(fitProblems(p), "roster with other realms fit")
        -- The card under the mouse has the full name.
        for _, r in ipairs(shownRows()) do
            local card = UI.fillRosterCard(r)
            eq(card.name:GetText(), r.memberName, "the card has the full name")
        end
        -- The order and count with names shortened are those of the old cell
        -- (every name in full): the display does not reach the sorting.
        local count = UI.countText:GetText()
        local display = UI.displayName
        UI.displayName = function(n) return tostring(n or "") end
        UI.refresh(true)
        local names2, texts2 = snapshot()
        eq(table.concat(names2, ","), table.concat(names, ","), "the same order as with full names")
        eq(UI.countText:GetText(), count, "the same count")
        for _, nm in ipairs(names2) do eq(texts2[nm], nm, "the old cell: " .. nm) end
        UI.displayName = display
        -- My realm not known (GetRealmName gave "", nothing remembered;
        -- GF-001-D24): every 角色 cell in full. Only the cell is redrawn here:
        -- the roster's data is keyed by the realm and has it from before.
        local realm = ns.realm
        ns.realm = function() return "" end
        eq(UI.displayName("測試甲-測試伺服器"), "測試甲-測試伺服器", "unknown realm: in full")
        for _, r in ipairs(shownRows()) do
            UI.fillRow(r, r.member)
            eq(r.cell.name:GetText(), r.memberName, "unknown realm: " .. r.memberName .. " in full")
        end
        ns.realm = realm
        UI.refresh(true)
        -- Search: by the character name and by the realm, as before.
        for _, q in ipairs({ "測試甲", "測試伺服器", "另一個" }) do
            UI.searchBox:SetText(q)
            UI.refresh(true)
            local found = {}
            for _, r in ipairs(shownRows()) do found[#found + 1] = r.memberName end
            local want = {}
            for _, nm in ipairs(names) do if nm:find(q, 1, true) then want[#want + 1] = nm end end
            eq(table.concat(found, ","), table.concat(want, ","), "search " .. q)
        end
        UI.searchBox:SetText("")
        UI.refresh(true)
        -- 密語 goes to the full name.
        local row
        for _, r in ipairs(shownRows()) do if r.memberName:match("^測試甲") then row = r end end
        ok(row, "測試甲 listed")
        UI.select(row.member)
        local wb
        for _, b in ipairs(UI.actionBar.buttons) do if b:IsShown() and b.action == "whisper" then wb = b end end
        ok(wb, "密語 on the bar")
        wow.state.guildCalls = {}
        wow.click(wb)
        eq(wow.state.guildCalls[1], "tell:" .. row.memberName, "密語 to the full name")
        ok(row.cell.name:GetText() == "測試甲", "while the cell shows 測試甲")
    end)

    -- GF-010-E (owner 0.16.35 screenshot 「主分身設定 有重疊」): the 主分身 window
    -- with the longest data (long 「名 姓」 names in Chinese and Latin, another
    -- realm's member in full, the longest notes, 「還有 N 位」, a status line
    -- with a long name and requests), its three views, and the notice the main
    -- gets (業務通知 list, 確認 / 不是). Made-up names only.
    test("gftestl GF-010-E 7 主分身 window and its notice: long names and notes, nothing overlaps, every button takes its click", function()
        local roster = wow.defaultRoster()
        local LONG = "三十年河東長名莫欺少年窮"
        local function add(name, i, online)
            roster[#roster + 1] = { name = name, rank = "會員", level = 60, class = "戰士", classToken = "WARRIOR",
                zone = "奧格瑪", online = online, guid = string.format("Player-0000-1%07d", i) }
        end
        for i = 1, 200 do add(string.format("%s%03d 莫欺少年窮-測試伺服器", LONG, i), i, i % 2 == 0) end
        add("Baneblade Rogaldornlongname-測試伺服器", 201, true)
        add("Baneblade Rogaldorn-另一個很長的伺服器", 202, true)
        wow.reset({ roster = roster })
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        local A = ns.Alts
        local S = ns.Share
        -- Half have the toolkit (有工具箱), half not yet (未收到資料).
        local tk = ns.Roster.toolkit
        ns.Roster.toolkit = function(guid)
            local n = tonumber(tostring(guid):match("(%d%d%d)$")) or 0
            if n % 4 == 1 then return { at = 1763370000 } end
            return tk(guid)
        end
        local f = A.openWindow()
        f._gfTheme = ns.Theme.FONT.button
        local function check(what, wantButtons, minParts)
            A.refreshWindow()
            local lay, n = layoutProblems(f)
            report(lay, what .. " layout")
            ok(n >= (minParts or 10), what .. ": parts measured (" .. n .. ")")
            report(fitProblems(f), what .. " fit")
            local hits, m = hitProblems(f)
            report(hits, what .. " mouse")
            ok(m >= wantButtons, what .. ": buttons pressed (" .. m .. ")")
        end
        -- 1. Picking: the longest names (another realm's member in full), both notes, 「還有 N 位」.
        f.search:SetText("")
        A.refreshWindow()
        local notes, cut = {}, 0
        for _, r in ipairs(f.rows) do
            if r:IsShown() then
                notes[r.note:GetText()] = true
                if r.name:IsTruncated() then cut = cut + 1 end
                eq(r.b1:GetText(), "選這位", "the button")
                ok(not r.b2:IsShown(), "one button")
            end
        end
        ok(f.more:GetText():find("還有 %d+ 位，輸入名字找"), "還有 N 位: " .. tostring(f.more:GetText()))
        check("主分身 pick", 8)
        f.search:SetText("另一個")
        check("主分身 pick other realm", 2, 6)
        eq(f.rows[1].name:GetText(), "Baneblade Rogaldorn-另一個很長的伺服器", "another realm's member in full (as the roster)")
        f.search:SetText("Baneblade Rogaldornlong")
        A.refreshWindow()
        eq(f.rows[1].name:GetText(), "Baneblade Rogaldornlongname", "my realm: the name alone (UI.displayName)")
        f.search:SetText("")
        A.refreshWindow()
        f.search:SetText(LONG .. "00")
        A.refreshWindow()
        for _, r in ipairs(f.rows) do if r:IsShown() then notes[r.note:GetText()] = true; if r.name:IsTruncated() then cut = cut + 1 end end end
        ok(notes["有工具箱"] and notes["未收到資料"], "both notes shown")
        ok(cut >= 1, "a long name is cut on purpose (" .. cut .. ")")
        for k in pairs(notes) do ok(#k <= 5 * 3, "a note of at most five characters: " .. k) end
        check("主分身 pick long", 8)
        -- The cut name is whole in the row's tooltip; 未收到資料 says what it means.
        local row = f.rows[1]
        A.rowTip(row)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = tostring(l.text or l[1] or l) end
        local tip = table.concat(lines, "\n")
        ok(tip:find(row.entry.name, 1, true), "tooltip has the full name: " .. tip)
        -- 2. Waiting for a main with a long name, three requests from long names (確認 / 不是).
        local mainM = roster[#roster - 2]
        A.own().main = S.authorOf(mainM.guid)
        A.version = A.version + 1
        local reqs = {}
        for i = 1, 3 do
            local m = roster[4 + i]
            reqs[i] = { a = S.authorOf(m.guid), guid = m.guid, name = A.nameOf(S.authorOf(m.guid)), t = 1763370000 + i }
        end
        A.requests = function() return reqs end
        check("主分身 waiting + requests", 7)
        ok(f.clear:IsShown(), "解除 shown")
        ok(f.status:GetText():find("等待 ", 1, true) and f.status:GetText():find("3 位待確認", 1, true), "status: " .. f.status:GetText())
        eq(f.rows[1].b1:GetText(), "確認", "確認"); eq(f.rows[1].b2:GetText(), "不是", "不是")
        eq(f.rows[1].note:GetText(), "待你確認", "request note")
        -- 3. A main: standing alts and a kept 確認 (對方已解除), 解除 at the right.
        A.own().main = nil
        local alts = {}
        for i = 1, 3 do local m = roster[10 + i]; alts[i] = { a = S.authorOf(m.guid), guid = m.guid, name = A.nameOf(S.authorOf(m.guid)) } end
        A.altsOf = function() return alts end
        A.own().alts[S.authorOf(roster[20].guid)] = true
        A.version = A.version + 1
        check("主分身 main", 7)
        local kept = false
        for _, r in ipairs(f.rows) do if r:IsShown() and r.note:GetText() == "對方已解除" then kept = true; eq(r.b1:GetText(), "解除", "解除") end end
        ok(kept, "對方已解除 listed")
        f:Hide()
        -- 4. The notice the main gets, from the longest name.
        A.requests = function() return { reqs[1] } end
        A.notify()
        local list = ns.NotifyUI.open() or ns.NotifyUI.list()
        ok(list and list:IsShown(), "業務通知 list open")
        list._gfTheme = ns.Theme.FONT.button
        local lay = layoutProblems(list)
        report(lay, "主分身 notice layout")
        report(fitProblems(list), "主分身 notice fit")
        local hits, m = hitProblems(list)
        report(hits, "主分身 notice mouse")
        ok(m >= 2, "notice buttons pressed (" .. m .. ")")
        local seen = false
        for _, o in ipairs(wow.allObjects()) do
            if o._kind == "FontString" and o._shown ~= false and tostring(o._text):find("說是你的分身：", 1, true) == 1 then seen = true end
        end
        ok(seen, "the notice is listed")
    end)

    -- GF-UI-Z: the owner's 0.16.35 roster cut 「塔塔史克立 碎…」, 「永久試…」,
    -- 「安戈洛環…」. With names as long as those, 角色, 會階 and 位置 are whole,
    -- the columns do not overlap and stay in the page, 專業's five icons stay
    -- in 專業, every column name is clicked and sorts its own column, and the
    -- card under the mouse has the name, rank, zone and note whole.
    test("gftestl GF-UI-Z 1 職工名冊 with the real roster's long names: 角色, 會階, 位置 whole; columns apart; headers sort", function()
        local list = wow.defaultRoster()
        local long = wow.longMember()
        long.note = "每週三晚上九點帶團打熔火之心，缺治療請密我"
        list[#list + 1] = long
        wow.reset({ roster = list })
        local ns = wow.login(ADDON_DIR)
        wow.advance(130)
        local UI = ns.UI
        local p = panelOf(ns, "roster")
        UI.refresh(true)
        local row
        for _, r in ipairs(UI.rows()) do if r:IsShown() and r.memberName == long.name then row = r end end
        ok(row, "the long member is listed")
        for _, key in ipairs({ "name", "rank", "zone" }) do
            local c = row.cell[key]
            ok(not c:IsTruncated(), key .. " whole: 「" .. tostring(c:GetText()) .. "」 "
                .. wow.textWidth(c._text, c._font) .. " px in " .. tostring(c.colW))
        end
        eq(row.cell.rank:GetText(), "永久試用綠皮特派員", "會階 in full")
        eq(row.cell.zone:GetText(), "安戈洛環形山", "位置 in full")
        -- The 角色 text ends before the toolkit wrench.
        local nc = row.cell.name
        ok(nc.colX + nc.colW <= row.tkX, "角色 text ends before the wrench")
        -- Columns: in order, apart, inside the row.
        local cols = UI.columns
        for j, col in ipairs(cols) do
            ok(col.x >= 0 and col.x + col.w <= UI.ROW_WIDTH, col.name .. " inside the row")
            local nxt = cols[j + 1]
            if nxt and not nxt.officer then
                ok(col.x + col.w <= nxt.x, col.name .. " ends before " .. nxt.name)
            end
        end
        local note = cols[UI.CELL.note]
        eq(note.x + note.wSplit, cols[UI.CELL.officerNote].x - 2, "two notes split with 2 px between")
        -- 專業: every shown profession of every row stays inside the column.
        for _, r in ipairs(UI.rows()) do
            if r:IsShown() and r.profSlots then
                for _, s in ipairs(r.profSlots) do
                    if s.x1 and s.icon:IsShown() then
                        ok(s.x1 <= r.profX + r.profW, "專業 icon inside 專業 (" .. tostring(r.memberName) .. ")")
                    end
                end
            end
        end
        report(fitProblems(p), "roster with the real roster's long names fit")
        local lay = layoutProblems(p)
        report(lay, "roster with the real roster's long names layout")
        -- The card has them whole.
        local card = UI.fillRosterCard(row)
        eq(card.name:GetText(), long.name, "card: the full name")
        eq(card.rank:GetText(), "階級　永久試用綠皮特派員", "card: the rank")
        eq(card.zone:GetText(), "位置　安戈洛環形山", "card: the zone")
        eq(card.note:GetText(), "公會註記　" .. long.note, "card: the whole note")
        -- Column names: a click in each sortable name reaches it and sorts that column.
        for _, entry in ipairs(UI.sortHeaders()) do
            if not entry.col.noSort then
                local r = rectOf(entry.label) or rectOf(entry.heading)
                local hr = rectOf(entry.heading)
                local x, y = (hr.l + math.min(hr.r, r.r)) / 2, (hr.t + hr.b) / 2
                local got = hitAt(x, y)
                ok(got == entry.heading, entry.col.name .. ": the click reaches its name")
                if got and got._scripts and got._scripts.OnClick then wow.click(got) end
                eq(UI.sortKey, entry.col.key, entry.col.name .. " sorts its own column")
            end
        end
    end)

    -- GF-007-E: 會友的營火 with three columns: long names, long map names and
    -- every kind of time; the time never cut, nothing overlaps or leaves its row.
    test("gftestl GF-007-E 1 會友的營火 columns: long name, long map name, every time; the time whole, nothing overlaps", function()
        local ns = login()
        local p = panelOf(ns, ns.Camp.ID)
        local U, C = ns.CampUI, ns.Camp
        local saved = { fires = C.fires, mapName = C.mapName }
        local now = C.now()
        local NAMES = { "綠皮獠牙冒險隊長", "乙", "測試很長很長的名字" }
        local MAPS = { [1401] = "希爾斯布萊德丘陵", [1402] = "灰谷", [1403] = "東瘟疫之地" }
        C.mapName = function(id) return MAPS[id] or ("地圖 " .. tostring(id)) end
        C.fires = function()
            local out = {}
            -- GF-007-G: every fire is a placer's (no 「估計時間到了」 or 「不明（他沒放）」).
            local kinds = { { estimate = now + 7 * 60 + 30 }, { estimate = now + 30 }, { estimate = now + 59 * 60 }, { estimate = now + 13 * 60 + 30 } }
            for i = 1, C.MAX_ROWS do
                local k = kinds[(i - 1) % #kinds + 1]
                out[i] = { a = "Player-0000-0000" .. string.format("%04d", i), authors = {},
                    names = i % 2 == 1 and NAMES or { NAMES[1] }, name = i % 2 == 1 and (NAMES[1] .. " 等 3 人") or NAMES[1],
                    mapID = 1400 + (i - 1) % 3 + 1, x = 500, y = 500, endAt = now + 450, estimate = k.estimate,
                    objects = {}, tier = 1 }
            end
            return out
        end
        U.wide = false
        U.refresh()
        checkAll(p, "營地 GF-007-E", { mouse = true, buttons = 3, min = 20 })
        local want = { "約剩 7 分", "不到 1 分", "約剩 59 分", "約剩 13 分" }
        for i, row in ipairs(U.widgets.rows) do
            ok(row:IsShown(), "row " .. i)
            eq(row.time:GetText(), want[(i - 1) % 4 + 1], "row " .. i .. " time")
            ok(not row.time:IsTruncated(), "row " .. i .. " time whole (" .. wow.textWidth(row.time._text, row.time._font) .. " px in " .. row.time._fixedWidth .. ")")
            ok(row.time._wordWrap == false and row.where._wordWrap == false and row.text._wordWrap == false, "row " .. i .. " one line")
            -- The columns in order, apart, and before 看地圖.
            local c = U.FCOL
            ok(c.name.x + c.name.w < c.map.x and c.map.x + c.map.w < c.time.x and c.time.x + c.time.w <= U.ROW_W - U.MAP_W,
                "columns apart")
            eq(row.map._w, U.MAP_W, "看地圖 width")
        end
        local row = U.widgets.rows[1]
        ok(row.text:IsTruncated() and row.where:IsTruncated(), "row 1: a long name and a long map name are cut in their columns")
        ok(not U.widgets.rows[2].where:IsTruncated(), "row 2: 灰谷 whole")
        row._scripts.OnEnter(row)
        local lines = {}
        for _, l in ipairs(GameTooltip._lines or {}) do lines[#lines + 1] = l.text end
        local tip = table.concat(lines, "\n")
        for _, s in ipairs({ NAMES[1], NAMES[3], "希爾斯布萊德丘陵", "約剩 7 分（估計）" }) do
            ok(tip:find(s, 1, true), "the tooltip has " .. s)
        end
        C.fires, C.mapName = saved.fires, saved.mapName
        U.refresh()
    end)

    test("gftestl GF-TEST-L 5 the known list is current (each known problem still found)", function()
        local gone = {}
        if next(everSeen) == nil and #KNOWN > 0 then return end -- run alone: nothing to compare
        for _, k in ipairs(KNOWN) do if not everSeen[k] then gone[#gone + 1] = k end end
        eq(table.concat(gone, " | "), "", "known problems no longer found (take them out of KNOWN)")
    end)
end
