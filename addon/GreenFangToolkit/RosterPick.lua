-- GF-072-A (D-041 rule 7 and 9): one 「從名冊選人」 for the whole toolkit.
--
-- RP.panel(parent, opts): a search box (typing narrows at once), rows of
-- [定位圖標] 名字 (class colour, darker when offline) and a note, an optional
-- button on each row, 上一頁／下一頁. Embedded in a window (冒險單邀請) or in
-- RP.open's own small window (團本名單加人, 團隊規劃從名冊加人, 團本意願加人).
-- RP.roleIcons(parent, size): the main role at full strength, the roles one
-- can support fainter, the words on mouse-over; nothing for a member with no
-- role data (Profile.roles, read-only).
--
-- Nothing is saved here and nothing goes on the wire: each caller keeps its
-- own list (who may be picked) and its own callback (what a pick does).
-- Drawn again only on a typed letter, a click or a page (no timer, no event).

local _, ns = ...

local RP = {}
ns.RosterPick = RP

local function str(v) return ns.str(v) end

RP.ROWS, RP.ROW_H = 10, 28
RP.ICON = 16
RP.DIM = 0.4 -- 可支援: fainter than the main role
RP.ROLE_KEY = { t = "role_t", h = "role_h", d = "role_d" }
RP.ROLE_ORDER = { "t", "h", "d" }
RP.ROLE_NAME = { t = "坦", h = "補", d = "輸出" }
RP.PAGE = "%d／%d 頁（%d 人）"
RP.SEARCH = "搜尋名字"
RP.NONE = "找不到這個名字"
RP.TIP_MAIN = "主要定位：%s"
RP.TIP_CAN = "可支援：%s"

---------------------------------------------------------------------------
-- 定位圖標
---------------------------------------------------------------------------

-- The roles to show for a guid: { { role, main = true/false }, ... }, main first.
-- Empty when there is nothing known (no data, no error).
-- main (optional): the role that counts here (團本意願: a 管理者設定 may say
-- another); the rest of 可支援 still comes from Profile.
function RP.roleList(guid, main)
    local Pr = ns.Profile
    local p
    if Pr and Pr.roles and str(guid) ~= "" then
        local okP, got = pcall(Pr.roles, guid)
        if okP and type(got) == "table" then p = got end
    end
    p = p or { can = {} }
    if main and not RP.ROLE_KEY[main] then main = nil end
    main = main or p.main
    local out = {}
    if main and RP.ROLE_KEY[main] then out[1] = { role = main, main = true } end
    p = { main = main, can = p.can }
    for _, r in ipairs(RP.ROLE_ORDER) do
        if r ~= p.main and type(p.can) == "table" and p.can[r] then out[#out + 1] = { role = r, main = false } end
    end
    return out
end

-- The mouse-over lines: 主要定位：坦 / 可支援：補、輸出.
function RP.roleTip(list)
    local main, can = nil, {}
    for _, x in ipairs(list or {}) do
        if x.main then main = ns.L(RP.ROLE_NAME[x.role]) else can[#can + 1] = ns.L(RP.ROLE_NAME[x.role]) end
    end
    local lines = {}
    if main then lines[#lines + 1] = ns.Lf(RP.TIP_MAIN, main) end
    if #can > 0 then lines[#lines + 1] = ns.Lf(RP.TIP_CAN, table.concat(can, ns.L("、"))) end
    return lines
end

local function showTip(owner, lines)
    if not (GameTooltip and lines and #lines > 0) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    for i, l in ipairs(lines) do
        if i == 1 then GameTooltip:AddLine(l, 1, 1, 1, true) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
    end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
RP.showTip, RP.hideTip = showTip, hideTip

-- Three small textures in a frame; f.set(guid, main) fills them, f.width = the room used.
-- noMouse: on a clickable row (the row's own tooltip adds RP.roleTip; the
-- icons must not take the click away from the row).
function RP.roleIcons(parent, size, noMouse)
    size = size or RP.ICON
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size * 3 + 4, size)
    f.icons = {}
    for i = 1, 3 do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetSize(size, size)
        t:SetPoint("LEFT", f, "LEFT", (i - 1) * (size + 2), 0)
        t:Hide()
        f.icons[i] = t
    end
    f.list = {}
    if not noMouse then
        if f.EnableMouse then f:EnableMouse(true) end
        f:SetScript("OnEnter", function(self) showTip(self, RP.roleTip(self.list)) end)
        f:SetScript("OnLeave", hideTip)
    end
    function f.set(guid, main)
        local list = RP.roleList(guid, main)
        f.list = list
        for i, t in ipairs(f.icons) do
            local x = list[i]
            if x and ns.GameIcons.set(t, RP.ROLE_KEY[x.role]) then
                if t.SetAlpha then t:SetAlpha(x.main and 1 or RP.DIM) end
                t.role, t.main = x.role, x.main
            else
                t:Hide(); t.role, t.main = nil, nil
            end
        end
        f.width = #list > 0 and (#list * (size + 2)) or 0
        if #list > 0 then f:Show() else f:Hide() end
        return list
    end
    return f
end

-- The guild roster as entries { m, a }: part of a name narrows it; keep(m, a)
-- (optional) leaves people out; online first, then by name.
function RP.rosterEntries(query, keep, needAuthor)
    local snap = ns.Roster and ns.Roster.current and ns.Roster.current()
    local key = ns.keyName(str(query):match("^%s*(.-)%s*$"))
    local S = ns.Share
    local out = {}
    for _, m in ipairs(snap and snap.members or {}) do
        local a = m.guid and S and S.authorOf(m.guid) or nil
        if (a or not needAuthor) and (key == "" or ns.keyName(ns.shortName(m.name)):find(key, 1, true))
            and (not keep or keep(m, a)) then
            out[#out + 1] = { m = m, a = a }
        end
    end
    table.sort(out, function(x, y)
        if (x.m.online or false) ~= (y.m.online or false) then return x.m.online == true end
        return ns.keyName(x.m.name) < ns.keyName(y.m.name)
    end)
    return out
end

-- A name in its class colour; offline: the same colour, darker (still readable
-- as offline). m = a roster member (classToken, online).
RP.OFFLINE_DIM = 0.55
function RP.colorName(fs, m)
    m = m or {}
    local cc = ns.Icons.classColor(m.classToken or m.class)
    local k = m.online == false and RP.OFFLINE_DIM or 1
    fs:SetTextColor(cc[1] * k, cc[2] * k, cc[3] * k)
    return cc, k
end

---------------------------------------------------------------------------
-- The list panel
---------------------------------------------------------------------------

-- The default entry is { m = roster member, a = author (optional) }.
local function entryName(opts, e)
    if opts.name then return opts.name(e) end
    return ns.shortName(e.m and e.m.name)
end
local function entryGuid(opts, e)
    if opts.guid then return opts.guid(e) end
    return e.m and e.m.guid
end

-- opts = { width, rows, rowH, x, y (the search line's top left in parent),
--   entries(query) -> list, name(e), guid(e), note(e) -> text,
--   button(e) -> text, enabled, mode (nil = no button), onButton(e, button),
--   onPick(e) (a click on the row), tip(e) -> lines, onDraw(list, p), noteX, noteW, searchLabel }
function RP.panel(parent, opts)
    local T, O = ns.Theme, ns.OrdersUI
    local p = { opts = opts, rows = {}, list = {}, page = 1, pages = 1 }
    local width = opts.width or 420
    local rowH = opts.rowH or RP.ROW_H
    local nRows = opts.rows or RP.ROWS
    local x0, y0 = opts.x or 16, opts.y or -40
    p.search = T.editBox(parent, opts.searchW or 200, ns.BUTTON_H)
    p.search:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, y0)
    if p.search.SetMaxLetters then p.search:SetMaxLetters(24) end
    p.search:SetScript("OnTextChanged", function() p.page = 1; p.draw() end)
    p.searchHint = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    p.searchHint:SetPoint("LEFT", p.search, "RIGHT", 8, 0)
    p.searchHint:SetText(opts.searchLabel or RP.SEARCH)
    local top = y0 - ns.BUTTON_H - 8
    local noteX = opts.noteX or 200
    for i = 1, nRows do
        local r = CreateFrame("Button", nil, parent)
        r:SetSize(width, rowH)
        r:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, top - (i - 1) * rowH)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        T.stripe(r.bg, i)
        r.roles = RP.roleIcons(r, RP.ICON, true)
        r.roles:SetPoint("LEFT", r, "LEFT", 6, 0)
        r.name = ns.freeText(r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        r.name:SetPoint("LEFT", r, "LEFT", 6 + RP.ICON * 3 + 10, 0)
        r.name:SetWidth(noteX - (RP.ICON * 3 + 16)); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.note = ns.freeText(r:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT or ns.LABEL_FONT))
        r.note:SetPoint("LEFT", r, "LEFT", noteX, 0)
        r.note:SetWidth(opts.noteW or (width - noteX - (opts.button and 104 or 8))); r.note:SetJustifyH("LEFT")
        if r.note.SetWordWrap then r.note:SetWordWrap(false) end
        if opts.button then
            r.go = O.textButton(r, "", function(self) if opts.onButton and self.x then opts.onButton(self.x, self) end end, 90, 90)
            r.go:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        end
        r:SetScript("OnClick", function(self) if self.x and opts.onPick then opts.onPick(self.x) end end)
        r:SetScript("OnEnter", function(self)
            if not self.x then return end
            local lines = {}
            for _, l in ipairs(opts.tip and opts.tip(self.x) or { entryName(opts, self.x) }) do lines[#lines + 1] = l end
            for _, l in ipairs(RP.roleTip(self.roles.list)) do lines[#lines + 1] = l end
            showTip(self, lines)
        end)
        r:SetScript("OnLeave", hideTip)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, delta)
            p.page = math.max(1, math.min(p.pages, p.page - (tonumber(delta) or 0))); p.draw()
        end)
        p.rows[i] = r
    end
    local y = top - nRows * rowH - 8
    p.prev = O.textButton(parent, "上一頁", function() p.page = math.max(1, p.page - 1); p.draw() end, 80)
    p.next = O.textButton(parent, "下一頁", function() p.page = math.min(p.pages, p.page + 1); p.draw() end, 80)
    p.pageText = ns.freeText(parent:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    p.prev:SetPoint("TOPLEFT", parent, "TOPLEFT", x0, y)
    p.pageText:SetPoint("LEFT", p.prev, "RIGHT", 10, 0)
    p.next:SetPoint("LEFT", p.pageText, "RIGHT", 10, 0)
    p.bottom = y - ns.BUTTON_H -- where the panel ends (the caller's next line)

    function p.draw()
        local list = opts.entries(str(p.search:GetText())) or {}
        p.list = list
        p.pages = math.max(1, math.ceil(#list / nRows))
        p.page = math.min(math.max(1, p.page), p.pages)
        p.pageText:SetText(#list == 0 and ns.L(opts.empty or RP.NONE) or ns.Lf(RP.PAGE, p.page, p.pages, #list))
        ns.Widgets.setEnabled(p.prev, p.page > 1)
        ns.Widgets.setEnabled(p.next, p.page < p.pages)
        for i, r in ipairs(p.rows) do
            local e = list[(p.page - 1) * nRows + i]
            r.x = e
            if r.go then r.go.x = e end
            if e then
                local m = e.m or {}
                r.roles.set(entryGuid(opts, e))
                r.name:SetText(entryName(opts, e))
                RP.colorName(r.name, m)
                r.note:SetText(opts.note and opts.note(e) or "")
                if r.go then
                    local text, enabled, mode = opts.button(e)
                    r.go:SetText(text or "")
                    r.go.mode = mode
                    ns.Widgets.setEnabled(r.go, enabled and true or false)
                end
                r:Show()
            else
                r:Hide()
            end
        end
        if opts.onDraw then opts.onDraw(list, p) end
        return list
    end
    function p.reset()
        p.page = 1
        p.search:SetText("")
    end
    return p
end

---------------------------------------------------------------------------
-- RP.open: the panel in its own small window. A click on a row picks that
-- member: the window closes, then opts.onPick(entry) (the caller's own next
-- step, as before). The X, ESC or the search box's ESC: nothing picked.
---------------------------------------------------------------------------

RP.windows = {}
-- opts = panel opts + { id (the frame name), title, onPick(e) }
function RP.open(opts)
    local name = opts.id or "GreenFangToolkit_RosterPick"
    local f = RP.windows[name]
    local width = opts.width or 420
    local nRows = opts.rows or RP.ROWS
    if not f then
        local h = 40 + ns.BUTTON_H + 8 + nRows * (opts.rowH or RP.ROW_H) + 8 + ns.BUTTON_H + 20
        f = ns.popupWindow(name, width + 40, h)
        f:SetPoint("CENTER", 0, 0)
        ns.Widgets.draggable(f)
        local popts = {}
        for k, v in pairs(opts) do popts[k] = v end
        popts.x, popts.y = 20, -40
        popts.onPick = function(e)
            local fn = f.onPick
            f:Hide()
            if fn then fn(e) end
        end
        popts.entries = function(q) return f.entries and f.entries(q) or {} end
        f.panel = RP.panel(f, popts)
        f.panel.search:SetScript("OnEscapePressed", function() f:Hide() end)
        f:Hide()
        RP.windows[name] = f
    end
    if f.TitleText then f.TitleText:SetText(ns.L(opts.title or "")) end
    f.onPick, f.entries = opts.onPick, opts.entries
    f.panel.reset()
    f:Show()
    if f.panel.search.SetFocus then f.panel.search:SetFocus() end
    f.panel.draw()
    return f
end
function RP.window(name) return RP.windows[name or "GreenFangToolkit_RosterPick"] end
