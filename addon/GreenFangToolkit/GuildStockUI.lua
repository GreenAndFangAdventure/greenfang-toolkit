-- GuildStockUI (GF-045-A): the 公會倉庫 page of 臨時黑箱, opened by the button
-- on 庫存 (not in the row of page buttons: no room beside the step line).
-- One row per tab of the game's guild bank: what is known of it, who saw it
-- and when, and the guild master's switch 停止分享 / 恢復分享 (the others do
-- not see it). A tab nobody has seen says 還沒看過, never 0. The items
-- themselves are in 庫存 and 調貨看板.
-- build() makes the 8 rows once; draw() only sets text and shows / hides.

local _, ns = ...

local UI = {}
ns.GuildStockUI = UI

UI.KEY, UI.ROW_H, UI.W = "guildstock", 40, 1060
UI.COL = { tab = 8, state = 290, seen = 620, button = 110 }
UI.HEADINGS = { { "分頁", 8 }, { "內容", 290 }, { "什麼時候看到", 620 } }
UI.INTRO = "有會友在遊戲裡打開公會倉庫，這裡就會更新，物品列在「庫存」和調貨看板。要拿東西自己去公會倉庫領，額度看階級。"
UI.LEADER = "預設每一頁都分享，階級看不到那一頁的會友也會看到物品與數量。不想公開的頁按「停止分享」。"
UI.MEMBER = "會長可以把某一頁關掉，不分享。"
UI.ASK_OFF = "停止分享公會倉庫第 %d 頁？會友那邊這一頁的物品會清掉。之後可以按「恢復分享」，要有人再打開公會倉庫才會再出現。"
UI.ON_DONE = "已恢復分享，要有人再打開公會倉庫才會出現"
UI.OFF_DONE = "已停止分享第 %d 頁"
UI.NONE = { "還沒有人看過公會倉庫", "有會友在遊戲裡打開公會倉庫後就會出現" }

local c = { rows = {}, heads = {}, switches = {} }
UI.c = c
local function GS() return ns.GuildStock end

local function text(parent, font, x, y, w)
    local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w); fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

-- The switch of a tab: off asks first, on does not.
function UI.press(tab)
    if GS().isClosed(tab) then return UI.say(GS().setShared(tab, true), UI.ON_DONE) end
    if not ns.Bank.canManage() then return UI.say("no-authority") end
    ns.Widgets.confirm(string.format(UI.ASK_OFF, tab), function()
        UI.say(GS().setShared(tab, false), string.format(UI.OFF_DONE, tab))
    end)
end
function UI.say(r, done)
    if c.result then c.result:SetText(r == "ok" and done or GS().RESULT[r] or tostring(r)) end
    UI.draw()
    return r
end

function UI.build(p)
    local X, top = ns.BankUI.X, ns.BankUI.Y.status
    c.back = ns.Theme.button(p, "回庫存", 80, ns.BUTTON_H)
    c.back:SetPoint("TOPRIGHT", p, "TOPLEFT", X + UI.W, top + 4)
    c.back:SetScript("OnClick", function() ns.BankUI.setView("stock") end)
    c.intro = text(p, ns.LABEL_FONT, X, top, UI.W - 100)
    c.intro:SetText(UI.INTRO)
    c.who = text(p, ns.DISABLED_FONT, X, top - 26, UI.W - 100)
    for i, h in ipairs(UI.HEADINGS) do
        c.heads[i] = text(p, ns.FIELD_FONT, X + h[2], top - 64, 200)
        c.heads[i]:SetText(h[1])
    end
    local y = top - 92
    for tab = 1, GS().TABS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(UI.W, UI.ROW_H)
        r:SetPoint("TOPLEFT", p, "TOPLEFT", X, y - (tab - 1) * UI.ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        ns.stripe(r.bg, tab)
        local function col(x, w)
            local fs = text(r, ns.LABEL_FONT, x, 0, w)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", r, "LEFT", x, 0)
            return fs
        end
        r.tab = col(UI.COL.tab, UI.COL.state - UI.COL.tab - 8)
        r.state = col(UI.COL.state, UI.COL.seen - UI.COL.state - 8)
        r.seen = col(UI.COL.seen, UI.W - UI.COL.seen - UI.COL.button - 16)
        r.switch = ns.Theme.button(r, "停止分享", UI.COL.button - 8, ns.BUTTON_H)
        r.switch:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        r.switch:SetScript("OnClick", function() UI.press(tab) end)
        c.rows[tab], c.switches[tab] = r, r.switch
    end
    c.result = text(p, ns.LABEL_FONT, X, y - GS().TABS * UI.ROW_H - 10, UI.W)
    c.none = ns.Widgets.statePanel(p, UI.W, 140)
    c.none:SetPoint("TOPLEFT", p, "TOPLEFT", X, y - 20)
end

function UI.draw()
    if not c.none then return end
    local v = GS().view()
    local master = ns.Bank.canManage()
    c.who:SetText(master and UI.LEADER or UI.MEMBER)
    for tab, r in ipairs(c.rows) do
        local e = v.tabs[tab]
        if e then
            local name = GS().tabName(tab)
            r.tab:SetText("第 " .. tab .. " 頁" .. (name ~= "" and ("（" .. name .. "）") or ""))
            r.state:SetText(GS().stateText(e))
            local col = e.state == "data" and ns.COLOR.white or ns.COLOR.disabled
            r.state:SetTextColor(col[1], col[2], col[3])
            r.seen:SetText(e.state == "data" and (ns.Recipes.agoText(e.t) .. "，" .. e.by .. " 看到") or "")
            r.switch:SetText(e.state == "closed" and "恢復分享" or "停止分享")
            if master then r.switch:Show() else r.switch:Hide() end
            r:Show()
        else
            r:Hide()
        end
    end
    for _, h in ipairs(c.heads) do if v.count > 0 then h:Show() else h:Hide() end end
    if v.count > 0 then c.none.set(nil)
    elseif ns.guildState() ~= "guild" then c.none.set("empty", ns.NO_GUILD_TEXT.guildBank)
    else c.none.set("empty", UI.NONE[1], UI.NONE[2]) end
end

-- A visit ended: what this computer read is shown even when nothing was sent.
GS().onVisit = function() ns.BankUI.refreshView(UI.KEY) end

ns.BankUI.addView({ key = UI.KEY, text = "公會倉庫", order = 45, hidden = true, build = UI.build, draw = UI.draw })
