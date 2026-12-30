-- FlowText (GF-UI-AB, owner 2026-12-02: 「配方的流程、看板的流程、黑箱的流程
-- 我怕大家容易搞不懂。因為有哪些是自動判定，哪些是手動要處理可能要清晰一
-- 點」): every word of the three 流程 cards in one place, and the cards
-- themselves (Widgets.stepCard, the 規則 card's look). The button is
-- Framework's, in the sub-tab row, on the pages whose def has flow = key.
--
-- Each line is what the code does now (Orders / Delivery, SupplyListings /
-- Supply, BankRequests / BankStock); every number and button name comes from
-- its constant, read each time a card opens (change the constant, the card
-- follows). 【手動】 = someone presses or does it; 【自動】 = the toolkit
-- does it. Glyphs: only what the game font has (the arrow is a texture).

local _, ns = ...

local T = {}
ns.FlowText = T

T.BUTTON_TEXT = "流程"
T.BUTTON_TIP = "這一頁的步驟：每一步誰要按什麼、哪些是工具箱自動做的"
T.TITLE = { orders = "委託訂單的流程", supply = "調貨看板的流程", bank = "臨時黑箱的流程" }
ns.Themes.register(T.TITLE) -- GF-026-A3
T.CARD_NAME = { orders = "GreenFangToolkit_FlowOrders", supply = "GreenFangToolkit_FlowSupply",
    bank = "GreenFangToolkit_FlowBank" }
T.DAY = 86400

local function q(s) return "「" .. tostring(s or "") .. "」" end
local function days(sec) return math.floor((tonumber(sec) or 0) / T.DAY + 0.5) end
local function arrow() return " " .. ns.GameIcons.markup("arrow", 18) .. " " end -- the game font has no arrow glyph

-- The lines of one card: { head, icon } and { tag = "manual"|"auto", text }.
function T.lines(key)
    local out = {}
    local function head(icon, text) out[#out + 1] = { head = text, icon = icon } end
    local function m(text) out[#out + 1] = { tag = "manual", text = text } end
    local function a(text) out[#out + 1] = { tag = "auto", text = text } end
    if key == "orders" then
        local O, U = ns.Orders, ns.OrdersUI
        local S = U.STATE_NAME
        local function b(k) return q(U.BUTTON[k].tip) end
        local stale = O.staleDays()
        head("order", "怎麼走：" .. S.waiting .. arrow() .. S.making .. arrow() .. S.checking .. arrow() .. S.deal)
        m("下單的人按「＋下單」，選指定工匠或公會單。")
        a("工具箱通知工匠；公會單，會做的會友都看得到。")
        m("工匠按" .. b("accept") .. "；指定給自己的單也可以按" .. b("decline") .. "。")
        a("公會單由最先接單的工匠拿到，別人就不能再接。")
        m("東西做好後，工匠自己用交易或郵件交給下單的人。")
        a("交易或寄出全部數量：工匠這邊自動變" .. q(S.checking) .. "。")
        a("交易或收信拿到全部數量：下單的人這邊自動" .. U.BUTTON.deal.tip .. "。")
        m("沒有自動變的時候：工匠按" .. b("deliver") .. "，下單的人按" .. b("deal") .. "。")
        m("東西不對，下單的人按" .. b("return") .. "，單子回到" .. S.making .. "。")
        m("成交前，下單的人可以" .. b("cancel") .. "；工匠可以" .. b("release") .. "。")
        m("工匠可按" .. b("propose") .. "改價格或材料，下單的人按" .. b("answer") .. "回覆。")
        -- GF-006-I: the payment (COD is off: the customer mails the gold or pays in person).
        m("付款：下單的人郵寄金幣或當面交給工匠。")
        a("工匠交易收到足額，或取出下單的人寄的金幣：自動記成已付款。")
        -- GF-019-B: the payment words take the crafter's click (製作中 too); 改回未付款.
        m("收到錢：工匠按" .. b("paid") .. "或清單上的「" .. U.PAY_TEXT.unpaid .. "」字。")
        m("記錯了：工匠按清單上的「" .. U.PAY_TEXT.paid .. "」，確認後改回" .. U.PAY_TEXT.unpaid .. "。")
        -- GF-UI-AC: GF-006-K's 推薦 (Recommend.GIVE_DAYS; taking it back has no limit);
        -- 0.16.54 GF-035-G: 不推薦 beside it, the same rules (30 天內可改、隨時撤、5 秒復原).
        local R = ns.Recommend
        if R then
            local neg = R.BUTTON_NEG and q(R.BUTTON_NEG.neg) or ""
            m(S.deal .. "後 " .. R.GIVE_DAYS .. " 天內，雙方可按" .. q(R.BUTTON.recommend) .. (neg ~= "" and ("或" .. neg) or "推薦對方") .. "，可撤回。")
            m(R.GIVE_DAYS .. " 天內可以改，隨時可以撤回，" .. (R.UNDO or 5) .. " 秒內可復原。")
        end
        m("5 秒內可復原：" .. b("deliver") .. b("deal") .. b("cancel") .. b("release") .. b("paid"))
        -- 0.16.54 GF-035-E: orders across guilds (only while 跨公會（測試中） is on).
        local XG = ns.CrossGuild
        if XG and XG.isOn and XG.isOn() then
            head("person", "跨公會的委託（測試中）")
            a("步驟和公會委託一樣；雙方各存自己那一半，靠頻道傳給對方。")
            m("交易、郵寄是在遊戲裡做的，做了就不能退回。")
        end
        head("clock", "自動提醒與整理")
        a(S.waiting .. " " .. stale.waiting .. " 天沒人接單：提醒下單的人。")
        a(S.making .. " " .. stale.making .. " 天還沒交付：提醒雙方。")
        a(S.checking .. "：提醒下單的人確認；超過 " .. stale.checking .. " 天變紅色。")
        a("交付滿 " .. days(O.CRAFTER_CLOSE) .. " 天還沒確認：工匠那邊出現" .. b("close") .. "。")
        a("交付後 " .. stale.unpaid .. " 天還沒付款：提醒雙方（每 " .. stale.unpaid .. " 天一次）。")
        a(S.deal .. "但還沒付款：清單上寫「" .. U.PAY_TEXT.waiting .. "」，付款前不移到「歷史」。")
        a(S.deal .. "（已付款）或" .. S.cancel .. "後 " .. days(O.KEEP_CLOSED) .. " 天，移到「歷史」。")
    elseif key == "supply" then
        local L, U = ns.SupplyListings, ns.SupplyUI
        local list = {}
        for _, d in ipairs(L.DAYS) do list[#list + 1] = tostring(d) end
        head("edit", "手動刊登：" .. L.DIRECTION_TEXT.need .. "或" .. L.DIRECTION_TEXT.offer)
        m(q(U.MANUAL_TEXT) .. "要是 " .. U.SWITCH_STATE.on .. "（預設 " .. U.SWITCH_STATE.on .. "，在「個人設定」改）才能刊登。") -- GF-067-A (was 右上)
        m("按" .. q(U.POST_TEXT) .. "，選徵求或供應、數量、交易條件和天數。")
        a("刊登會分享給公會，開著手動刊登的會友都看得到。")
        a("天數到了自動下架（可選 " .. table.concat(list, "／") .. " 天，預設 " .. L.DEFAULT_DAYS .. " 天）。")
        m(q(U.TABS[2].text) .. "裡可以按「修改」「續期」「結束」。")
        a("結束或過期的刊登，在" .. q(U.TABS[2].text) .. "再留 " .. days(L.KEEP_ENDED) .. " 天。")
        m("留著的時候，也可以先按「刪除」。")
        head("person", "找到人之後")
        m("按「聯絡」只會填好密語，要自己按 Enter 送出。")
        m("交易、郵寄和付錢都自己來，工具箱不會記錄成交。")
        m("談好之後記得按「結束」，看板上才不會一直掛著。")
        head("refresh", "自動出現在看板上的")
        a(ns.Themes.tr("臨時黑箱的存貨自動出現在看板，標") .. q(U.STOCK_TEXT) .. "。")
        a(q(U.AUTO_TEXT) .. "預設 " .. U.SWITCH_STATE.on .. "，在「個人設定」可以關；關了就不算、不分享。") -- GF-067-A
        a("開著的時候，依任務和存貨算出缺的、多的，分享給公會。")
    elseif key == "bank" then
        local R = ns.BankRequests
        local A = R.ACTION_TEXT
        local short = (R.STATE_NAME.short:match("^([^，]+)")) or R.STATE_NAME.short
        head("services", "先準備好")
        m("會長按「＋保管人」，指定保管人和可分享的範圍。")
        m("保管人按「同意分享」一次，存貨才會出現。")
        a("庫存數量來自保管人範圍內的行囊和銀行。")
        a("行囊一變就更新；銀行要保管人打開過才會更新。")
        a("公會倉庫的物品：有會友打開公會倉庫就更新。") -- GF-045-A
        m("公會倉庫的東西不用申領，自己去領。")
        head("received", "申領：申領" .. arrow() .. A.approve .. arrow() .. A.deliver .. arrow() .. A.received)
        m(ns.Themes.tr("會友在調貨看板選臨時黑箱，按「申領」，選保管人、數量和用途。")) -- GF-063-A (was the stock list); GF-063-B: the 存放地點 choice
        m("會長、被申領的保管人或審核幹部按" .. q(A.approve) .. "或" .. q(A.reject) .. "。")
        a("核准後保管人的工具箱自動預留；不夠就標" .. q(short) .. "。")
        m("保管人自己用交易或郵件交東西，再按" .. q(A.deliver) .. "。")
        m("申領的人收到按" .. q(A.received) .. "；沒收到按" .. q(A.notreceived) .. "。")
        a("按了" .. q(A.notreceived) .. "，回到已核准，等保管人再交付。")
        m("交付前，可以核准的人能按" .. q(A.withdraw) .. "，預留放回庫存。")
        m("交付前，申領的人可以按" .. q(A.cancel) .. "。")
        head("clock", "自動通知與整理")
        a("有新申領、核准、交付或沒收到，相關的人收到業務通知。")
        a(days(R.EXPIRE) .. " 天沒核准，或核准後 " .. days(R.EXPIRE) .. " 天沒交付：自動過期。")
        a("結束的申領保留 " .. days(R.KEEP) .. " 天後自動清掉。")
    end
    return out
end

---------------------------------------------------------------------------
-- The cards: one per key, built when first opened; the numbers are read
-- again each time one opens. Under the 流程 button, right edges lined up.
---------------------------------------------------------------------------

local cards = {}
T.cards = cards

function T.card(key) return cards[key] end

function T.open(key, owner)
    if not T.TITLE[key] then return nil end
    if ns.Framework.closeMenu then ns.Framework.closeMenu() end
    T.closeAll(key)
    local f = cards[key]
    if not f then
        f = ns.Widgets.stepCard(T.CARD_NAME[key], T.TITLE[key])
        ns.Widgets.draggable(f) -- GF-067-A: drag it; next to its button again when opened again
        f.gfFlowKey = key
        cards[key] = f
    end
    ns.Widgets.drawSteps(f, T.lines(key))
    f:ClearAllPoints()
    if owner then f:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
    f:Show()
    return f
end

-- The button: a second press closes it.
function T.toggle(key, owner)
    local f = cards[key]
    if f and f:IsShown() then f:Hide(); return nil end
    return T.open(key, owner)
end

-- Close every card (but keep): another page, the window closing.
function T.closeAll(keep)
    local n = 0
    for k, f in pairs(cards) do
        if k ~= keep and f:IsShown() then f:Hide(); n = n + 1 end
    end
    return n
end
