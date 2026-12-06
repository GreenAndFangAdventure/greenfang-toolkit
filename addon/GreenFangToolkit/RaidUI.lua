-- RaidUI (GF-028-B; GF-028-A §6.1 P1-3, P1-4, §11.1 #3, #4): the leader's
-- 「名單」 window of a raid ticket. Opened from the leader's right-click menu on
-- their own raid ticket. 坦／補／輸出 columns (class colours, level, （團長）
-- the leader, (副) seated on the second role, grey = offline), the counts, the
-- class line, 候補 and 待審核 below. Buttons: 邀請全部已入座 (one-click invite;
-- only when the setting is on, which stays off until the probe P3 passes),
-- 轉團隊 (by hand), the setting itself, 關閉. Reads the ticket only; writes
-- nothing on the ticket.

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
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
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
    f.lower = text(f, ns.LABEL_FONT, W)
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
        if h > tallest then tallest = h end
    end
    local lower = { L.bench }
    if L.pending then lower[#lower + 1] = L.pending end
    if L.leaderLine then lower[#lower + 1] = L.leaderLine end
    lower[#lower + 1] = L.classes
    window.lower:SetText(table.concat(lower, "\n"))
    window.lower:ClearAllPoints()
    window.lower:SetPoint("TOPLEFT", window.counts, "BOTTOMLEFT", 0, -10 - tallest - 12)
    local st = {}
    if L.why == "off" then st[#st + 1] = "一鍵邀請還沒開：實機測試通過前是關的（「" .. RUI.SETTING_OFF .. "」可以打開）。"
    elseif L.why and L.why ~= "none" then st[#st + 1] = Raid().WHY[L.why] end
    if RUI.note then st[#st + 1] = RUI.note end
    if L.status then st[#st + 1] = L.status end
    window.status:SetText(table.concat(st, "\n"))
    window.status:ClearAllPoints()
    window.status:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 20, 16 + ns.BUTTON_H + 10)
    enable(window.inviteButton, L.why == nil or L.why == "none" or L.why == "full")
    enable(window.convertButton, Raid().canConvert())
    window.settingButton:SetText(Raid().inviteOn() and RUI.SETTING_ON or RUI.SETTING_OFF)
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

local function confirm(textToAsk, run)
    local G = ns.GuildAdmin
    local shown = G and G.confirm and G.confirm(textToAsk, run)
    if shown then return "asked" end
    run()
    return "done"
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
end
