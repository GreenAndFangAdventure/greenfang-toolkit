-- ProfileUI (GF-010, spec v2.0 §5.1, §5.2): the right half of the personnel
-- file page (Character.lua builds the page and calls ProfileUI.build):
--   職責定位  主職責 [坦克][治療][輸出][清除定位]  可支援 [坦克][治療][輸出]  [ ]分享
--   我的業務  my orders and adventures (read-only; a click opens the record)
--   個人需求  only once GF-009 registers a provider (Profile.setNeedsProvider)
-- and the read-only card of another member (opened from the roster).
-- Game art only: the group finder's round role icons (GameIcons role_*),
-- 16 px text, a 2-4 character name next to every icon, no sentences or time
-- stamps (近期 / 稍早 / 過期 in the tooltip).

local _, ns = ...
local str = ns.str
-- GF-070-A: the toolkit's language (Locale.lua); the Chinese text is the key.
local L, Lf, N_ = ns.L, ns.Lf, ns.N_
local function english() return ns.Locale.isEnglish() end

local ProfileUI = {}
ns.ProfileUI = ProfileUI

local P = function() return ns.Profile end

ProfileUI.X, ProfileUI.W = 600, 470
ProfileUI.ROLE_ICON = 32
ProfileUI.ROLE_STEP = 108          -- icon + 4 + a 2-3 character name + gap
-- GF-010-D: 主分身 under 天賦; 我的業務 and 個人需求 move down 38 px.
-- GF-006-K: 推薦 under 主分身; 我的業務 moves down 38 px and shows 6 rows (+N for more).
-- GF-061-A (D-038 「個人要設定的資訊集中到個人頁面」): 龍火護符 under 推薦
-- (the answer, 有 / 沒有 for myself when the toolkit cannot read it, and
-- 分享給公會: Attune.setShare, the same setting the 龍火護符 window had);
-- 我的業務 moves down 38 px and shows 5 rows (+N for more), 個人需求 stays.
-- GF-064-A (D-038 ③): the two 分享給公會 switches moved to 職工檔案 → 個人設定
-- (SettingsUI); here 職責定位 keeps 「分享給公會：開」 and a 「個人設定」 button,
-- 龍火護符 keeps 「分享：開」.
ProfileUI.Y = { head = -40, main = -76, can = -120, share = -162, talent = -200, alt = -238, rec = -276, amulet = -314,
    bizHead = -358, biz = -390, needs = -594 }
ProfileUI.BIZ_ROWS, ProfileUI.BIZ_ROW = 5, 36
ProfileUI.CARD_NAME = "GreenFangToolkit_ProfileCard"
ProfileUI.CARD_W, ProfileUI.CARD_H = 460, 340 -- GF-011-B: +40 for 天賦
ProfileUI.GAME = { t = "role_t", h = "role_h", d = "role_d" }
ProfileUI.KIND = { order = { art = "INV_Hammer_20", name = N_("委託") }, adventure = { art = "INV_Misc_Map_01", name = N_("冒險") } }
ns.Locale.register(ProfileUI.KIND, "name")
-- GF-070-A (GF-069-A B-4): English field names are wider; in English the
-- controls start further right (LABEL_DX) and the role icons sit closer.
ProfileUI.LABEL_DX, ProfileUI.LABEL_DX_EN = 70, 112
ProfileUI.ROLE_STEP_EN = 100
ProfileUI.SHIFT_EN = 40 -- the 分享 / 天賦樹 buttons
ProfileUI.AMULET_X_EN = { text = 160, textW = 86, marks = 250, share = 372 }
ProfileUI.CARD_CX, ProfileUI.CARD_CX_EN, ProfileUI.CARD_W_EN = 100, 140, 500

local panel
local controls = {}

-- A round role icon with its name (OrdersUI.iconButton, the group finder art).
local function roleButton(parent, r, onClick)
    local O = ns.OrdersUI
    local b = O.iconButton(parent, ProfileUI.ROLE_ICON, "unknown", L(P().ROLE_NAME[r]), onClick, L(P().ROLE_NAME[r]))
    ns.GameIcons.set(b.tex, ProfileUI.GAME[r])
    b.role = r
    -- GF-016: the role's name, and 「此職業通常不擔任」 when the class does not usually take it.
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L(P().ROLE_NAME[self.role]))
        if self.gfSuggested == false then GameTooltip:AddLine(ProfileUI.notSuggestedText(), 1, 0.5, 0.25) end
        GameTooltip:Show()
    end)
    return b
end

-- The game's own words when the client has them (CLASS_ROLE_NOT_RECOMMENDED), else ours.
function ProfileUI.notSuggestedText()
    local g = rawget(_G, "CLASS_ROLE_NOT_RECOMMENDED")
    if type(g) == "string" and g ~= "" then return g end
    return L(P().NOT_SUGGESTED_TIP)
end

-- A role the class does not usually take: the icon dimmer, still a switch (GF-016).
ProfileUI.NOT_SUGGESTED_ALPHA = 0.45

-- On / off look. enabled = false only before the character is known.
-- suggested = false: dimmer icon and name, the tooltip says so; it may still be chosen.
local function drawRole(b, on, enabled, suggested)
    ns.OrdersUI.setSelected(b, on)
    if enabled then
        if b.Enable then b:Enable() end
        if b.tex.SetDesaturated then b.tex:SetDesaturated(false) end
    else
        if b.Disable then b:Disable() end
        if b.tex.SetDesaturated then b.tex:SetDesaturated(true) end
        b.sel:Hide(); b.shine:Hide()
        if b.label then b.label:SetTextColor(0.5, 0.5, 0.5) end
    end
    b.gfSuggested = suggested ~= false
    if not b.gfSuggested and not on then
        b.tex:SetAlpha(ProfileUI.NOT_SUGGESTED_ALPHA)
        if b.label then b.label:SetAlpha(0.7) end
    end
    b.gfEnabled = enabled
end
ProfileUI.drawRole = drawRole

local function header(p, text, x, y)
    local h = p:CreateFontString(nil, "ARTWORK", ns.Theme.FONT.header)
    h:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    h:SetText(L(text))
    return h
end

local function fieldLabel(p, text, x, y)
    local l = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    l:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    l:SetText(L(text))
    return l
end

local function bizRow(p, i)
    local row = CreateFrame("Button", nil, p)
    row:SetSize(ProfileUI.W, ProfileUI.BIZ_ROW)
    row:SetPoint("TOPLEFT", p, "TOPLEFT", ProfileUI.X, ProfileUI.Y.biz - (i - 1) * ProfileUI.BIZ_ROW)
    row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
    ns.stripe(row.bg, i)
    row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    local function text(x, w, font, justify)
        local fs = row:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
        fs:SetPoint("LEFT", row, "LEFT", x, 0); fs:SetWidth(w); fs:SetJustifyH(justify or "LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end
    row.kind = text(32, 40)
    row.role = text(76, 40)
    row.title = text(120, 240)
    row.state = text(366, 100, ns.LABEL_FONT, "RIGHT")
    if row.SetHighlightTexture then row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD") end
    -- GF-016: a click opens the record itself; when its page no longer lists
    -- it, the personnel file stays and the tooltip says so.
    local function tip(self)
        if not self.item then return end
        ns.Widgets.rowTip(self) -- GF-UI-P: next to the mouse, beside the row
        GameTooltip:AddLine(L(self.item.title))
        GameTooltip:AddLine(Lf("%s｜%s｜%s", ProfileUI.KIND[self.item.kind].name, L(self.item.role), L(self.item.stateName)), 0.85, 0.85, 0.85)
        if self.missing == self.item.id then
            GameTooltip:AddLine(P().MISSING_TIP, 1, 0.82, 0)
            GameTooltip:AddLine(P().MISSING_DETAIL, 0.85, 0.85, 0.85)
        end
        GameTooltip:Show()
    end
    row:SetScript("OnClick", function(self)
        if not self.item then return end
        local opened, why = P().openBusiness(self.item)
        self.missing = (not opened and why == "missing") and self.item.id or nil
        if self.missing then tip(self) end
    end)
    row:SetScript("OnEnter", tip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

function ProfileUI.build(p)
    panel = p
    local X, Y = ProfileUI.X, ProfileUI.Y
    local en = english()
    local DX = en and ProfileUI.LABEL_DX_EN or ProfileUI.LABEL_DX
    local STEP = en and ProfileUI.ROLE_STEP_EN or ProfileUI.ROLE_STEP
    local SH = en and ProfileUI.SHIFT_EN or 0
    controls.head = header(p, "職責定位", X, Y.head)
    controls.mainLabel = fieldLabel(p, "主職責", X, Y.main - 6)
    controls.canLabel = fieldLabel(p, "可支援", X, Y.can - 6)
    controls.main, controls.can = {}, {}
    local x0 = X + DX
    for i, r in ipairs(P().ROLES) do
        local m = roleButton(p, r, function(self) if self.gfEnabled then P().setMain(r); ProfileUI.refresh() end end)
        m:SetPoint("TOPLEFT", p, "TOPLEFT", x0 + (i - 1) * STEP, Y.main)
        controls.main[r] = m
        local c = roleButton(p, r, function(self)
            if not self.gfEnabled then return end
            local own = P().own()
            P().setCan(r, not (own and own.can[r]))
            ProfileUI.refresh()
        end)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", x0 + (i - 1) * STEP, Y.can)
        controls.can[r] = c
    end
    -- GF-010-C: 「清除定位」 is an action (both rows at once, confirmed first), not a role.
    controls.unset = ns.OrdersUI.textButton(p, P().CLEAR_NAME, function() ProfileUI.askClear() end)
    controls.unset:SetPoint("TOPLEFT", p, "TOPLEFT", x0 + 3 * STEP, Y.main + 1)
    -- GF-064-A: the switch is on 個人設定; the line says how it is set.
    if ns.SettingsUI then
        controls.shareHint = ns.SettingsUI.hint(p, ProfileUI.shareText, "share")
        controls.shareHint.text:SetPoint("TOPLEFT", p, "TOPLEFT", X, Y.share - 6)
        controls.shareHint.button:SetPoint("TOPLEFT", p, "TOPLEFT", X + 250 + SH, Y.share)
    end
    -- GF-011-D: my own talents, the same summary the guild sees, and 「天賦樹」 (the game's window).
    controls.talentLabel = fieldLabel(p, "天賦", X, Y.talent - 6)
    controls.talentText = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    controls.talentText:SetPoint("TOPLEFT", p, "TOPLEFT", X + DX, Y.talent - 6)
    controls.talentTree = ns.OrdersUI.textButton(p, N_("天賦樹"), function()
        local me = ns.Profile and ns.Profile.selfGuid()
        if me and ns.Talents then ns.Talents.openTree(me) end
    end, 96)
    controls.talentTree:SetPoint("TOPLEFT", p, "TOPLEFT", X + 250 + SH, Y.talent)
    -- GF-010-D: 主分身 (my main, or my alts, and who names me), 「設定」 opens the 主分身 window.
    controls.altLabel = fieldLabel(p, "主分身", X, Y.alt - 6)
    controls.altText = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    controls.altText:SetPoint("TOPLEFT", p, "TOPLEFT", X + DX, Y.alt - 6)
    if controls.altText.SetWidth then controls.altText:SetWidth(340 - DX) end
    if controls.altText.SetWordWrap then controls.altText:SetWordWrap(false) end
    controls.altSet = ns.OrdersUI.textButton(p, N_("設定"), function()
        if ns.Alts and not ns.inCombat() then ns.Alts.openWindow() end
    end, 96)
    controls.altSet:SetPoint("TOPLEFT", p, "TOPLEFT", X + 350, Y.alt)
    -- GF-006-K: 推薦 (my 成交 N 單（M 人）｜推薦 K, or 不參加評價); 「明細」 opens the 推薦 window.
    controls.recLabel = fieldLabel(p, "推薦", X, Y.rec - 6)
    controls.recText = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    controls.recText:SetPoint("TOPLEFT", p, "TOPLEFT", X + DX, Y.rec - 6)
    if controls.recText.SetWidth then controls.recText:SetWidth(340 - DX) end
    if controls.recText.SetWordWrap then controls.recText:SetWordWrap(false) end
    controls.recOpen = ns.OrdersUI.textButton(p, N_("明細"), function()
        if ns.Recommend then ns.Recommend.openWindow() end
    end, 96)
    controls.recOpen:SetPoint("TOPLEFT", p, "TOPLEFT", X + 350, Y.rec)
    ProfileUI.buildAmulet(p)
    controls.bizHead = header(p, "我的業務", X, Y.bizHead)
    controls.rows = {}
    for i = 1, ProfileUI.BIZ_ROWS do controls.rows[i] = bizRow(p, i) end
    controls.bizEmpty = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    controls.bizEmpty:SetPoint("TOPLEFT", p, "TOPLEFT", X + 4, Y.biz - 8)
    controls.bizEmpty:SetText(L("沒有"))
    controls.bizMore = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    controls.bizMore:SetPoint("TOPLEFT", p, "TOPLEFT", X + 4, Y.biz - ProfileUI.BIZ_ROWS * ProfileUI.BIZ_ROW - 4)
    -- 個人需求: the place is kept; shown once GF-009 registers (spec §5.1).
    controls.needsHead = header(p, "個人需求", X, Y.needs)
    controls.needsButton = ns.OrdersUI.textButton(p, N_("查看"), function()
        local np = P().needsProvider
        if np and type(np.open) == "function" then pcall(np.open) end
    end)
    controls.needsButton:SetPoint("TOPLEFT", p, "TOPLEFT", X + 100, Y.needs + 4)
    ProfileUI.controls = controls
end

---------------------------------------------------------------------------
-- GF-061-A: 龍火護符 on my own page
---------------------------------------------------------------------------
ProfileUI.AMULET_LABEL = N_("龍火護符")
ProfileUI.AMULET_SHARE = N_("分享給公會")
ProfileUI.AMULET_MARK = { y = N_("有"), n = N_("沒有") }
ns.Locale.register(ProfileUI.AMULET_MARK) -- GF-070-A
ProfileUI.AMULET_MARK_W = { y = 48, n = 60 }

local function myAuthor() return ns.Share and ns.Share.selfAuthor() or nil end

-- Mark myself (only offered while my own toolkit has no answer: it wins).
function ProfileUI.markSelf(s)
    local At, U = ns.Attune, ns.UI
    local a = myAuthor()
    if not (At and a) then return "bad" end
    local r = At.mark(a, s)
    if U and U.amuletSay then
        U.amuletSay(r == "ok" and Lf("已把自己標成「%s」", ProfileUI.AMULET_MARK[s]) or (U.AMULET_RESULT[r] or tostring(r)))
    end
    ProfileUI.refreshAmulet()
    return r
end

function ProfileUI.buildAmulet(p)
    if not ns.Attune then return end
    local X, Y = ProfileUI.X, ProfileUI.Y
    local AX = english() and ProfileUI.AMULET_X_EN or { text = 90, textW = 110, marks = 200, share = 330 }
    controls.amuletLabel = fieldLabel(p, ProfileUI.AMULET_LABEL, X, Y.amulet - 6)
    controls.amuletText = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    controls.amuletText:SetPoint("TOPLEFT", p, "TOPLEFT", X + AX.text, Y.amulet - 6)
    if controls.amuletText.SetWidth then controls.amuletText:SetWidth(AX.textW) end
    if controls.amuletText.SetWordWrap then controls.amuletText:SetWordWrap(false) end
    controls.amuletMarks = {}
    local bx = X + AX.marks
    for _, s in ipairs({ "y", "n" }) do
        local b = ns.OrdersUI.textButton(p, ProfileUI.AMULET_MARK[s], function() ProfileUI.markSelf(s) end, ProfileUI.AMULET_MARK_W[s])
        b:SetPoint("TOPLEFT", p, "TOPLEFT", bx, Y.amulet)
        controls.amuletMarks[s] = b
        bx = bx + ProfileUI.AMULET_MARK_W[s] + 6
    end
    -- GF-064-A: 分享給公會 moved to 個人設定 (the same Attune.setShare); the state stays here.
    controls.amuletShare = ns.freeText(p:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
    controls.amuletShare:SetPoint("TOPLEFT", p, "TOPLEFT", X + AX.share, Y.amulet - 6)
    ns.Attune.onChange(function() if panel and ns.isVisible(panel) then ProfileUI.refreshAmulet() end end)
end

function ProfileUI.refreshAmulet()
    local At = ns.Attune
    if not (At and controls.amuletText) then return end
    local a = myAuthor()
    local st = a and At.stateOf(a) or { state = "unknown" }
    controls.amuletText:SetText(ns.UI and ns.UI.amuletWord and ns.UI.amuletWord(st) or L(At.SHOWN_TEXT[At.shownOf(st.state)]))
    -- My own toolkit's answer wins over any mark: no buttons then.
    local may = a ~= nil and st.src ~= "auto"
    for _, b in pairs(controls.amuletMarks) do if may then b:Show() else b:Hide() end end
    controls.amuletShare:SetText(ProfileUI.amuletShareText())
end

-- GF-064-A: the state words the page keeps for the moved switches.
ProfileUI.SHARE_NAME = N_("分享給公會")
function ProfileUI.shareText()
    local own = P().own()
    return Lf("%s：%s", L(ProfileUI.SHARE_NAME), L((own ~= nil and own.share == true) and "開" or "關"))
end
function ProfileUI.amuletShareText()
    return Lf("分享：%s", L((ns.Attune and ns.Attune.sharing()) and "開" or "關"))
end

-- GF-010-C: anything to clear (a main role or a role in 可支援)?
function ProfileUI.hasRoles(own)
    return own ~= nil and (own.main ~= nil or next(own.can or {}) ~= nil)
end

ProfileUI.CLEAR_ASK = N_("清除定位：主職責和可支援一起清空")
-- 「清除定位」: the game-style confirm box; 確定 clears both rows and redraws.
function ProfileUI.askClear()
    if not ProfileUI.hasRoles(P().own()) then return nil end
    return ns.Widgets.confirm(ProfileUI.CLEAR_ASK, function()
        P().clearRoles()
        ProfileUI.refresh()
    end)
end

function ProfileUI.refresh()
    if not panel then return end
    local Pr = P()
    local own = Pr.own()
    local class = Pr.ownClass()
    for _, r in ipairs(Pr.ROLES) do
        local enabled = own ~= nil
        local suggested = Pr.suggested(class, r, true)
        drawRole(controls.main[r], own ~= nil and own.main == r, enabled, suggested)
        -- The main role is always in 可支援: shown on, not a switch.
        local isMain = own ~= nil and own.main == r
        drawRole(controls.can[r], own ~= nil and (own.can[r] == true or isMain), enabled and not isMain, suggested)
        if isMain then ns.OrdersUI.setSelected(controls.can[r], true) end
    end
    -- GF-010-C (was GF-UI-K's gold 「未設定」): 「清除定位」 is never drawn as chosen;
    -- greyed only when there is nothing to clear (or the character is not known yet).
    ns.Theme.setSelected(controls.unset, false)
    if ProfileUI.hasRoles(own) then controls.unset:Enable() else controls.unset:Disable() end
    if controls.shareHint then controls.shareHint.refresh() end
    ProfileUI.refreshOwnTalents()
    ProfileUI.refreshAlts()
    ProfileUI.refreshRecommend()
    ProfileUI.refreshAmulet()
    -- 我的業務
    local items = Pr.myBusiness()
    for i, row in ipairs(controls.rows) do
        local it = items[i]
        row.item = it
        if it then
            local k = ProfileUI.KIND[it.kind]
            ns.Icons.set(row.icon, "Interface\\Icons\\" .. k.art)
            if row.icon.SetTexCoord then row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            row.kind:SetText(k.name)
            row.role:SetText(L(it.role))
            row.title:SetText(L(it.title))
            row.state:SetText(L(it.stateName))
            local c = it.closed and ns.COLOR.disabled or { 1, 1, 1 }
            row.title:SetTextColor(c[1], c[2], c[3])
            row.state:SetTextColor(c[1], c[2], c[3])
            row:Show()
        else
            row:Hide()
        end
    end
    if #items == 0 then controls.bizEmpty:Show() else controls.bizEmpty:Hide() end
    local extra = #items - ProfileUI.BIZ_ROWS
    controls.bizMore:SetText(extra > 0 and ("+" .. extra) or "")
    -- 個人需求
    local np = Pr.needsProvider
    if np then controls.needsHead:Show(); controls.needsButton:Show() else controls.needsHead:Hide(); controls.needsButton:Hide() end
end

---------------------------------------------------------------------------
-- Read-only card of a roster member (spec §5.1: 共用只讀角色卡)
---------------------------------------------------------------------------

-- Text for a member's roles: "坦克" / "未設定" / "未知", and 可支援 names.
function ProfileUI.rolesText(p)
    local Pr = P()
    local main = L(p.main and Pr.ROLE_NAME[p.main] or (p.state == "unknown" and Pr.UNKNOWN_NAME or Pr.UNSET_NAME))
    local can = {}
    for _, r in ipairs(Pr.ROLES) do if p.can[r] then can[#can + 1] = L(Pr.ROLE_NAME[r]) end end
    return main, (#can > 0 and table.concat(can, L("、")) or L(p.state == "unknown" and Pr.UNKNOWN_NAME or "無"))
end

-- GF-011-D: the own page's 天賦 line: 「14/32/5」 or 「讀不到」, 「天賦樹」 greyed in combat or without the window.
ProfileUI.OWN_TALENT_NONE = N_("讀不到")
function ProfileUI.refreshOwnTalents()
    local T = ns.Talents
    local me = ns.Profile and ns.Profile.selfGuid()
    local t = T and me and T.of(me) or nil
    controls.talentText:SetText(t and t.text or L(ProfileUI.OWN_TALENT_NONE))
    local mode, why = nil, "noui"
    if T and me then mode, why = T.treeMode(me) end
    if mode and ns.inCombat() then mode, why = nil, "combat" end
    controls.talentTree:SetEnabled(mode ~= nil)
    controls.talentTree.tip = mode and nil or (T and T.TREE_TIP[why] and L(T.TREE_TIP[why]) or nil)
end

-- GF-010-D: the own page's 主分身 line and 「設定」 (greyed in combat).
ProfileUI.ALT_COMBAT_TIP = N_("戰鬥中不能改")
function ProfileUI.refreshAlts()
    if not controls.altText then return end
    local A = ns.Alts
    if not A then controls.altText:SetText(""); controls.altSet:Hide(); return end
    controls.altText:SetText(A.mineText())
    local combat = ns.inCombat()
    controls.altSet:SetEnabled(not combat and A.own() ~= nil)
    controls.altSet.tip = combat and L(ProfileUI.ALT_COMBAT_TIP) or nil
    A.notify()
end

-- GF-006-K: the own page's 推薦 line and 「明細」.
function ProfileUI.refreshRecommend()
    if not controls.recText then return end
    local R = ns.Recommend
    if not R then controls.recText:SetText(""); controls.recOpen:Hide(); return end
    controls.recText:SetText(R.mineText())
    controls.recOpen:SetEnabled(R.own() ~= nil)
end

-- GF-011-B: the card's 天賦 line and 「天賦樹」 (greyed when it cannot open:
-- no talents received, no import string, in combat, or no talent window).
function ProfileUI.fillTalents(f, m)
    local T = ns.Talents
    local t = T and T.of(m.guid) or nil
    -- GF-011-D: nothing shared says so in words (my own unread talents: 未知).
    local isMe = m.guid == (ns.Profile and ns.Profile.selfGuid())
    f.talentText:SetText(t and t.text or L((T and not isMe) and T.NONE_TEXT or P().UNKNOWN_NAME))
    local mode, why = nil, "noui"
    if T and T.treeMode then mode, why = T.treeMode(m.guid) end
    if mode and ns.inCombat() then mode, why = nil, "combat" end
    f.tree:SetEnabled(mode ~= nil)
    f.tree.tip = mode and nil or (T and T.TREE_TIP[why] and L(T.TREE_TIP[why]) or nil)
    f.treeMode = mode
end

function ProfileUI.openCard(m)
    if type(m) ~= "table" then return nil end
    local f = ProfileUI.card
    -- GF-070-A: the values right of the field names start at CX (wider in English).
    local CX = english() and ProfileUI.CARD_CX_EN or ProfileUI.CARD_CX
    if not f then
        f = ns.popupWindow(ProfileUI.CARD_NAME, english() and ProfileUI.CARD_W_EN or ProfileUI.CARD_W, ProfileUI.CARD_H)
        f:SetPoint("CENTER", 0, 60)
        f:EnableMouse(true)
        ns.Widgets.draggable(f) -- GF-067-A: drag it; back in place when opened again
        ns.exclusivePopup(f)
        f.classIcon = f:CreateTexture(nil, "ARTWORK"); f.classIcon:SetSize(40, 40)
        f.classIcon:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -48)
        f.name = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT))
        f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 74, -50)
        f.info = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.info:SetPoint("TOPLEFT", f, "TOPLEFT", 74, -74)
        -- GF-010-D: 「X 的分身」 or 「分身 A、B」 (confirmed links only).
        f.altText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.altText:SetPoint("TOPLEFT", f, "TOPLEFT", 74, -96)
        fieldLabel(f, "主職責", 24, -118)
        f.mainIcon = f:CreateTexture(nil, "ARTWORK"); f.mainIcon:SetSize(28, 28)
        f.mainIcon:SetPoint("TOPLEFT", f, "TOPLEFT", CX, -112)
        f.mainText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        fieldLabel(f, "可支援", 24, -158)
        f.canIcons = {}
        for i = 1, 3 do
            local t = f:CreateTexture(nil, "ARTWORK"); t:SetSize(28, 28)
            t:SetPoint("TOPLEFT", f, "TOPLEFT", CX + (i - 1) * 36, -152)
            f.canIcons[i] = t
        end
        f.canText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.canText:SetPoint("TOPLEFT", f, "TOPLEFT", CX + 3 * 36 + 4, -158)
        fieldLabel(f, "專業", 24, -198)
        f.profs = {}
        for i = 1, 6 do
            local t = f:CreateTexture(nil, "ARTWORK"); t:SetSize(28, 28)
            t:SetPoint("TOPLEFT", f, "TOPLEFT", CX + (i - 1) * 36, -192)
            f.profs[i] = t
        end
        f.profNone = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.profNone:SetPoint("TOPLEFT", f, "TOPLEFT", CX, -198)
        f.age = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT))
        f.age:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 24, 22)
        -- GF-011-B: 天賦 (the roster's summary) and 「天賦樹」, the game's own talent window.
        fieldLabel(f, "天賦", 24, -238)
        f.talentText = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
        f.talentText:SetPoint("TOPLEFT", f, "TOPLEFT", CX, -238)
        f.tree = ns.OrdersUI.textButton(f, N_("天賦樹"), function()
            local m = f.member
            if m and ns.Talents then ns.Talents.openTree(m.guid, m.name) end
        end, 96)
        f.tree:SetPoint("TOPLEFT", f, "TOPLEFT", 200 + CX, -232)
        f.close = ns.OrdersUI.textButton(f, N_("關閉"), function() f:Hide() end, 96)
        f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 18)
        f:Hide()
        ProfileUI.card = f
    end
    f.member = m
    if f.TitleText then f.TitleText:SetText(L("職工檔案")) end
    local color = ns.Icons.classColor(m.classToken)
    ns.Icons.setClassIcon(f.classIcon, m.classToken)
    f.name:SetText(ns.shortName(m.name))
    f.name:SetTextColor(color[1], color[2], color[3])
    f.info:SetText(Lf("等級 %s　%s　%s", tostring(m.level or "?"), str(m.race), str(m.class)))
    local alt = ns.Alts and ns.Alts.cardText(m.guid) or nil
    f.altText:SetText(alt or "")
    if alt then f.altText:Show() else f.altText:Hide() end
    local p = P().roles(m.guid)
    local mainName, canNames = ProfileUI.rolesText(p)
    if p.main then
        ns.GameIcons.set(f.mainIcon, ProfileUI.GAME[p.main])
        f.mainText:ClearAllPoints(); f.mainText:SetPoint("LEFT", f.mainIcon, "RIGHT", 6, 0)
    else
        f.mainIcon:Hide()
        f.mainText:ClearAllPoints(); f.mainText:SetPoint("TOPLEFT", f, "TOPLEFT", CX, -118)
    end
    f.mainText:SetText(mainName)
    local k = 0
    for _, r in ipairs(P().ROLES) do
        if p.can[r] then k = k + 1; ns.GameIcons.set(f.canIcons[k], ProfileUI.GAME[r]) end
    end
    for i = k + 1, 3 do f.canIcons[i]:Hide() end
    f.canText:ClearAllPoints()
    f.canText:SetPoint("TOPLEFT", f, "TOPLEFT", CX + k * 36 + (k > 0 and 4 or 0), -158)
    f.canText:SetText(k > 0 and "" or canNames)
    -- Professions: the roster's shared detail (Recipes / Orders keep the real data).
    local detail = ns.UI and ns.UI.detailFor and ns.UI.detailFor(m)
    local list = detail and detail.professions or nil
    if not list then
        list = {}
        for _, name in ipairs(type(m.professions) == "table" and m.professions or {}) do list[#list + 1] = { name = str(name) } end
    end
    local shown = 0
    for i, t in ipairs(f.profs) do
        local prof = list[i]
        if prof and ns.Icons.setProfessionIcon(t, prof) then shown = shown + 1 else t:Hide() end
    end
    f.profNone:SetText(shown == 0 and L("－") or "")
    ProfileUI.fillTalents(f, m)
    f.age:SetText(L(P().ageText(p.at)))
    f:Show()
    return f
end
