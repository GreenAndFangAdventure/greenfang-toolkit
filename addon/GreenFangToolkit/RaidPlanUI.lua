-- RaidPlanUI (GF-028-C): the 團隊組成規劃 window (RaidPlan.lua does the work).
-- Opened from the 冒險業務 page (「團隊規劃」 at the bottom right; no ticket
-- needed), from /gftk raid, and from the leader's right-click menu on a raid
-- ticket (「團隊規劃」, the ticket's sign-ups come in).
--   [規劃：名稱 ▼] [改名] [刪除] [人數 40 ▼]       [帶入報名者] [從名冊加人] [復原]
--   第 1 隊 .. 第 8 隊 (5 seats each; 10 / 20 people: 2 / 4 groups)
--   候補 ...
--   counts, classes
--   [存成範本] [套用範本 ▼] [範本管理 ▼] [還原刪除]
--   排給我的：... (plans others published that name me)
--   status
--   [發布] [一鍵分組] [還原分組] [一鍵分組：關] [關閉]
-- Seats: left click picks a person, a second left click on a seat (or on
-- 候補) moves or swaps; right click: 坦／補／輸出, 移到候補, 移出規劃.

local _, ns = ...

local PUI = {}
ns.RaidPlanUI = PUI
local function P() return ns.RaidPlan end
local function Raid() return ns.Raid end

PUI.WINDOW_NAME = "GreenFangToolkit_RaidPlanWindow"
PUI.WIDTH, PUI.HEIGHT = 800, 680
PUI.COL_W, PUI.SEAT_W, PUI.SEAT_H = 190, 180, 22
PUI.BENCH_SHOWN = 16
PUI.TITLE = "團隊組成規劃"
PUI.SETTING_ON, PUI.SETTING_OFF = "一鍵分組：開", "一鍵分組：關"
PUI.SETTING_TIP = "實驗功能，預設關。實機測試（「探測」的「隊伍邀請」裡「移動目標」）通過前請不要打開。打開後「一鍵分組」會照規劃把團隊裡的人移到對的小隊：戰鬥外、要隊長或助理，一次移一人，每步核對名單。"
PUI.PUBLISH_ASK = "發布「%s」？公會裡有裝工具箱的人會收到；被排進去的人只看到自己在第幾隊、什麼職責。之後可以撤回發布，但已經看過的人看過了就收不回。"
PUI.APPLY_ASK = "照「%s」分組？會先記下現在的分組，之後可以按「還原分組」放回去。戰鬥中會停下。"

local window
local planId
local picked -- { "s", i } or { "b", i }

local function now() return ns.Share.serverNow() end
function PUI.plan() return planId and P().get(planId) or nil end

local function button(parent, text, fn, w) return ns.OrdersUI.textButton(parent, text, fn, nil, w) end
local function enable(b, on) if b then b:SetEnabled(on and true or false) end end

-- GF-072-A: always asks. Without the game's box, our own (確定 / 取消); never runs unasked.
local function confirm(text, run)
    local G = ns.GuildAdmin
    if G and G.confirm and G.confirm(text, run) then return "asked" end
    ns.Widgets.confirm(text, run)
    return "asked"
end
local function ask(text, current, save)
    local G = ns.GuildAdmin
    if G and G.edit and G.edit(text, current or "", P().NAME_MAX, save) then return "asked" end
    return nil
end

-- 「|cffRRGGBB名字 姓氏|r 補」, offline grey.
function PUI.personText(m, withRole)
    P().refresh(m)
    local color
    if P().online(m) then
        local c = ns.Icons.classColor(m.class)
        color = string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
            math.floor(c[3] * 255 + 0.5))
    else
        color = "|cff808080"
    end
    local s = color .. (m.name or "?") .. "|r"
    if withRole ~= false then s = s .. " " .. (P().ROLE_NAME[m.role] or "") end
    return s
end

local function setStatus(text) PUI.note = text; PUI.refresh() end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function seatClick(ref)
    return function(self, mouse)
        local plan = PUI.plan()
        if not plan then return end
        if mouse == "RightButton" then PUI.menuFor(self, ref); return end
        PUI.pick(ref)
    end
end

local function create()
    if window then return window end
    local f = ns.popupWindow(PUI.WINDOW_NAME, PUI.WIDTH, PUI.HEIGHT)
    ns.Theme.formPanel(f)
    f:SetPoint("CENTER", 0, 0)
    ns.Widgets.draggable(f) -- GF-067-A: one drag for every window (on the screen, back in place when opened again, nothing saved)
    if f.TitleText then f.TitleText:SetText(PUI.TITLE) end
    local X, Y = 20, -40
    -- Row 1: the plan, its name, delete, the size.
    f.planButton = button(f, "規劃：", function(self) PUI.planMenu(self) end, 220)
    f.planButton:SetPoint("TOPLEFT", f, "TOPLEFT", X, Y)
    f.renameButton = button(f, "改名", function() PUI.pressRename() end)
    f.renameButton:SetPoint("LEFT", f.planButton, "RIGHT", 8, 0)
    f.deleteButton = button(f, "刪除", function() PUI.pressDelete() end)
    f.deleteButton:SetPoint("LEFT", f.renameButton, "RIGHT", 8, 0)
    f.sizeButton = button(f, "人數 40", function(self) PUI.sizeMenu(self) end, 90)
    f.sizeButton:SetPoint("LEFT", f.deleteButton, "RIGHT", 8, 0)
    f.undoButton = button(f, "復原", function() PUI.pressUndo() end)
    f.undoButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, Y)
    -- Row 2: people in.
    local Y2 = Y - ns.BUTTON_H - 8
    f.ticketButton = button(f, "帶入報名者", function(self) PUI.ticketMenu(self) end)
    f.ticketButton:SetPoint("TOPLEFT", f, "TOPLEFT", X, Y2)
    local term = ns.Themes and ns.Themes.term and ns.Themes.term("directory") or "名冊"
    f.guildButton = button(f, "從" .. term .. "加人", function(self) PUI.pressAddGuild(self) end)
    f.guildButton:SetPoint("LEFT", f.ticketButton, "RIGHT", 8, 0)
    f.counts = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.counts:SetPoint("LEFT", f.guildButton, "RIGHT", 16, 0)
    f.counts:SetJustifyH("LEFT")
    -- The groups: 4 columns x 2 rows.
    local GY = Y2 - ns.BUTTON_H - 12
    f.groups, f.seats = {}, {}
    for g = 1, 8 do
        local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
        local gx, gy = X + col * PUI.COL_W, GY - row * (24 + 5 * (PUI.SEAT_H + 2) + 10)
        local head = f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        head:SetPoint("TOPLEFT", f, "TOPLEFT", gx, gy)
        head:SetText("第 " .. g .. " 隊")
        f.groups[g] = head
        for k = 1, 5 do
            local i = (g - 1) * 5 + k
            local b = ns.Theme.button(f, nil, PUI.SEAT_W, PUI.SEAT_H)
            b.gfWidth, b.gfHeight = PUI.SEAT_W, PUI.SEAT_H
            b:SetPoint("TOPLEFT", f, "TOPLEFT", gx, gy - 22 - (k - 1) * (PUI.SEAT_H + 2))
            if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            b:SetScript("OnClick", seatClick({ "s", i }))
            b.seat = i
            f.seats[i] = b
        end
    end
    local BY = GY - 2 * (24 + 5 * (PUI.SEAT_H + 2) + 10) - 4
    f.benchHead = button(f, "候補", function() PUI.dropOnBench() end, 80)
    f.benchHead:SetPoint("TOPLEFT", f, "TOPLEFT", X, BY)
    f.bench = {}
    for k = 1, PUI.BENCH_SHOWN do
        local col, row = (k - 1) % 4, math.floor((k - 1) / 4)
        local b = ns.Theme.button(f, nil, PUI.SEAT_W, PUI.SEAT_H)
        b.gfWidth, b.gfHeight = PUI.SEAT_W, PUI.SEAT_H
        b:SetPoint("TOPLEFT", f, "TOPLEFT", X + col * PUI.COL_W, BY - ns.BUTTON_H - 4 - row * (PUI.SEAT_H + 2))
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetScript("OnClick", seatClick({ "b", k }))
        f.bench[k] = b
    end
    f.benchMore = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.benchMore:SetPoint("LEFT", f.benchHead, "RIGHT", 12, 0)
    local TY = BY - ns.BUTTON_H - 8 - 4 * (PUI.SEAT_H + 2) - 6
    f.classes = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.classes:SetPoint("TOPLEFT", f, "TOPLEFT", X, TY)
    f.classes:SetWidth(PUI.WIDTH - 40)
    f.classes:SetJustifyH("LEFT")
    -- Templates.
    local RY = TY - 24
    f.saveTemplate = button(f, "存成範本", function() PUI.pressSaveTemplate() end)
    f.saveTemplate:SetPoint("TOPLEFT", f, "TOPLEFT", X, RY)
    f.applyTemplate = button(f, "套用範本", function(self) PUI.templateMenu(self, "apply") end)
    f.applyTemplate:SetPoint("LEFT", f.saveTemplate, "RIGHT", 8, 0)
    f.manageTemplate = button(f, "範本管理", function(self) PUI.templateMenu(self, "manage") end)
    f.manageTemplate:SetPoint("LEFT", f.applyTemplate, "RIGHT", 8, 0)
    f.restoreTemplate = button(f, "還原刪除", function() PUI.pressRestoreTemplate() end)
    f.restoreTemplate:SetPoint("LEFT", f.manageTemplate, "RIGHT", 8, 0)
    -- 排給我的 and the status, above the bottom buttons.
    f.mine = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.mine:SetWidth(PUI.WIDTH - 40)
    f.mine:SetJustifyH("LEFT")
    f.mine:SetPoint("TOPLEFT", f, "TOPLEFT", X, RY - ns.BUTTON_H - 8)
    f.status = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.status:SetWidth(PUI.WIDTH - 40)
    f.status:SetJustifyH("LEFT")
    f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 16 + ns.BUTTON_H + 8)
    -- Bottom: publish, groups, the setting, close.
    f.publishButton = button(f, "發布", function() PUI.pressPublish() end, 110)
    f.publishButton:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", X, 16)
    f.applyButton = button(f, "一鍵分組", function() PUI.pressApply() end)
    f.applyButton:SetPoint("LEFT", f.publishButton, "RIGHT", 8, 0)
    f.restoreButton = button(f, "還原分組", function() PUI.pressRestore() end)
    f.restoreButton:SetPoint("LEFT", f.applyButton, "RIGHT", 8, 0)
    f.settingButton = button(f, PUI.SETTING_OFF, function() PUI.toggleSetting() end)
    f.settingButton:SetPoint("LEFT", f.restoreButton, "RIGHT", 8, 0)
    f.settingButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(PUI.SETTING_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.settingButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.closeButton = button(f, "關閉", function() f:Hide() end)
    f.closeButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:HookScript("OnShow", function() PUI.refresh() end)
    f:Hide()
    window = f
    return f
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function sameRef(a, b) return a and b and a[1] == b[1] and a[2] == b[2] end

function PUI.refresh()
    if not (window and window:IsShown()) then return end
    if ns.inCombat() then
        if not PUI.waiting then
            PUI.waiting = true
            ns.after(3, function() PUI.waiting = false; PUI.refresh() end)
        end
        return
    end
    local plan = PUI.plan()
    if not plan then
        local list = P().list()
        plan = list[1] or P().new({})
        planId = plan and plan.id
    end
    if not plan then return end
    local f = window
    f.planButton:SetText("規劃：" .. plan.name .. " ▼")
    f.sizeButton:SetText("人數 " .. plan.size .. " ▼")
    f.counts:SetText(P().countText(plan))
    local groups = P().groups(plan)
    for g = 1, 8 do
        local on = g <= groups
        if on then f.groups[g]:Show() else f.groups[g]:Hide() end
        for k = 1, 5 do
            local i = (g - 1) * 5 + k
            local b = f.seats[i]
            if on then
                local m = plan.seats[i]
                local text = m and PUI.personText(m) or "|cff808080（空）|r"
                if sameRef(picked, { "s", i }) then text = "＞" .. text end
                b:SetText(text)
                b:Show()
            else
                b:Hide()
            end
        end
    end
    for k = 1, PUI.BENCH_SHOWN do
        local b, m = f.bench[k], plan.bench[k]
        if m then
            local text = PUI.personText(m)
            if sameRef(picked, { "b", k }) then text = "＞" .. text end
            b:SetText(text)
            b:Show()
        else
            b:Hide()
        end
    end
    local more = #plan.bench - PUI.BENCH_SHOWN
    f.benchHead:SetText(string.format("候補（%d）", #plan.bench))
    f.benchMore:SetText(more > 0 and ("另有 " .. more .. " 人沒顯示") or (picked and "點「候補」把選到的人移到候補" or ""))
    f.classes:SetText(P().classText(plan))
    -- 排給我的
    local mine = P().forMe()
    if #mine > 0 then
        local parts = {}
        for k = 1, math.min(3, #mine) do
            local e = mine[k]
            parts[#parts + 1] = string.format("%s 的「%s」：%s", e.by, e.name or "?", P().myLine(e))
        end
        f.mine:SetText("排給我的：" .. table.concat(parts, "　") .. (#mine > 3 and ("　另有 " .. (#mine - 3) .. " 份") or ""))
    else
        f.mine:SetText("")
    end
    -- Status
    local st = {}
    if PUI.note then st[#st + 1] = PUI.note end
    if P().status then st[#st + 1] = P().status end
    -- GF-031-A (R13-23): a plan another character of this account published is shown, not changed here.
    local other = P().pubOther(plan)
    if other then st[#st + 1] = "由這個帳號的另一個角色發布（要更新或撤回請用那個角色）"
    elseif plan.pub then st[#st + 1] = P().dirty(plan) and "已發布（有修改還沒發布，再按一次「更新發布」）" or "已發布" end
    f.status:SetText(table.concat(st, "\n"))
    f.publishButton:SetText((plan.pub and not other) and (P().dirty(plan) and "更新發布" or "撤回發布") or "發布")
    enable(f.publishButton, not other)
    enable(f.undoButton, P().canUndo(plan))
    enable(f.restoreTemplate, P().lastDeleted ~= nil)
    enable(f.applyTemplate, #P().templates() > 0)
    enable(f.manageTemplate, #P().templates() > 0)
    local whyApply = P().whyNot(false)
    enable(f.applyButton, whyApply == nil)
    enable(f.restoreButton, P().whyNot(true) == nil)
    f.settingButton:SetText(P().groupsOn() and PUI.SETTING_ON or PUI.SETTING_OFF)
end

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------

-- open() = the last plan; open(nil, v) = a plan for raid ticket v (its own, or a new one with the sign-ups).
function PUI.open(id, v)
    local w = create()
    if v then
        local found
        for _, plan in ipairs(P().list()) do if plan.ticket == v.id then found = plan end end
        if not found then
            local D = ns.AdventureData
            found = P().new({ size = D.size(v.dungeon), dest = v.dungeon, ticket = v.id, name = D.name(v.dungeon) })
        end
        if found then
            P().importTicket(found, v)
            id = found.id
        end
    end
    if id then planId = id end
    picked = nil
    if w:IsShown() then PUI.refresh() else w:Show() end
    return w
end
function PUI.window() return window end
function PUI.isShown() return window ~= nil and window:IsShown() end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function PUI.pick(ref)
    local plan = PUI.plan()
    if not plan then return end
    PUI.note = nil
    if not picked then
        local m = ref[1] == "s" and plan.seats[ref[2]] or plan.bench[ref[2]]
        if m then picked = ref end
    elseif sameRef(picked, ref) then
        picked = nil
    else
        P().move(plan, picked, ref)
        picked = nil
    end
    PUI.refresh()
end
function PUI.picked() return picked end

local function toBench(plan, ref)
    local _, why = P().move(plan, ref, { "b" })
    picked = nil
    if why == "bench" then setStatus("候補已滿（最多 " .. P().MAX_BENCH .. " 人）。") else PUI.refresh() end
end
function PUI.dropOnBench()
    local plan = PUI.plan()
    if not (plan and picked) then return end
    toBench(plan, picked)
end

function PUI.menuFor(owner, ref)
    local plan = PUI.plan()
    local m = plan and (ref[1] == "s" and plan.seats[ref[2]] or plan.bench[ref[2]])
    if not m then return nil end
    local items = {}
    for _, r in ipairs(P().ROLES) do
        if m.role ~= r then
            items[#items + 1] = { text = "改成" .. P().ROLE_NAME[r], fn = function() P().setRole(plan, ref, r); PUI.refresh() end }
        end
    end
    if ref[1] == "s" then
        items[#items + 1] = { text = "移到候補", fn = function() toBench(plan, ref) end }
    end
    items[#items + 1] = { text = "移出規劃", fn = function() P().remove(plan, ref); picked = nil; PUI.refresh() end }
    ns.showMenu(owner, items)
    return items
end

function PUI.planMenu(owner)
    local items = {}
    for _, plan in ipairs(P().list()) do
        items[#items + 1] = { text = plan.name .. "（" .. plan.size .. " 人）" .. (P().pubOther(plan) and "　另一角色發布" or plan.pub and "　已發布" or ""),
            fn = function() planId = plan.id; picked = nil; PUI.note = nil; PUI.refresh() end }
    end
    items[#items + 1] = { text = "＋新規劃", fn = function() PUI.newPlan() end }
    ns.showMenu(owner, items)
    return items
end

function PUI.newPlan()
    local plan = P().new({})
    if plan then planId = plan.id; picked = nil; PUI.note = nil end
    PUI.refresh()
    return plan
end

function PUI.sizeMenu(owner)
    local plan = PUI.plan()
    if not plan then return nil end
    local items = {}
    for _, n in ipairs(P().SIZES) do
        items[#items + 1] = { text = n .. " 人", fn = function()
            if P().setSize(plan, n) then picked = nil end
            PUI.refresh()
        end }
    end
    ns.showMenu(owner, items)
    return items
end

function PUI.pressRename()
    local plan = PUI.plan()
    if not plan then return nil end
    return ask("規劃的名稱", plan.name, function(text) P().rename(plan, text); PUI.refresh() end)
end

function PUI.pressDelete()
    local plan = PUI.plan()
    if not plan then return nil end
    local extra = P().pubOther(plan) and "這份是另一個角色發布的，刪掉這裡的不會撤回，那個角色登入時會再出現。"
        or plan.pub and "已發布的也會一起撤回。" or ""
    return confirm("刪除規劃「" .. plan.name .. "」？刪掉就不能復原（存成範本的不受影響）。" .. extra, function()
        P().delete(plan.id)
        planId, picked = nil, nil
        PUI.refresh()
    end)
end

function PUI.pressUndo()
    local plan = PUI.plan()
    if plan and P().undoLast(plan) then picked = nil end
    PUI.refresh()
end

-- My raid tickets (not ended): pick one, its sign-ups come in.
function PUI.ticketMenu(owner)
    local plan = PUI.plan()
    if not plan then return nil end
    local items = {}
    local me = ns.Share.selfAuthor()
    local Adv = ns.Adventure
    local mine = {}
    for _, v in pairs(Adv.all()) do
        if v.leader == me and Raid().isRaid(v) and not v.closed then mine[#mine + 1] = v end
    end
    table.sort(mine, function(x, y) return (x.created or 0) > (y.created or 0) end)
    for _, v in ipairs(mine) do
        do
            items[#items + 1] = { text = ns.AdventureData.name(v.dungeon) .. "　" .. (ns.AdventureUI.timeText(v) or ""),
                fn = function()
                    local n, gone = P().importTicket(plan, v)
                    gone = gone or 0
                    -- GF-031-A (R13-36): people who left the ticket leave the plan too (復原 brings them back).
                    local text = n > 0 and ("帶入 " .. n .. " 人。") or (gone == 0 and "報名者都已經在規劃裡。" or "")
                    if gone > 0 then text = text .. "已不在單上的 " .. gone .. " 人移出規劃（可以按「復原」）。" end
                    setStatus(text)
                end }
        end
    end
    if #items == 0 then setStatus("沒有你開的團本單。也可以「從名冊加人」。"); return items end
    ns.showMenu(owner, items)
    return items
end

-- 從名冊加人 (GF-072-A, D-041 rule 9): the one roster picker (search, class
-- colours, roles); a pick comes in as before. addGuild (a typed name) stays.
PUI.PICK_NAME = "GreenFangToolkit_RaidPlanPick"
PUI.PICK_TITLE = "從名冊加人"
local function addOne(m)
    local plan = PUI.plan()
    if not plan then return end
    local where = P().add(plan, P().fromRoster(m))
    if not where then setStatus("候補已滿（最多 " .. P().MAX_BENCH .. " 人），先移掉一些人。"); return end
    setStatus((where == "b" and "加到候補：" or "加入：") .. ns.shortName(m.name))
end
PUI.addOne = addOne
function PUI.pressAddGuild(owner)
    local plan = PUI.plan()
    if not plan then return nil end
    ns.RosterPick.open({ id = PUI.PICK_NAME, title = PUI.PICK_TITLE,
        entries = function(q) return ns.RosterPick.rosterEntries(q) end,
        note = function(e) return (e.m.online and "在線" or "離線") .. "　" .. tostring(e.m.level or "") end,
        tip = function(e) return { ns.shortName(e.m.name), "按一下：加進這份規劃" } end,
        onPick = function(e) addOne(e.m) end })
    return "asked"
end
function PUI.addGuild(owner, text)
    local plan = PUI.plan()
    if not plan then return nil end
    local found = P().searchRoster(text, 12)
    if #found == 0 then setStatus("名冊裡找不到「" .. ns.str(text) .. "」。"); return {} end
    if #found == 1 then addOne(found[1]); return found end
    local items = {}
    for _, m in ipairs(found) do
        items[#items + 1] = { text = ns.shortName(m.name) .. "　" .. tostring(m.level or ""), fn = function() addOne(m) end }
    end
    ns.showMenu(owner, items)
    return items
end

function PUI.pressSaveTemplate()
    local plan = PUI.plan()
    if not plan then return nil end
    return ask("範本名稱（例如：海加爾標準）", plan.name, function(text)
        local name = P().cleanName(text)
        local function save()
            local i, how = P().saveTemplate(plan, name)
            setStatus(i and ("已存成範本「" .. name .. "」。") or (how == "full" and "範本已滿（最多 " .. P().MAX_TEMPLATES .. " 個）。" or "沒有名稱。"))
        end
        if name ~= "" and P().findTemplate(name) then
            confirm("已經有範本「" .. name .. "」，要蓋掉嗎？", save)
        else
            save()
        end
    end)
end

function PUI.templateMenu(owner, mode)
    local plan = PUI.plan()
    local items = {}
    for i, t in ipairs(P().templates()) do
        if mode == "apply" then
            items[#items + 1] = { text = t.name .. "（" .. t.size .. " 人）", fn = function()
                P().applyTemplate(plan, i); picked = nil
                setStatus("已套用範本「" .. t.name .. "」（可以按「復原」退回）。")
            end }
        else
            items[#items + 1] = { text = "改名：" .. t.name, fn = function()
                ask("範本的新名稱", t.name, function(text)
                    local ok, why = P().renameTemplate(i, text)
                    setStatus(ok and "已改名。" or (why == "taken" and "已經有同名的範本。" or "沒有名稱。"))
                end)
            end }
            items[#items + 1] = { text = "刪除：" .. t.name, fn = function()
                confirm("刪除範本「" .. t.name .. "」？這次登入內可以按「還原刪除」放回來。", function()
                    P().deleteTemplate(i)
                    setStatus("已刪除範本「" .. t.name .. "」。")
                end)
            end }
        end
    end
    if #items == 0 then return items end
    ns.showMenu(owner, items)
    return items
end

function PUI.pressRestoreTemplate()
    local d = P().lastDeleted
    if d and P().restoreTemplate() then setStatus("已放回範本「" .. d.t.name .. "」。") else PUI.refresh() end
end

function PUI.pressPublish()
    local plan = PUI.plan()
    if not plan then return nil end
    if plan.pub and not P().pubOther(plan) and not P().dirty(plan) then
        return confirm("撤回發布「" .. plan.name .. "」？已經看過的人看過了就收不回。", function()
            local ok, why = P().withdraw(plan)
            setStatus(ok and "已撤回發布。" or (P().PUBLISH_WHY[why] or "現在不能撤回。"))
        end)
    end
    return confirm(string.format(PUI.PUBLISH_ASK, plan.name), function()
        local ok, why = P().publish(plan)
        setStatus(ok and "已發布。" or (P().PUBLISH_WHY[why] or "現在不能發布。"))
    end)
end

function PUI.pressApply()
    local plan = PUI.plan()
    if not plan then return nil end
    local why = P().whyNot(false)
    if why then setStatus(P().WHY[why]); return why end
    return confirm(string.format(PUI.APPLY_ASK, plan.name), function() P().apply(plan); PUI.refresh() end)
end

function PUI.pressRestore()
    local why = P().whyNot(true)
    if why then setStatus(P().WHY[why]); return why end
    return confirm("把分組放回「一鍵分組」之前的樣子？", function() P().restore(); PUI.refresh() end)
end

function PUI.toggleSetting()
    P().setGroupsOn(not P().groupsOn())
    PUI.refresh()
    return P().groupsOn()
end

P().changed = function() if PUI.isShown() then ns.coalesce("gftk-raidplan-ui", 0.2, PUI.refresh) end end

-- The leader's right-click menu on a raid ticket: 團隊規劃 after 名單.
do
    local AUI = ns.AdventureUI
    local leaderMenu = AUI.leaderMenu
    function AUI.leaderMenu(v)
        local items = leaderMenu(v)
        if Raid().isRaid(v) then
            local at = 1
            for i, it in ipairs(items) do if it.text == "名單" then at = i + 1 end end
            table.insert(items, at, { text = "團隊規劃", fn = function() PUI.open(nil, v) end })
        end
        return items
    end
end
