-- RaidUI (GF-028-B; GF-028-A §6.1 P1-3, P1-4, §11.1 #3, #4): the leader's
-- 「名單」 window of a raid ticket. Opened from the leader's right-click menu on
-- their own raid ticket. 坦／補／輸出 columns (class colours, level, （團長）
-- the leader, (副) seated on the second role, grey = offline), the counts, the
-- class line, 候補 and 待審核 below. Buttons: 邀請全部已入座 (one-click invite;
-- only when the setting is on, which stays off until the probe P3 passes),
-- 轉團隊 (by hand), the setting itself, 關閉. Reads the ticket only; writes
-- nothing on the ticket.
-- GF-056-A (GF-054-A §3.6, batch 1-0): 加人 and 復原 (the leader adds guild
-- members by hand, toolkit or not: Adventure.leaderAdd), the mark （團長加的）,
-- and a right-click on a column or the bench line for the people added there
-- (改職責, 移到候補, 移出). Only these write, only on the leader's own ticket.
-- GF-060-A (GF-054-A §3.6, batch 1A): a 團本管理者 opens this window on other
-- leaders' raid tickets (their right-click menu: 名單) and gets 加人 and 復原
-- and the right-click for the people managers added (（某某加的）); 邀請 and
-- 轉團隊 stay the leader's. The leader sees who a manager added, may 移出 them
-- or keep them as 團長加的 (改成我加的), and is told when a manager's adds
-- stopped counting (no longer 團本管理者: right-click the line below).

local _, ns = ...

local RUI = {}
ns.RaidUI = RUI
local function Raid() return ns.Raid end

RUI.WINDOW_NAME = "GreenFangToolkit_RaidRosterWindow"
RUI.WIDTH, RUI.HEIGHT, RUI.COL_W, RUI.TOP = 660, 600, 200, 44
RUI.INVITE_LABEL = "邀請全部已入座"
RUI.CONVERT_LABEL = "轉團隊"
RUI.SETTING_ON, RUI.SETTING_OFF = "一鍵邀請：開", "一鍵邀請：關"
RUI.SETTING_TIP = "實驗功能，預設關。實機測試（「探測」的「隊伍邀請」）通過前請不要打開。打開後「邀請全部已入座」會用「名字-姓氏」邀請在線、已入座的團員；超過 5 人時第一位進隊後自動轉成團隊。"
RUI.CONVERT_ASK = "轉成團隊？遊戲不能從團隊轉回小隊；要回小隊只能解散後重新組隊。"
-- GF-056-A
RUI.ADD_LABEL, RUI.UNDO_LABEL = "加人", "復原"
RUI.ADDED_MARK = "（團長加的）"
RUI.ADD_HINT = "加的人算人數與成團；有裝工具箱的人會收到通知，也可以自己退出。舊版工具箱的人看不到團長加的人。"
RUI.ADD_ASK = "輸入要加的人的名字（可以只打一部分）"
RUI.FULL_ASK = "%s坐滿了，把%s放候補？"
RUI.LEFT_ASK = "%s自己退出過這張單，還是要加回來？"
RUI.HINT_SETTING = "raidAddHinted" -- moduleSettings("adventure"): the hint was shown once
RUI.ADD_TIP = "從公會名冊加人（沒裝工具箱的也可以），算人數與成團。在名單欄位上按右鍵可以改職責、移到候補或移出。"
-- GF-060-A
RUI.MGR_MARK = "（%s加的）"
RUI.MGR_HINT = "你是團本管理者：加的人算人數與成團，標「你的名字加的」。團長可以移出；團長移出的人你不能再加回去。舊版工具箱的人看不到。"
RUI.MGR_HINT_SETTING = "raidMgrHinted"
RUI.LAPSED = "%s加的 %d 人已失效：%s已不是團本管理者（在這一行按右鍵可以「改成我加的」）"

local window
local ticketId

-- One person: 「|cffRRGGBB名字|r 60」 (+ marks). Offline people grey.
function RUI.personText(p)
    local name = p.name or "?"
    local color
    if p.online or p.leader then
        local c = ns.Icons.classColor(p.class)
        color = string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
            math.floor(c[3] * 255 + 0.5))
    else
        color = "|cff808080"
    end
    local s = color .. name .. "|r"
    if p.level then s = s .. " " .. tostring(p.level) end
    if p.leader then s = s .. "（團長）" end
    if p.alt then s = s .. "（副）" end
    if p.added then s = s .. RUI.ADDED_MARK end -- GF-056-A
    if p.mgr then s = s .. string.format(RUI.MGR_MARK, Raid().person(p.mgr).name) end -- GF-060-A
    if not p.online and not p.leader then s = s .. "（離線）" end
    return s
end

local function roleWord(p) return Raid().ROLE_NAME[p.main or "d"] or "" end

-- The lines the window shows: { title, counts, cols = { t, h, d }, bench, pending, classes, status, why }.
function RUI.lines(v)
    local R = Raid()
    local r = R.roster(v)
    local out = { cols = {} }
    local AUI = ns.AdventureUI
    local when = AUI and AUI.timeText and AUI.timeText(v) or ""
    local leader = r.leader or (function()
        for _, role in ipairs(R.ROLES) do for _, p in ipairs(r.cols[role]) do if p.leader then return p end end end
    end)()
    out.title = string.format("%s　%s　團長 %s", ns.AdventureData.name(v.dungeon), when, leader and leader.name or "?")
    out.counts = R.countText(r)
    for _, role in ipairs(R.ROLES) do
        local lines = { string.format("%s %d/%d", R.ROLE_NAME[role], r.have[role], r.need[role]) }
        for _, p in ipairs(r.cols[role]) do lines[#lines + 1] = RUI.personText(p) end
        out.cols[role] = table.concat(lines, "\n")
    end
    local bench = {}
    for _, p in ipairs(r.bench) do bench[#bench + 1] = RUI.personText(p) .. " " .. roleWord(p) end
    out.bench = string.format("候補（%d）：%s", #r.bench, #bench > 0 and table.concat(bench, "　") or "沒有")
    if #r.pending > 0 then
        local pend = {}
        for _, p in ipairs(r.pending) do pend[#pend + 1] = RUI.personText(p) .. " " .. roleWord(p) end
        out.pending = string.format("待審核（%d）：%s", #r.pending, table.concat(pend, "　"))
    end
    if r.leader then out.leaderLine = "團長沒有佔位：" .. RUI.personText(r.leader) end
    -- GF-056-A: people I added who left by themselves (their 退出 counts).
    local left, leftMgr = {}, {}
    for a in pairs(v.selfLeft or {}) do
        local by = v.selfLeftBy and v.selfLeftBy[a]
        if by then leftMgr[#leftMgr + 1] = R.person(a).name .. string.format(RUI.MGR_MARK, R.person(by).name)
        else left[#left + 1] = R.person(a).name end
    end
    table.sort(left); table.sort(leftMgr)
    local parts = {}
    if #left > 0 then parts[#parts + 1] = "自己退出（團長加的）：" .. table.concat(left, "、") end
    if #leftMgr > 0 then parts[#parts + 1] = "自己退出：" .. table.concat(leftMgr, "、") end -- GF-060-A
    if #parts > 0 then out.selfLeft = table.concat(parts, "\n") end
    -- GF-060-A: a manager's adds that stopped counting (the leader may keep them).
    local lapsed = {}
    for by, list in pairs(ns.Adventure.lapsedBy and ns.Adventure.lapsedBy(v) or {}) do
        local who = R.person(by).name
        lapsed[#lapsed + 1] = string.format(RUI.LAPSED, who, #list, who)
    end
    table.sort(lapsed)
    if #lapsed > 0 then out.lapsed = table.concat(lapsed, "\n") end
    out.classes = R.classText(r)
    out.why = R.whyNot(v)
    out.status = R.statusText()
    return out
end

local function button(parent, text, fn) return ns.OrdersUI.textButton(parent, text, fn) end

local function text(parent, font, width)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    if fs.SetJustifyV then fs:SetJustifyV("TOP") end
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    return fs
end

local function create()
    if window then return window end
    local f = ns.popupWindow(RUI.WINDOW_NAME, RUI.WIDTH, RUI.HEIGHT)
    ns.Theme.formPanel(f)
    f:SetPoint("CENTER", 0, 0)
    ns.Widgets.draggable(f) -- GF-067-A: one drag for every window (on the screen, back in place when opened again, nothing saved)
    if f.TitleText then f.TitleText:SetText(Raid().featureName() .. "｜名單") end
    local W = RUI.WIDTH - 40
    f.head = text(f, ns.FIELD_FONT, W)
    f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -RUI.TOP)
    f.counts = text(f, ns.TITLE_FONT, W)
    f.counts:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -6)
    f.cols = {}
    for i, role in ipairs(Raid().ROLES) do
        local c = text(f, ns.LABEL_FONT, RUI.COL_W - 10)
        c:SetPoint("TOPLEFT", f.counts, "BOTTOMLEFT", (i - 1) * RUI.COL_W, -10)
        f.cols[role] = c
    end
    -- GF-056-A: a right-click on a column (or the bench line) is for the people added there.
    f.hits = {}
    local function hit(key, region)
        local b = CreateFrame("Button", nil, f)
        b:SetPoint("TOPLEFT", region, "TOPLEFT", 0, 0)
        b:SetSize(RUI.COL_W - 10, 20)
        if b.RegisterForClicks then b:RegisterForClicks("RightButtonUp") end
        b:SetScript("OnClick", function(self, mouse)
            if mouse == nil or mouse == "RightButton" then RUI.columnMenu(key, self) end
        end)
        f.hits[key] = b
        return b
    end
    for _, role in ipairs(Raid().ROLES) do hit(role, f.cols[role]) end
    f.lower = text(f, ns.LABEL_FONT, W)
    hit("bench", f.lower):SetSize(W, 20)
    f.status = text(f, ns.LABEL_FONT, W)
    -- [邀請全部已入座] [轉團隊] [一鍵邀請：關] ... [關閉]
    f.inviteButton = button(f, RUI.INVITE_LABEL, function() RUI.pressInvite() end)
    f.inviteButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 16)
    f.convertButton = button(f, RUI.CONVERT_LABEL, function() RUI.pressConvert() end)
    f.convertButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20 + f.inviteButton.gfWidth + 10, 16)
    f.settingButton = button(f, RUI.SETTING_OFF, function() RUI.toggleSetting() end)
    f.settingButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20 + f.inviteButton.gfWidth + f.convertButton.gfWidth + 20, 16)
    f.settingButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(RUI.SETTING_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.settingButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.closeButton = button(f, "關閉", function() f:Hide() end)
    f.closeButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    -- GF-056-A: ... [加人] [復原] [關閉]
    f.undoButton = button(f, RUI.UNDO_LABEL, function() RUI.pressUndo() end)
    f.undoButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20 - f.closeButton.gfWidth - 10, 16)
    f.addButton = button(f, RUI.ADD_LABEL, function() RUI.pressAdd(f.addButton) end)
    f.addButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20 - f.closeButton.gfWidth - 10 - f.undoButton.gfWidth - 10, 16)
    f.addButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(RUI.ADD_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.addButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:HookScript("OnShow", function() RUI.refresh() end)
    f:Hide()
    window = f
    return f
end

local function enable(b, on)
    if not b then return end
    b:SetEnabled(on and true or false)
end

function RUI.refresh()
    if not (window and window:IsShown()) then return end
    if ns.inCombat() then
        if not RUI.waiting then
            RUI.waiting = true
            ns.after(3, function() RUI.waiting = false; RUI.refresh() end)
        end
        return
    end
    local v = ticketId and ns.Adventure.get(ticketId)
    if not v then window:Hide(); return end
    local L = RUI.lines(v)
    window.head:SetText(L.title)
    window.counts:SetText(L.counts)
    local tallest = 0
    for role, c in pairs(window.cols) do
        c:SetText(L.cols[role])
        local h = ns.textHeight and ns.textHeight(c, RUI.COL_W - 10) or 200
        c:SetHeight(h)
        if window.hits and window.hits[role] then window.hits[role]:SetSize(RUI.COL_W - 10, math.max(20, h)) end
        if h > tallest then tallest = h end
    end
    local lower = { L.bench }
    if L.pending then lower[#lower + 1] = L.pending end
    if L.leaderLine then lower[#lower + 1] = L.leaderLine end
    if L.selfLeft then lower[#lower + 1] = L.selfLeft end -- GF-056-A
    if L.lapsed and v.leader == ns.Share.selfAuthor() then lower[#lower + 1] = L.lapsed end -- GF-060-A
    lower[#lower + 1] = L.classes
    window.lower:SetText(table.concat(lower, "\n"))
    window.lower:ClearAllPoints()
    window.lower:SetPoint("TOPLEFT", window.counts, "BOTTOMLEFT", 0, -10 - tallest - 12)
    if window.hits and window.hits.bench then
        window.hits.bench:SetSize(RUI.WIDTH - 40, math.max(20, ns.textHeight and ns.textHeight(window.lower, RUI.WIDTH - 40) or 20))
    end
    local st = {}
    if L.why == "off" then st[#st + 1] = "一鍵邀請還沒開：實機測試通過前是關的（「" .. RUI.SETTING_OFF .. "」可以打開）。"
    elseif L.why and L.why ~= "none" then st[#st + 1] = Raid().WHY[L.why] end
    if RUI.note then st[#st + 1] = RUI.note end
    if L.status then st[#st + 1] = L.status end
    window.status:SetText(table.concat(st, "\n"))
    window.status:ClearAllPoints()
    window.status:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 20, 16 + ns.BUTTON_H + 10)
    enable(window.inviteButton, L.why == nil or L.why == "none" or L.why == "full")
    enable(window.convertButton, Raid().canConvert() and not RUI.asManager(v)) -- GF-060-A: 轉團隊 stays the leader's
    window.settingButton:SetText(Raid().inviteOn() and RUI.SETTING_ON or RUI.SETTING_OFF)
    local Adv = ns.Adventure
    if RUI.asManager(v) then -- GF-060-A: someone else's ticket, as 團本管理者
        enable(window.addButton, Adv.canMgrAdd(v))
        enable(window.undoButton, Adv.canMgrAdd(v) and Adv.canMgrUndo(v.id))
    else
        enable(window.addButton, Adv.canAddTo(v)) -- GF-056-A
        enable(window.undoButton, Adv.canAddTo(v) and Adv.canAddUndo(v.id))
    end
end

function RUI.open(v)
    if not v then return nil end
    ticketId = v.id
    local w = create()
    if w:IsShown() then RUI.refresh() else w:Show() end
    return w
end
function RUI.window() return window end
function RUI.isShown() return window ~= nil and window:IsShown() end

-- GF-072-A: always asks. Without the game's box, our own (確定 / 取消); never runs unasked.
local function confirm(textToAsk, run)
    local G = ns.GuildAdmin
    local shown = G and G.confirm and G.confirm(textToAsk, run)
    if shown then return "asked" end
    ns.Widgets.confirm(textToAsk, run)
    return "asked"
end

-- 邀請全部已入座: asks once per press (what cannot be undone), then invites.
function RUI.pressInvite()
    local v = ticketId and ns.Adventure.get(ticketId)
    if not v then return nil end
    local R = Raid()
    RUI.note = nil
    local why = R.whyNot(v)
    if why then RUI.refresh(); return why end
    local list = R.toInvite(v, R.group(), ns.now())
    if #list == 0 then RUI.note = R.WHY.none; RUI.refresh(); return "none" end
    return confirm(R.askText(v, #list), function()
        local _, w = R.inviteAll(v)
        if w then RUI.note = R.WHY[w] end
        RUI.refresh()
    end)
end

function RUI.pressConvert()
    if not Raid().canConvert() then return nil end
    return confirm(RUI.CONVERT_ASK, function() Raid().convert(); RUI.refresh() end)
end

function RUI.toggleSetting()
    Raid().setInviteOn(not Raid().inviteOn())
    RUI.refresh()
    return Raid().inviteOn()
end

---------------------------------------------------------------------------
-- GF-056-A: 加人, the right-click menus, 復原
---------------------------------------------------------------------------

local function A() return ns.Adventure end
local function current() return ticketId and A().get(ticketId) or nil end
local function say(note) RUI.note = note; RUI.refresh() end
local function nameOf(a) return Raid().person(a).name end
local function settings()
    local F = ns.Framework
    return F and F.moduleSettings and F.moduleSettings("adventure") or {}
end

-- GF-060-A: on someone else's ticket I act as 團本管理者 (when I am one; else
-- the leader's path answers 「只有開這張單的團長可以加人」 as before).
function RUI.asManager(v)
    return v ~= nil and v.leader ~= ns.Share.selfAuthor() and ns.RaidWish ~= nil and ns.RaidWish.Rank.isManager()
end
local function ops(v)
    local Adv = A()
    if RUI.asManager(v) then
        return { blocked = Adv.mgrBlocked, check = Adv.mgrAddCheck, add = Adv.mgrAdd, change = Adv.mgrChange,
            remove = Adv.mgrRemove, undo = Adv.mgrUndoLast, hint = RUI.MGR_HINT, hintKey = RUI.MGR_HINT_SETTING }
    end
    return { blocked = Adv.addBlocked, check = Adv.addCheck, add = Adv.leaderAdd, change = Adv.leaderAddChange,
        remove = Adv.leaderAddRemove, undo = Adv.addUndoLast, hint = RUI.ADD_HINT, hintKey = RUI.HINT_SETTING }
end
RUI.ops = ops

-- 加人: the hint once (舊版看不到), then the one roster picker (GF-072-A,
-- D-041 rule 9: search, class colours, roles); a pick goes on to the role as before.
RUI.PICK_NAME = "GreenFangToolkit_RaidAddPick"
RUI.PICK_TITLE = "加人：從公會名冊選"
function RUI.openPick(owner)
    return ns.RosterPick.open({ id = RUI.PICK_NAME, title = RUI.PICK_TITLE,
        entries = function(q) return ns.RosterPick.rosterEntries(q, nil, true) end,
        note = function(e) return (e.m.online and "在線" or "離線") .. "　" .. tostring(e.m.level or "") end,
        tip = function(e) return { nameOf(e.a), "按一下：選職責後加入" } end,
        onPick = function(e) RUI.roleMenu(e.a, owner) end })
end
function RUI.pressAdd(owner)
    local v = current()
    local o = ops(v)
    local why = o.blocked(v)
    if why then say(A().ADD_WHY[why]); return why end
    local function next() RUI.openPick(owner); return "asked" end
    if not settings()[o.hintKey] then
        return confirm(o.hint, function() settings()[o.hintKey] = true; next() end)
    end
    return next()
end

-- A typed name: one match goes on to the role, several: a menu of names.
function RUI.addByName(text, owner)
    local found = {}
    for _, m in ipairs(ns.RaidPlan.searchRoster(text, 12)) do
        local a = m.guid and ns.Share.authorOf(m.guid)
        if a then found[#found + 1] = { m = m, a = a } end
    end
    if #found == 0 then say("名冊裡找不到「" .. ns.str(text) .. "」。"); return {} end
    if #found == 1 then return RUI.roleMenu(found[1].a, owner) end
    local items = {}
    for _, x in ipairs(found) do
        items[#items + 1] = { text = ns.shortName(x.m.name) .. "　" .. tostring(x.m.level or ""),
            fn = function() RUI.roleMenu(x.a, owner) end }
    end
    ns.showMenu(owner, items)
    return items
end

-- 坦／補／輸出 for a (the suggested one first).
function RUI.roleMenu(a, owner)
    local v = current()
    local c = ops(v).check(v, a)
    if not c.can then say(A().ADD_WHY[c.why] or c.why); return nil end
    local R = Raid()
    local items = { { text = "加入 " .. nameOf(a) .. "：選職責", header = true } }
    local order = { c.role }
    for _, r in ipairs(R.ROLES) do if r ~= c.role then order[#order + 1] = r end end
    for i, r in ipairs(order) do
        items[#items + 1] = { text = R.ROLE_NAME[r] .. (i == 1 and "（建議）" or ""), fn = function() RUI.addAs(a, r) end }
    end
    ns.showMenu(owner, items)
    return items
end

-- Add a as role: asks first when they left by themselves, and when the role is full.
function RUI.addAs(a, role)
    local v = current()
    local o = ops(v)
    local c = o.check(v, a)
    if not c.can then say(A().ADD_WHY[c.why] or c.why); return nil end
    local R = Raid()
    local name = nameOf(a)
    local function done(ok, why)
        if not ok then say(A().ADD_WHY[why] or "加不進去。"); return end
        local nv = current()
        local place = A().placeOn(nv, a)
        local s = (c.place == "p" or c.place == "w") and (name .. " 已經報名，已核准入座（" .. R.ROLE_NAME[role] .. "）。")
            or (place == "w" and ("已把 " .. name .. " 放候補（" .. R.ROLE_NAME[role] .. "）。"))
            or ("已加入 " .. name .. "（" .. R.ROLE_NAME[role] .. "）。")
        if c.reach ~= "yes" then s = s .. "對方可能沒裝工具箱，不會收到通知。" end
        if A().myTicketBytes() > A().ADD_BIG then s = s .. "你的冒險單資料快滿了，請清掉結束的單。" end
        say(s)
    end
    local function add() done(o.add(ticketId, a, role)) end
    local function seat()
        if (v.seats and (v.seats[role] or 0) <= 0) and c.place ~= "w" then
            return confirm(string.format(RUI.FULL_ASK, R.ROLE_NAME[role], name), add)
        end
        return add()
    end
    if c.left then return confirm(string.format(RUI.LEFT_ASK, name), seat) end
    return seat()
end

-- The people I added in a column ("t" / "h" / "d") or on the bench ("bench").
-- GF-060-A: and the ones managers added (the leader sees both; a manager those).
function RUI.addedIn(key)
    local v = current()
    if not v then return {} end
    local r = Raid().roster(v)
    local out = {}
    local mgr = RUI.asManager(v)
    for _, p in ipairs(key == "bench" and r.bench or r.cols[key] or {}) do
        if (p.added and not mgr) or p.mgr then out[#out + 1] = p end
    end
    -- The leader: people whose manager's add stopped counting, on the bench line.
    if key == "bench" and not mgr then
        for a in pairs(v.lapsed or {}) do
            local p = Raid().person(a)
            p.lapsed = true
            out[#out + 1] = p
        end
    end
    return out
end

-- Right-click on a column: one person added there -> their menu; several -> pick one.
function RUI.columnMenu(key, owner)
    local v = current()
    local canLead, canMgr = A().canAddTo(v), RUI.asManager(v) and A().canMgrAdd(v)
    if not (canLead or canMgr) then return nil end
    local list = RUI.addedIn(key)
    if #list == 0 then return nil end
    local function menuFor(p)
        if p.added then return RUI.personMenu(p.a, owner) end
        return RUI.managedMenu(p.a, owner)
    end
    if #list == 1 then return menuFor(list[1]) end
    local items = { { text = canMgr and "團本管理者加的人" or "團長或團本管理者加的人", header = true } }
    for _, p in ipairs(list) do
        local mark = p.added and RUI.ADDED_MARK or p.mgr and string.format(RUI.MGR_MARK, Raid().person(p.mgr).name) or "（已失效）"
        items[#items + 1] = { text = p.name .. mark, fn = function() menuFor(p) end }
    end
    ns.showMenu(owner, items)
    return items
end

-- GF-060-A: a person a manager added. The leader: 改成我加的, 移出. A manager:
-- 改職責, 移到候補 / 回到名單, 移出.
function RUI.managedMenu(a, owner)
    local v = current()
    if not v then return nil end
    local R = Raid()
    local name = nameOf(a)
    local function run(ok, why, s) say(ok and s or (A().ADD_WHY[why] or "改不了。")) end
    local x = (v.managed and v.managed[a]) or nil
    if not RUI.asManager(v) then
        local lapsed = v.lapsed and v.lapsed[a]
        if not (x or lapsed) then return nil end
        local by = (x and x.by) or (lapsed and lapsed.by)
        local items = { { text = name .. string.format(RUI.MGR_MARK, R.person(by).name), header = true } }
        items[#items + 1] = { text = "改成我加的", fn = function()
            run(A().leaderAdopt(ticketId, a), nil, name .. " 改成團長加的（可以按「復原」）。")
        end }
        if x then
            items[#items + 1] = { text = "移出", fn = function()
                run(A().leaderRemoveManaged(ticketId, a), nil, "已移出 " .. name .. "（團本管理者不能再加回；可以按「復原」）。")
            end }
        end
        ns.showMenu(owner, items)
        return items
    end
    if not x then return nil end
    local items = { { text = name .. string.format(RUI.MGR_MARK, R.person(x.by).name), header = true } }
    for _, r in ipairs(R.ROLES) do
        if r ~= x.role then
            items[#items + 1] = { text = "改成" .. R.ROLE_NAME[r], fn = function()
                run(A().mgrChange(ticketId, a, { role = r }), nil, name .. " 改成" .. R.ROLE_NAME[r] .. "。")
            end }
        end
    end
    items[#items + 1] = { text = x.bench and "回到名單" or "移到候補", fn = function()
        local ok, why = A().mgrChange(ticketId, a, { bench = not x.bench })
        run(ok, why, name .. (x.bench and " 回到名單（沒有空位就排候補）。" or " 移到候補。"))
    end }
    items[#items + 1] = { text = "移出", fn = function()
        local ok, why = A().mgrRemove(ticketId, a)
        run(ok, why, "已移出 " .. name .. "（可以按「復原」）。")
    end }
    ns.showMenu(owner, items)
    return items
end

-- 改職責, 移到候補 / 回到名單, 移出 for a person I added.
function RUI.personMenu(a, owner)
    local v = current()
    local x = v and v.added and v.added[a]
    if not x then return nil end
    local R = Raid()
    local name = nameOf(a)
    local function run(ok, why, s) say(ok and s or (A().ADD_WHY[why] or "改不了。")) end
    local items = { { text = name .. RUI.ADDED_MARK, header = true } }
    for _, r in ipairs(R.ROLES) do
        if r ~= x.role then
            items[#items + 1] = { text = "改成" .. R.ROLE_NAME[r], fn = function()
                run(A().leaderAddChange(ticketId, a, { role = r }), nil, name .. " 改成" .. R.ROLE_NAME[r] .. "。")
            end }
        end
    end
    if x.bench then
        items[#items + 1] = { text = "回到名單", fn = function()
            local ok, why = A().leaderAddChange(ticketId, a, { bench = false })
            run(ok, why, name .. " 回到名單（沒有空位就排候補）。")
        end }
    else
        items[#items + 1] = { text = "移到候補", fn = function()
            local ok, why = A().leaderAddChange(ticketId, a, { bench = true })
            run(ok, why, name .. " 移到候補。")
        end }
    end
    items[#items + 1] = { text = "移出", fn = function()
        local ok, why = A().leaderAddRemove(ticketId, a)
        run(ok, why, "已移出 " .. name .. "（可以按「復原」）。")
    end }
    ns.showMenu(owner, items)
    return items
end

function RUI.pressUndo()
    local ok, why, a = ops(current()).undo(ticketId)
    if ok then say("已復原：" .. nameOf(a) .. "。")
    else say(why == "none" and "沒有可以復原的。" or (A().ADD_WHY[why] or "復原不了。")) end
    return ok
end

ns.Raid.changed = function() if RUI.isShown() then ns.coalesce("gftk-raid-ui", 0.2, RUI.refresh) end end
ns.Adventure.onChange(function() if RUI.isShown() then ns.coalesce("gftk-raid-ui", 0.2, RUI.refresh) end end)

-- The leader's right-click menu on a raid ticket: 名單 first.
do
    local AUI = ns.AdventureUI
    local leaderMenu = AUI.leaderMenu
    function AUI.leaderMenu(v)
        local items = leaderMenu(v)
        if Raid().isRaid(v) then table.insert(items, 1, { text = "名單", fn = function() RUI.open(v) end }) end
        return items
    end
    -- GF-060-A: a 團本管理者's right-click on someone else's open raid ticket: 名單.
    local otherMenu = AUI.otherMenu
    function AUI.otherMenu(v)
        local items = otherMenu and otherMenu(v) or {}
        if Raid().isRaid(v) and ns.Adventure.canMgrAdd(v) then
            table.insert(items, 1, { text = "名單（團本管理者）", fn = function() RUI.open(v) end })
        end
        return items
    end
end
