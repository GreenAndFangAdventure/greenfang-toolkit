-- GuildThanksUI (GF-049-A): the 感謝名單 view. GF-063-A (D-038 補充①): the
-- second view of the page 公會銀行 (GuildBankUI.addPageView), on its sub-tab
-- row next to 存款與紀錄 (was a hidden view of 臨時黑箱 with 「回公會銀行」). One row per member whose
-- deposits reached a threshold: the name, the threshold, about when, whose
-- toolkit knows it. The latest first: no rank, no amounts (GuildThanks.lua).
-- 不要列出我 / 重新列出我 for oneself; the guild master also sees 隱藏 / 恢復.
-- GF-067-A (D-038 ③): 不要列出我 is the switch 感謝名單 on 職工檔案 → 個人設定
-- (the same GuildThanks.setOut, the same question first); here one line,
-- 「感謝名單：有列出我」, and 「個人設定」 (SettingsUI.hint).
-- build() makes the rows once; draw() only sets text and shows / hides.

local _, ns = ...

local UI = {}
ns.GuildThanksUI = UI

UI.KEY, UI.ROW_H, UI.W, UI.BOTTOM = "guildthanks", ns.PAGE_ROW or 36, 1060, 40
UI.COL = { name = 8, gold = 330, when = 520, by = 740, hide = 80 }
UI.HEADINGS = { { "會友", 8, 300 }, { "累積捐款達到", 330, 180 }, { "大約達成日期", 520, 210 }, { "誰的工具箱算出來的", 740, 200 } }
UI.INTRO = "謝謝每一位捐款給公會的會友。只算存入公會銀行的金幣，依達成日期排，不是名次。"
UI.SINCE = "從 %s 起算（工具箱裡最早的金幣紀錄），更早的捐款遊戲沒有留下，算不到。"
UI.NO_SINCE = "還沒有金幣紀錄：有會友在遊戲裡打開公會銀行後才會開始算。"
UI.ME_STATE = "感謝名單：%s" -- GF-067-A (was the button 不要列出我 / 重新列出我)
UI.ME_HINT_W = 160
UI.TEXT_W = UI.W - 380 -- the results' line left of it (短句：已隱藏…, 已恢復)
UI.ASK_HIDE = "把 %s 從感謝名單隱藏？會友的名單上也不會顯示，之後可以按「恢復」。"
UI.DONE = { hide = "已隱藏，會友那邊稍後也會更新", show = "已恢復" }
UI.OUT_TEXT = "你選擇了不列出自己。"
UI.NONE = { "還沒有會友的捐款累積達到 %d 金", "達到後會出現在這裡" }
UI.LOADING = "公會名冊還在載入，稍等一下"
UI.MORE_TEXT = "還有 %d 位，用滑鼠滾輪往下看"

local c = { rows = {}, heads = {}, hides = {}, offset = 0 }
UI.c = c
local function TH() return ns.GuildThanks end

local function text(parent, font, x, y, w)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function say(r, done)
    c.result:SetText(r == "ok" and done or TH().RESULT[r] or tostring(r))
    UI.draw()
end

function UI.meText()
    local SU = ns.SettingsUI
    return string.format(UI.ME_STATE, SU and SU.thanksText and SU.thanksText() or "")
end
function UI.pressHide(e)
    if not e then return end
    if e.hidden then return say(TH().setHidden(e.n, false), UI.DONE.show) end
    ns.Widgets.confirm(string.format(UI.ASK_HIDE, ns.shortName(e.n)), function() say(TH().setHidden(e.n, true), UI.DONE.hide) end)
end

function UI.build(p)
    local X, top = ns.BankUI.X, ns.BankUI.Y.status
    local W = ns.Widgets
    local h = (p.GetHeight and ns.num(p:GetHeight())) or 0
    if h < 300 then h = ns.BankUI.VIEW_H end
    c.intro = text(p, ns.LABEL_FONT, X, top, UI.W - 140)
    c.intro:SetText(UI.INTRO)
    c.since = text(p, ns.DISABLED_FONT, X, top - 26, UI.W - 140)
    -- GF-067-A: 「感謝名單：有列出我」 and 「個人設定」 at the right, on the results'
    -- line (was 不要列出我, under the 起算 line).
    local SU = ns.SettingsUI
    if SU and SU.hint then
        c.meHint = SU.hint(p, UI.meText, "share")
        local bw = c.meHint.button.gfWidth or 96
        c.meHint.button:SetPoint("TOPRIGHT", p, "TOPLEFT", X + UI.W, top - 46)
        c.meHint.text:SetPoint("TOPLEFT", p, "TOPLEFT", X + UI.W - bw - 8 - UI.ME_HINT_W, top - 52)
        c.meHint.text:SetWidth(UI.ME_HINT_W)
        if c.meHint.text.SetJustifyH then c.meHint.text:SetJustifyH("RIGHT") end
    end
    c.result = text(p, ns.LABEL_FONT, X, top - 52, UI.TEXT_W)
    for i, hd in ipairs(UI.HEADINGS) do
        c.heads[i] = text(p, ns.FIELD_FONT, X + hd[2], top - 84, hd[3])
        c.heads[i]:SetText(hd[1])
    end
    local y = top - 110
    local rowW = UI.W - W.SCROLL_W - W.SCROLL_GAP
    c.n = math.max(3, math.floor((h + y - UI.BOTTOM) / UI.ROW_H))
    for i = 1, c.n do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(rowW, UI.ROW_H)
        r:SetPoint("TOPLEFT", p, "TOPLEFT", X, y - (i - 1) * UI.ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        ns.stripe(r.bg, i)
        local function col(x, w)
            local fs = text(r, ns.LABEL_FONT, x, 0, w)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", r, "LEFT", x, 0)
            return fs
        end
        r.name = col(UI.COL.name, UI.COL.gold - UI.COL.name - 8)
        r.gold = col(UI.COL.gold, UI.COL.when - UI.COL.gold - 8)
        r.when = col(UI.COL.when, UI.COL.by - UI.COL.when - 8)
        r.by = col(UI.COL.by, rowW - UI.COL.by - UI.COL.hide - 12)
        r.hide = ns.Theme.button(r, "隱藏", UI.COL.hide - 8, ns.BUTTON_H)
        r.hide:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        r.hide:SetScript("OnClick", function() UI.pressHide(r.entry) end)
        if r.EnableMouseWheel then r:EnableMouseWheel(true) end
        r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
        c.rows[i], c.hides[i] = r, r.hide
    end
    c.bar = W.scrollBar(p, c.n * UI.ROW_H, function(o) c.offset = o; UI.drawRows() end)
    c.bar:SetPoint("TOPLEFT", p, "TOPLEFT", X + rowW + W.SCROLL_GAP, y)
    c.more = text(p, ns.DISABLED_FONT, X, y - c.n * UI.ROW_H - 4, UI.W)
    c.none = W.statePanel(p, UI.W, 140)
    c.none:SetPoint("TOPLEFT", p, "TOPLEFT", X, y - 20)
end

function UI.scroll(delta)
    c.offset = c.offset - (tonumber(delta) or 0)
    UI.drawRows()
end

function UI.drawRows()
    local list = c.list or {}
    local master = ns.Bank.canManage()
    c.offset = math.max(0, math.min(c.offset, #list - c.n))
    for i, r in ipairs(c.rows) do
        local e = list[c.offset + i]
        r.entry = e
        if e then
            local col = e.hidden and ns.COLOR.disabled or ns.COLOR.white
            for _, fs in ipairs({ r.name, r.gold, r.when, r.by }) do fs:SetTextColor(col[1], col[2], col[3]) end
            r.name:SetText(ns.shortName(e.n) .. (e.hidden and "（已隱藏）" or ""))
            r.gold:SetText(e.k .. " 金")
            r.when:SetText(TH().dateText(e))
            r.by:SetText(e.own and "我的" or e.by)
            r.hide:SetText(e.hidden and "恢復" or "隱藏")
            if master then r.hide:Show() else r.hide:Hide() end
            r:Show()
        else
            r:Hide()
        end
    end
    local rest = #list - c.offset - c.n
    c.more:SetText(rest > 0 and string.format(UI.MORE_TEXT, rest) or "")
    c.bar.sync(c.offset, #list, c.n)
end

function UI.draw()
    if not c.none then return end
    local guild = ns.guildState() == "guild"
    local v = guild and TH().view() or { rows = {} }
    local out = guild and TH().optedOut()
    c.list = v.rows
    c.since:SetText(not guild and "" or (out and UI.OUT_TEXT or "")
        .. (v.since and string.format(UI.SINCE, TH().dayText(v.since)) or UI.NO_SINCE))
    if c.meHint then c.meHint.refresh(); c.meHint.show(guild) end
    local any = #v.rows > 0
    for _, h in ipairs(c.heads) do if any then h:Show() else h:Hide() end end
    if any then c.bar:Show() else c.bar:Hide() end
    UI.drawRows()
    if any then c.none.set(nil)
    elseif not guild then c.none.set("empty", ns.NO_GUILD_TEXT.guildBank)
    elseif not v.ready then c.none.set("loading", UI.LOADING)
    else c.none.set("empty", string.format(UI.NONE[1], TH().TIERS[1]), UI.NONE[2]) end
end

TH().onChanged = function() ns.coalesce("guildthanks-draw", 0.2, function() ns.GuildBankUI.refreshView(UI.KEY) end) end

UI.TEXT, UI.ORDER = "感謝名單", 20
ns.GuildBankUI.addPageView({ key = UI.KEY, text = UI.TEXT, order = UI.ORDER, build = UI.build, draw = UI.draw })
