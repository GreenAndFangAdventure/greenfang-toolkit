-- Diag (GF-001-D10 phase 3, D-014 point 6): the 「同步與診斷」 window.
-- Everything technical lives here so the toolkit's pages only show what
-- players use: site sync status and what waits for GF Sync, in-game sharing
-- statistics, the roster scan, versions and clock, and the roster export.
-- Opened by the 「診斷」 button at the bottom right of the pages and by /gftk sync.
-- D-015: no switches; the minimap reset lives here (the settings page is gone).

local _, ns = ...
local str = ns.str

local Diag = {}
ns.Diag = Diag

Diag.WINDOW_NAME = "GreenFangToolkit_DiagWindow"
Diag.CLEAR_LABEL = "清除結案" -- GF-001-D15 (was 清除紀錄; buttons stay 2-4 characters, GF-UI-A §2.11)
Diag.CLEAR_TIP = "只刪你已經結束（成交或取消）的委託紀錄，進行中的委託不會動。按下去會先問一次。"
local window
local lines = {}

-- Pure text builders (offline tests).

-- GF-001-D25: when a message of mine last went (會友資料、委託、冒險), my own
-- changes still waiting to go and messages queued. No names.
function Diag.speedText()
    local Share, now = ns.Share, ns.now()
    local last = Share.stats.lastSentAt or 0
    local queued = {}
    for _, led in ipairs({ { "委託", ns.Orders and ns.Orders.ledger }, { "冒險", ns.Adventure and ns.Adventure.ledger } }) do
        local l = led[2]
        if l then
            if (l.stats.lastSentAt or 0) > last then last = l.stats.lastSentAt end
            queued[#queued + 1] = string.format("%s %d 則", led[1], l:queued())
        end
    end
    local sent = last > 0 and string.format("最近一次送出：%d 秒前", math.floor(now - last)) or "這次登入還沒送出"
    local n, soon = Share.ownPending()
    local waiting
    if n > 0 then waiting = string.format("我的變動等著送 %d 筆（最快 %d 秒後）", n, math.ceil(soon or 0))
    elseif Share.queued() > 0 then waiting = "我的變動在排隊（戰鬥中、副本裡或流量滿時會等）"
    else waiting = "我的變動都送出了" end
    return string.format("%s｜%s｜排隊中：會友資料 %d 則、%s", sent, waiting, Share.queued(), table.concat(queued, "、"))
end
function Diag.shareText()
    local Share = ns.Share
    local s = Share.store()
    local records, authors = 0, 0
    for _, groups in pairs(s and s.rec or {}) do
        authors = authors + 1
        for _ in pairs(groups) do records = records + 1 end
    end
    local st = Share.stats
    local text = string.format("記錄 %d / %d 筆（%d 位成員）｜佇列 %d 則｜等待補資料 %d 筆｜這次登入：送出 %d、收到 %d、轉傳 %d、被節流 %d、逾時丟棄 %d、空間不足刪除 %d 位",
        records, Share.maxRecords(), authors, Share.queued(), Share.waiting(), st.sent, st.received, st.relayed,
        st.throttled, st.dropped, st.evicted)
    -- GF-001-D25 (owner: 「感覺要一段時間才會更新」): one screenshot shows how soon my changes go.
    text = text .. "\n" .. Diag.speedText()
    -- GF-001-D19: a profession window with a filter keeps the saved recipes;
    -- this used to be a chat message at every login.
    local skipped = ns.Recipes and ns.Recipes.skippedFiltered() or {}
    if #skipped > 0 then
        text = text .. "｜專業視窗有篩選，配方沒有更新：" .. table.concat(skipped, "、")
    end
    if ns.XgRecipes then text = text .. "\n" .. ns.XgRecipes.diagText() end -- GF-035-H: the recipe list's coverage (contract §14.8)
    -- GF-001-D15: what this session heard and the send / prefix checks.
    if ns.Comm.rxText then text = text .. "\n" .. ns.Comm.rxText() end
    -- GF-001-D28: one-to-one whispers waiting and why they last paused.
    if Share.whisperQueueText then text = text .. "\n" .. Share.whisperQueueText() end
    return text
end

-- GF-001-D17 (owner 0.16.25: 黑箱與調貨看板看起來沒有分享給會友): one
-- screenshot tells both. No names, no GUIDs.
Diag.CONSENT_TEXT = { on = "已同意", ask = "還沒同意", declined = "按過取消（還沒同意）", noscope = "還沒同意",
    off = "不適用", wait = "等名單" }
function Diag.bankText()
    local K, Bk, Share = ns.BankStock, ns.Bank, ns.Share
    if not (K and Bk and Share) then return "" end
    local st = K.myState()
    local me = Share.selfAuthor()
    local isCust = me and (Bk.isCustodian(me)) or false
    local sc = Bk.scopeInForce()
    local mine, others, from = 0, 0, 0
    local seen = {}
    for _, h in ipairs((K.holders())) do
        if h.own then mine = K.itemsOf(h)
        elseif h.state == "data" or h.state == "empty" then
            from = from + 1
            for _, src in ipairs({ "bags", "bank" }) do
                for id in pairs(h[src]) do if not seen[id] then seen[id] = true; others = others + 1 end end
            end
        end
    end
    local auth = Bk.authority()
    local g = K.guide()
    local stats = Share.stats
    return string.format(ns.Themes.tr("黑箱：我是保管人：%s%s｜我勾了 %d 個範圍｜我同意分享：%s｜我分享 %d 樣（這次登入送出 %d 筆）｜收下別人的 %d 樣（%d 位保管人；這次登入收下 %d 筆）｜現在：%s"),
        isCust and "是" or "否", auth == "leader" and "（我是會長）" or "", #sc.bags + #sc.bank,
        Diag.CONSENT_TEXT[st] or "?", mine, stats.outStock or 0, others, from, stats.inStock or 0, g.plain or "")
end

function Diag.boardText()
    local Lst, Share = ns.SupplyListings, ns.Share
    if not (Lst and Share) then return "" end
    local others, by = 0, {}
    local nBy = 0
    for _, e in ipairs(Lst.activeAll()) do
        if not e.own then
            others = others + 1
            if not by[e.a] then by[e.a] = true; nBy = nBy + 1 end
        end
    end
    local st = Share.stats
    local last = (st.lastListAt or 0) > 0 and ns.Recipes.agoText(st.lastListAt) or "這次登入還沒收到"
    local s = ns.Supply
    return string.format("調貨看板：我刊登中 %d 筆%s｜這次登入送出 %d 次｜收下別人的刊登 %d 筆（%d 位；這次登入收下 %d 次）｜最後一次收到：%s｜補資料：%s",
        #Lst.ownActive(), (s and not s.manualOn()) and "（手動刊登已關，不送出也不顯示別人的）" or "",
        st.outList or 0, others, nBy, st.inList or 0, last,
        Share.whisperOff() and "走公會頻道（密語到不了）" or "密語")
end

function Diag.rosterText()
    local s = ns.Roster.current()
    if not s then return ns.UI.unavailableText() or "尚無名冊報告" end
    return string.format("公會：%s｜伺服器：%s｜掃描時間：%s（本機）｜%d 位角色／%d 位掃描時在線",
        str(s.guild), str(s.realm), ns.Export.timestampText(s), s.total or #s.members, s.online or 0)
end

function Diag.versionText()
    local server = ns.num((ns.call(GetServerTime)))
    local skew = server and (server - ns.now()) or nil
    -- GF-001-D23: the realm the outbox gets, and where it came from.
    local realm = ns.realm()
    local from = ({ GetRealmName = "遊戲", saved = "存檔記住的", GetNormalizedRealmName = "遊戲（無空格）" })[ns.realmSource]
    local full = ns.Data.fullName(ns.str((ns.call(UnitGUID, "player"))))
    return string.format("工具箱 %s｜介面 %s｜伺服器 %s｜角色全名 %s｜伺服器時間和本機差 %s",
        ns.VERSION, tostring(ns.Data.interface()),
        realm ~= "" and string.format("「%s」（%s）", realm, from or "?") or "不明（暫停寫入上傳資料）",
        full and string.format("「%s」", full) or "未取得（名冊載入後補上）",
        skew and (skew .. " 秒") or "不明")
end

-- GF-006-B (R-7.5, R-7.6, R-8.4, R-8.6, spec §12 item 12): orders and prices.
-- Review 2-2 / R-7.5: 可用 only once this client produced the evidence; before that 未確認.
local STATUS = { ok = "可用", unconfirmed = "未確認", manual = "改成手動" }
local function statusOf(kind) return STATUS[ns.Delivery.status(kind)] end

function Diag.ordersText()
    local O, D = ns.Orders, ns.Delivery
    local led = O.ledger
    local views, open, closed = O.all(), 0, 0
    -- GF-001-D16: my orders and whether the crafter answered; other people's orders.
    local me = ns.Share.selfAuthor()
    local mine, answered, others = 0, 0, 0
    for _, v in pairs(views) do
        if v.state == "deal" or v.state == "cancel" then closed = closed + 1 else open = open + 1 end
        if v.customer == me then
            mine = mine + 1
            if v.state ~= "waiting" or (v.declined and next(v.declined)) then answered = answered + 1 end
        else
            others = others + 1
        end
    end
    local f = D.features()
    local st = led.stats
    local days = O.staleDays()
    local parts = {
        string.format("訂單 %d 張進行中、%d 張已結案｜記錄 %d 筆｜這次登入：送出 %d、收到 %d、佇列 %d",
            open, closed, led:count(), st.sent, st.received, led:queued()),
        string.format("我下的單 %d 張（工匠已回應 %d 張）｜別人的單 %d 張｜%s", mine, answered, others, led:syncText()),
        string.format("交易判斷 %s｜寄信判斷 %s｜收信判斷 %s", statusOf("trade"), statusOf("mailSend"), statusOf("mailTake")),
        string.format("提醒天數：等接單 %d、製作中 %d、待驗收 %d（/gftk orders days <等接單> <製作中> <待驗收>）",
            days.waiting, days.making, days.checking),
    }
    local shift = ns.num(O.local_().debugShift) or 0
    if shift ~= 0 then parts[#parts + 1] = string.format("測試：訂單時間往前 %d 天", shift / 86400) end
    -- GF-UI-B: the order test mode (local only, never sent or uploaded).
    if O.testOn and O.testOn() then parts[#parts + 1] = string.format("測試模式：開，測試單 %d 張（只在這台電腦，不送出、不上傳）", O.testCount()) end
    if #(ns.missingEvents or {}) > 0 then
        parts[#parts + 1] = "客戶端沒有的事件：" .. table.concat(ns.missingEvents, "、")
    end
    local log = O.local_().trades
    local items = {}
    for i = 1, math.min(5, #log) do
        local e = log[i]
        items[#items + 1] = string.format("%s %s %s", ns.localTime(e.at), str(e.kind), str(e.code))
    end
    if #items > 0 then parts[#parts + 1] = "最近的判斷：" .. table.concat(items, "；") end
    -- GF-006-C: web orders (Inbox and import codes).
    if ns.WebOrders then parts[#parts + 1] = "網站訂單：" .. ns.WebOrders.diagText() end
    return table.concat(parts, "｜")
end

-- GF-002-B: adventure tickets.
function Diag.adventureText()
    local Adv = ns.Adventure
    local led = Adv.ledger
    local open, closed = 0, 0
    for _, v in pairs(Adv.all()) do if v.closed then closed = closed + 1 else open = open + 1 end end
    local workers = 0
    for _ in pairs(Adv.workers()) do workers = workers + 1 end
    local st = led.stats
    local invite = (type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function") and "C_PartyInfo.InviteUnit"
        or (type(InviteUnit) == "function" and "InviteUnit") or "沒有（一位一位邀請）"
    local log = Adv.questLog() and "可讀" or "讀不到（任務單只能手動）"
    -- GF-001-D16: tickets of mine and of others (sent / taken).
    local me = ns.Share.selfAuthor()
    local mine, others = 0, 0
    for _, v in pairs(Adv.all()) do if v.leader == me then mine = mine + 1 else others = others + 1 end end
    return string.format("冒險單 %d 張進行中、%d 張已結束（我開的 %d 張、收下別人的 %d 張）｜職工單 %d 張｜記錄 %d 筆｜這次登入：送出 %d、收到 %d、佇列 %d｜%s｜組隊邀請：%s｜任務日誌：%s",
        open, closed, mine, others, workers, led:count(), st.sent, st.received, led:queued(), led:syncText(), invite, log)
end

function Diag.pricesText()
    local P = ns.Prices
    local db = P.db()
    local items, keys = 0, {}
    for rk, list in pairs(db.ah) do
        local n = 0
        for _ in pairs(list) do n = n + 1 end
        items = items + n
        keys[#keys + 1] = string.format("%s %d", rk, n)
    end
    local vendor = 0
    for _ in pairs(db.vendor) do vendor = vendor + 1 end
    local last = db.scan.last
    local led = P.ledger
    local st = led.stats
    local scan = last and string.format("上次掃描 %s，%s，%d 個物品，%s 秒", ns.localTime(last.at),
        last.how == "replicate" and "整個拍賣場" or "分類瀏覽", last.items or 0, tostring(last.seconds or "?")) or "還沒有掃描"
    local ahKinds = P.canReplicate() and "整個拍賣場" or (P.canBrowse() and "分類瀏覽" or "不能掃描")
    return table.concat({
        string.format("拍賣場價格 %d 個物品（%s）｜商人價格 %d 個｜%s｜這台客戶端：%s",
            items, #keys > 0 and table.concat(keys, "、") or "無", vendor, scan, ahKinds),
        string.format("價格分享：記錄 %d 筆｜這次登入送出 %d／上限 %d、收到 %d、排隊 %d、超過上限 %d",
            led:count(), st.sent, led.cfg.maxPerSession, st.received, led:queued(), st.capped),
        Diag.auctionText(),
    }, "｜")
end

-- GF-006-E (owner: 「我要按鈕，我不想用指令」): one line in 價格 that says,
-- from one screenshot, why the 「掃描行情」 button is or is not there: the
-- events, the auction house window (its name), the button and whether it is
-- on the screen, the last scan's trouble. Best read with the auction house open.
function Diag.auctionText()
    local P = ns.Prices
    local ah = P.ah or {}
    local missing = {}
    for _, e in ipairs(ns.missingEvents or {}) do
        for _, want in ipairs(P.AH_EVENTS or {}) do if e == want then missing[#missing + 1] = e end end
    end
    local heard = 0
    for _, n in pairs(ah.heard or {}) do heard = heard + n end
    local s = string.format("拍賣場檢查：開關事件收到 %d 次", heard)
    if (ah.seenFromWindow or 0) > 0 then s = s .. string.format("、沒事件靠視窗發現 %d 次", ah.seenFromWindow) end
    if (ah.blocked or 0) > 0 then
        s = s .. string.format("、被擋下 %d 次（%s）", ah.blocked,
            ah.blockedState == "loading" and "公會資料載入中" or "沒有公會")
    end
    if #missing > 0 then s = s .. "、這台客戶端沒有：" .. table.concat(missing, "、") end
    s = s .. "，拍賣場" .. (ah.open and "開著" or "關著")
    local _, name = P.auctionFrame()
    s = s .. "，拍賣場視窗：" .. (name or "找不到")
    local U = ns.OrdersUI
    local b = U and U.scanButtonInfo and U.scanButtonInfo() or { exists = false }
    if not b.exists then
        s = s .. "，掃描行情按鈕：還沒出現過"
    else
        s = s .. "，掃描行情按鈕：" .. (b.shown and "顯示中" or "沒顯示")
        if b.shown then
            s = s .. "（" .. ((U.SCAN_WHERE or {})[b.where] or "未定") .. "，在畫面內："
                .. (b.onScreen == true and "是" or b.onScreen == false and "否" or "看不出來") .. "）"
        end
    end
    local sc = P.scanState()
    if sc.state == "running" then s = s .. "，正在掃描"
    elseif sc.state == "stopped" then
        s = s .. "，上次掃描中斷（" .. (({ user = "按了停止", closed = "拍賣場關了", combat = "進入戰鬥" })[sc.stopReason] or "其他原因") .. "）"
    elseif sc.state == "unsupported" then s = s .. "，這台客戶端不能掃"
    elseif sc.lastError == "unknown-kind" then s = s .. "，上次沒掃成：看不出是哪一種拍賣場" end
    if not ah.open then s = s .. "（請開著拍賣場時看這一行）" end
    return s
end

Diag.SITE_NOTE = "GF Sync 會在你下線後讀取存檔並上傳。公會網站的名冊主要由 Blizzard API 自動更新，GF Sync 只是補充來源：沒有安裝或關閉同步，網站照樣會更新。"

-- GF-026-A3 (INVENTORY-2026-12b §4.1 缺 54): the website and GF Sync parts
-- only for a guild on the sync list (Config.syncGuilds); every other guild
-- sees one line that it does not upload, under a plain title.
function Diag.siteShown()
    return ns.isSyncGuild(ns.currentGuildName(), ns.realm()) == true
end
Diag.SITE_TITLE, Diag.NO_SITE_TITLE = "上傳到公會網站", "網站同步"

local SECTIONS = {
    { title = function() return Diag.siteShown() and Diag.SITE_TITLE or Diag.NO_SITE_TITLE end,
        text = function() return ns.Sync.statusText() end },
    { title = "關於網站", site = true, text = function() return Diag.SITE_NOTE end },
    -- GF-001-D17: 黑箱 and 調貨看板 in one place, near the top (one screenshot).
    { title = "黑箱與調貨看板（分享狀況）", text = function() return Diag.bankText() .. "\n" .. Diag.boardText() end },
    -- GF-UI-L: what the AddOn can see of GF Sync (the same line as the main window's corner).
    { title = "GF Sync 偵測", site = true, text = function() return ns.Framework.gfSyncDiagText() end },
    { title = "遊戲內分享（公會成員之間自動轉傳）", text = Diag.shareText },
    -- GF-047-A: my shared recipes against what the game says I learned.
    { title = "我分享的配方（GF-047-A）", text = function() return ns.Recipes and ns.Recipes.readText() or "" end },
    { title = "製作委託", text = Diag.ordersText },
    { title = "價格（拍賣場、商人、公會分享）", text = Diag.pricesText },
    { title = "冒險（冒險單與職工單）", text = function() return Diag.adventureText() .. (ns.NativeLFG and ("｜尋求組隊：" .. ns.NativeLFG.diagText()) or "")
        -- GF-002-H: the completion log this computer keeps (R-16.19).
        .. ((ns.Adventure and ns.db and type(ns.db.adventure) == "table") and ("｜成行紀錄：" .. ns.Adventure.logCount()) or "") end },
    -- GF-UI-Y: and what the roster's three drop-downs have picked.
    { title = "職工名冊", text = function()
        return Diag.rosterText() .. (ns.UI.filterStatusText and ("\n" .. ns.UI.filterStatusText()) or "") end },
    { title = "公會管理（GF-001-Q）", text = function() return ns.GuildAdmin and ns.GuildAdmin.diagText() or "" end },
    { title = "職責定位（GF-010）", text = function() return ns.Profile and ns.Profile.diagText() or "" end },
    { title = "主分身（GF-010-D）", text = function() return ns.Alts and ns.Alts.diagText() or "" end },
    { title = "等級統計（GF-052-A）", text = function() return ns.LevelStats and ns.LevelStats.diagText() or "" end },
    { title = "龍火護符（GF-052-B）", text = function() return ns.Attune and ns.Attune.diagText() or "" end },
    { title = "名冊的重要道具篩選（GF-053-A）", text = function() return ns.UI and ns.UI.amuletDiagText and ns.UI.amuletDiagText() or "" end },
    { title = "龍火護符誰可以標記（GF-053-C）", text = function() return ns.AttuneRank and ns.AttuneRank.diagText() or "" end },
    { title = "團本意願（GF-060-A）", text = function() return ns.RaidWish and ns.RaidWish.diagText() or "" end },
    { title = "重要道具（GF-065-A）", text = function() return ns.KeyItemsUI and ns.KeyItemsUI.diagText() or "" end },
    -- GF-UI-AC: GF-006-K's 推薦 (my 成交 log, the members' logs received).
    { title = "推薦（GF-006-K）", text = function() return ns.Recommend and ns.Recommend.diagText() or "" end },
    { title = "名冊天賦（GF-011）", text = function() return ns.Talents and ns.Talents.diagText() or "" end },
    { title = "版本", text = Diag.versionText },
    -- GF-026-A A2: the theme, how it was chosen, a reload when the colours wait for one.
    { title = "外觀", text = function() return ns.Themes.diagText() end },
    { title = "功能探測（GF-PROBE）", text = function() return ns.Probe and ns.Probe.diagText() or "" end },
    -- GF-007-A: what the game gives about a camp, read when this window opens
    -- or 更新 is pressed (never in combat, no timer; Probe.campDiagText).
    { title = "野外營地（GF-007）", text = function()
        -- GF-007-B: the switches and what was sent / received first.
        return (ns.Camp and (ns.Camp.diagText() .. "\n") or "") .. (ns.Probe and ns.Probe.campDiagText and ns.Probe.campDiagText() or "") end },
    -- GF-053-B: 冒險指南's 龍火護符 page: what the quest log says per step (no names).
    { title = "龍火護符指南（GF-053-B）", text = function() return ns.AttuneGuide and ns.AttuneGuide.diagText() or "" end },
    -- GF-013: the background event record (this computer only; not uploaded yet).
    { title = "背景事件紀錄（本機）", text = function() return ns.Events and ns.Events.diagText() or "" end },
    -- GF-009: 綠皮調貨所 (automatic collection and manual listings).
    { title = "物資供需（GF-009）", text = function() return ns.Supply and ns.Supply.diagText() or "" end },
    -- GF-014: 業務通知 and the local radar (this computer only; nothing is sent).
    { title = "業務通知與需求雷達（GF-014）", text = function()
        return (ns.Notify and ns.Notify.diagText() or "") .. (ns.SupplyRadar and ("｜" .. ns.SupplyRadar.diagText()) or "") end },
    -- GF-012: 公會黑庫 (who is guild master, the custodian list; GF-012-B: the stock).
    { title = "臨時黑箱（GF-012）", text = function() return ns.Bank and ns.Bank.diagText() or "" end },
    -- GF-009-12: the 找物品 item catalog (SupplyCatalogData.lua; GF-009-13: requests, list time).
    { title = "物品目錄（GF-009-12）", text = function() return ns.SupplyCatalog and ns.SupplyCatalog.diagText() or "" end },
    -- GF-017: the game's guild bank (gold only): balance, log kept here, shared reads.
    -- GF-018-E: and one plain line on where its history is kept.
    { title = "公會銀行（GF-017）", text = function()
        return ns.GuildBank and (ns.GuildBank.diagText() .. "\n" .. ns.GuildBank.storageText()
            .. (ns.GuildThanks and "\n" .. ns.GuildThanks.diagText() or "")) or "" end }, -- GF-049-A
    -- GF-045-A: 公會倉庫's item tabs: what is known, what the last visit read.
    { title = "公會倉庫物品（GF-045-A）", text = function() return ns.GuildStock and ns.GuildStock.diagText() or "" end },
}

-- GF-UI-B (GF-UI-A §2.11): 16 px text (18 px state line, gold section
-- names); the sections sit in a scroll frame, each one right under the one
-- before it (its measured height + 12), so a long one never covers the next.
Diag.WIDTH, Diag.HEIGHT, Diag.BODY_W, Diag.GAP = 640, 700, 570, 12
local heads = {}

-- Place the sections one under the other; returns the content height.
function Diag.sections() return SECTIONS end
function Diag.layout()
    if not window then return 0 end
    local y = 0
    for i = 1, #SECTIONS do
        local head, body = heads[i], lines[i]
        if SECTIONS[i].off then
            head:Hide(); body:Hide()
        else
            head:Show(); body:Show()
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, -y)
            y = y + 22
            body:ClearAllPoints()
            body:SetPoint("TOPLEFT", window.content, "TOPLEFT", 8, -y)
            body.gfY = y
            local h = ns.textHeight(body, Diag.BODY_W)
            body.gfH = h
            body:SetHeight(h)
            y = y + h + Diag.GAP
            head.gfY = body.gfY - 22
        end
    end
    window.content:SetHeight(math.max(1, y))
    return y
end

function Diag.refresh()
    if not window then return end
    local site = Diag.siteShown()
    for i, sec in ipairs(SECTIONS) do
        sec.off = sec.site and not site or nil -- GF-026-A3
        local title = type(sec.title) == "function" and sec.title() or sec.title
        heads[i]:SetText(ns.Themes.tr(title)) -- GF-026-A3: the theme's feature names
        if sec.off then
            lines[i]:SetText("") -- hidden, and nothing left in it
        else
            local ok, value = pcall(sec.text)
            lines[i]:SetText(ok and str(value) or "讀取失敗")
        end
    end
    window.state:SetText(ns.Sync.shortStatus())
    if Diag.testCheck then Diag.testCheck.set(ns.Orders and ns.Orders.testOn() or false) end
    if Diag.locationCheck then Diag.locationCheck.set(ns.Sync.shareLocation()) end -- GF-FIX-A (D-019)
    Diag.placeReport(window)
    Diag.paintThemeRow()
    Diag.layout()
end

function Diag.placeReport(f)
    if not f then return nil end
    if Diag.reportURL() == "" then
        if Diag.reportButton then Diag.reportButton:Hide() end
        return nil
    end
    if not Diag.reportButton then
        Diag.reportButton = ns.OrdersUI.textButton(f, Diag.REPORT_LABEL, function() Diag.openReport() end)
        Diag.reportButton:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, Diag.REPORT_ROW_Y)
        Diag.reportButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(Diag.REPORT_TIP, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        Diag.reportButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    Diag.reportButton:Show()
    return Diag.reportButton
end

---------------------------------------------------------------------------
-- GF-026-A A2 (plan §5.2, §5.3): 外觀 [自動][綠皮][爐石][中性] for this
-- character only; the chosen one is gold. Text changes at once; colours
-- changed after a window was built say so and give 重新載入介面 (no command).
---------------------------------------------------------------------------
Diag.THEME_LABEL = "外觀"
Diag.THEME_X = 100 -- right of 探測
-- The tooltip, from the theme table (Themes.lua names the guilds).
function Diag.themeTip()
    local Th, parts = ns.Themes, {}
    for _, id in ipairs(Th.ORDER) do
        local t = Th.list[id]
        if t.guilds and #t.guilds > 0 then parts[#parts + 1] = table.concat(t.guilds, "、") .. "用" .. t.label end
    end
    return "工具箱的名稱和配色。「" .. Th.AUTO_LABEL .. "」依這個角色的公會：" .. table.concat(parts, "、")
        .. "，其他公會和沒有公會用" .. Th.list.neutral.label .. "。只記在這個角色。"
end
Diag.themeButtons = {}

function Diag.themeRow(f)
    local Th = ns.Themes
    local label = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    label:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Diag.THEME_X, Diag.REPORT_ROW_Y + 7)
    label:SetText(Diag.THEME_LABEL)
    Diag.themeLabel = label
    local x = Diag.THEME_X + ns.labelWidth(Diag.THEME_LABEL) + 8
    for _, c in ipairs(Th.choices()) do
        local b = ns.OrdersUI.textButton(f, c.label, function()
            Th.choose(c.id)
            Diag.refresh()
        end)
        b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, Diag.REPORT_ROW_Y)
        b.themeId = c.id
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(Diag.themeTip(), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        Diag.themeButtons[#Diag.themeButtons + 1] = b
        x = x + (b.gfWidth or b:GetWidth()) + 4
    end
    local r = ns.OrdersUI.textButton(f, Th.RELOAD_LABEL, function()
        local reload = rawget(_G, "ReloadUI") or (rawget(_G, "C_UI") and C_UI.Reload)
        if type(reload) == "function" then reload() end
    end)
    r:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x + 8, Diag.REPORT_ROW_Y)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Th.RELOAD_NOTE, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:Hide()
    Diag.reloadButton = r
    Diag.paintThemeRow()
end

function Diag.paintThemeRow()
    local choice = ns.Themes.choice()
    for _, b in ipairs(Diag.themeButtons) do ns.Theme.setSelected(b, b.themeId == choice) end
    if Diag.reloadButton then
        if ns.Themes.reloadNeeded then Diag.reloadButton:Show() else Diag.reloadButton:Hide() end
    end
end

-- GF-UI-B: 30 px text buttons, 2-4 character names (GF-UI-A §2.11 item 3).
local function button(parent, text, x, fn)
    local b = ns.OrdersUI.textButton(parent, text, fn)
    b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 16)
    return b, x + b.gfWidth + 10
end

---------------------------------------------------------------------------
-- GF-UI-AA (owner: 「請把問題回報處連結放到工具箱內」): 問題回報. An addon
-- cannot open a browser, so the link sits in a box to copy, as DBM's update
-- reminder and Details!' copy window do: selected when shown, put back if
-- typed over, Ctrl+C, ESC closes. The link is ns.Config.report.url only.
---------------------------------------------------------------------------
Diag.REPORT_LABEL = "問題回報"
Diag.REPORT_NAME = "GreenFangToolkit_ReportWindow"
Diag.REPORT_W, Diag.REPORT_H, Diag.REPORT_ROW_Y = 720, 262, 54
Diag.REPORT_TIP = "回報工具箱的問題：拿到回報處的連結"
local report

-- GF-026-A A2: the current theme's report place (Themes.lua; the 綠皮 one is
-- ns.Config.report); the 爐石 and neutral themes have none yet.
function Diag.reportURL()
    local r = ns.Themes.report()
    return str(type(r) == "table" and r.url or ""):match("^%s*(.-)%s*$")
end
function Diag.reportPlace()
    local r = ns.Themes.report()
    local p = str(type(r) == "table" and r.place or "")
    return p ~= "" and p or "回報處"
end
-- The how-to above the link: three lines at most.
function Diag.reportLines()
    return {
        "先截兩張圖：這一頁（同步與診斷）和出問題的畫面。",
        "貼到「" .. Diag.reportPlace() .. "」，寫：工具箱版本、做了什麼、預期結果、實際結果。",
        "下面的連結已經選好：按 Ctrl+C 複製，貼到瀏覽器打開。",
    }
end

-- The link, whole and selected (a key typed into the box puts it back).
local function selectLink(e)
    local url = Diag.reportURL()
    if e:GetText() ~= url then e:SetText(url) end
    if e.SetCursorPosition then e:SetCursorPosition(0) end
    e:HighlightText()
end

local function createReport()
    if report then return report end
    local f = ns.popupWindow(Diag.REPORT_NAME, Diag.REPORT_W, Diag.REPORT_H)
    ns.Theme.formPanel(f)
    f.gfEscLevel = ns.ESC_LEVEL.popup -- ESC closes this before 同步與診斷 under it
    f:SetPoint("CENTER", 0, 40)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if f.TitleText then f.TitleText:SetText(ns.Themes.name() .. "｜問題回報") end
    local inner = Diag.REPORT_W - 40
    f.how = f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    f.how:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -42)
    f.how:SetWidth(inner)
    f.how:SetJustifyH("LEFT")
    if f.how.SetSpacing then f.how:SetSpacing(4) end
    f.how:SetText(table.concat(Diag.reportLines(), "\n"))
    -- One line, as wide as the window: the whole link is in view (it is
    -- copied whole either way: an edit box scrolls, it never cuts to "…").
    local e = ns.Theme.editBox(f, inner, ns.BUTTON_H)
    e:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -122)
    if e.SetMaxLetters then e:SetMaxLetters(0) end
    e:SetScript("OnTextChanged", function(self) if self:GetText() ~= Diag.reportURL() then selectLink(self) end end)
    e:HookScript("OnEditFocusGained", selectLink) -- (Theme.editBox hooks its gold line there)
    e:SetScript("OnMouseUp", selectLink)
    e:SetScript("OnEnterPressed", selectLink)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
    f.link = e
    f.version = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT))
    f.version:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -170)
    f.close = ns.OrdersUI.textButton(f, "關閉", function() f:Hide() end)
    f.close:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:HookScript("OnShow", function() -- (popupWindow hooks Raise and ESC there)
        f.version:SetText("工具箱版本：" .. str(ns.VERSION))
        selectLink(e)
        e:SetFocus()
    end)
    f:HookScript("OnHide", function() e:ClearFocus() end)
    f:Hide()
    report = f
    return f
end

-- Opens the window (nil when no link is set).
function Diag.openReport()
    if Diag.reportURL() == "" then return nil end
    local f = createReport()
    if f:IsShown() then selectLink(f.link); f.link:SetFocus() else f:Show() end
    return f
end
function Diag.reportWindow() return report end

local function create()
    if window then return window end
    -- GF-001-D20: opaque and above the toolkit window (was see-through).
    local f = ns.popupWindow(Diag.WINDOW_NAME, Diag.WIDTH, Diag.HEIGHT)
    -- GF-012-B (owner's screenshot: the page behind showed through): the
    -- opaque form colour, as the forms and drop-down lists (Theme.formPanel).
    ns.Theme.formPanel(f)
    f:SetPoint("CENTER", 0, 20)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if f.TitleText then f.TitleText:SetText(ns.Themes.name() .. "｜同步與診斷") end
    f.state = f:CreateFontString(nil, "ARTWORK", ns.TITLE_FONT)
    f.state:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -36)
    local scroll = ns.createFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -66)
    -- GF-UI-AA: 問題回報 takes a row of its own above the bottom row (full).
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -40, Diag.REPORT_ROW_Y + 38) -- GF-026-A A2: the 外觀 row is always there
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(Diag.BODY_W + 10, 1)
    scroll:SetScrollChild(content)
    f.scroll, f.content = scroll, content
    for i, sec in ipairs(SECTIONS) do
        local head = content:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        head:SetJustifyH("LEFT")
        head:SetText(type(sec.title) == "function" and sec.title() or sec.title)
        heads[i] = head
        local body = content:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
        body:SetWidth(Diag.BODY_W)
        body:SetJustifyH("LEFT")
        if body.SetJustifyV then body:SetJustifyV("TOP") end
        if body.SetWordWrap then body:SetWordWrap(true) end
        lines[i] = body
    end
    -- GF-UI-C (item 12): text only.
    -- 匯出 [TSV] [JSON]  [更新]  [小地圖]  [清除結案]  [ ] 測試
    f.exportLabel = ns.freeText(f:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT))
    f.exportLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 22)
    f.exportLabel:SetText("匯出")
    local x = 20 + ns.labelWidth(f.exportLabel:GetText()) + 6
    Diag.exportTSVButton, x = button(f, "TSV", x, function() ns.UI.startExport("tsv") end)
    Diag.exportJSONButton, x = button(f, "JSON", x, function() ns.UI.startExport("json") end)
    Diag.refreshButton, x = button(f, "更新", x + 6, Diag.refresh)
    Diag.minimapButton, x = button(f, "小地圖", x, function(self)
        ns.Framework.resetMinimap()
        self:SetText("已重置")
        ns.after(3, function() self:SetText("小地圖") end)
    end)
    -- GF-UI-C (owner): delete my closed orders, after the game's confirm box.
    -- GF-001-D15 (owner did not understand 「清除紀錄」): says what it deletes.
    Diag.clearButton, x = button(f, Diag.CLEAR_LABEL, x, function() Diag.askClearOrders() end)
    Diag.clearButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Diag.CLEAR_TIP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    Diag.clearButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    Diag.minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("重置")
        GameTooltip:Show()
    end)
    Diag.minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- GF-UI-B: the order test mode (Orders.setTestMode). Off deletes the test orders.
    Diag.testCheck = ns.checkBox(f, "測試", x + 6, -(Diag.HEIGHT - 16 - 29), function(on)
        if ns.Orders then ns.Orders.setTestMode(on) end
        Diag.refresh()
        if ns.OrdersUI and ns.OrdersUI.refresh then ns.OrdersUI.refresh() end
        if ns.Recipes and ns.Framework.isModuleShown("recipes") then ns.Recipes.refresh() end
    end)
    -- GF-UI-AA: 問題回報, right, on its own row above the bottom row; no
    -- button when the theme has no report link (GF-026-A A2: made or hidden
    -- again whenever the window refreshes, Diag.placeReport).
    Diag.placeReport(f)
    -- GF-026-A A2: 外觀 on the same row, between 探測 and 問題回報.
    Diag.themeRow(f)
    -- GF-FIX-A (D-019): share my location, on unless the player turns it off.
    -- Off withdraws the shared one (Sync.setShareLocation). Top right, on the
    -- status line (the bottom row is full).
    local lx = Diag.WIDTH - 40 - 28 - ns.labelWidth("分享位置")
    Diag.locationCheck = ns.checkBox(f, "分享位置", lx, -30, function(on)
        ns.Sync.setShareLocation(on)
        Diag.refresh()
    end)
    Diag.locationCheck.set(ns.Sync.shareLocation())
    f:SetScript("OnShow", Diag.refresh)
    f:Hide()
    window = f
    return f
end

-- 清除結案: the game's confirm box with how many; nothing to delete = nothing asked.
function Diag.askClearOrders()
    local O = ns.Orders
    if not O then return nil end
    local n = O.closedCounts()
    if n.total == 0 then
        if Diag.clearButton then
            Diag.clearButton:SetText("沒有結案")
            ns.after(3, function() Diag.clearButton:SetText(Diag.CLEAR_LABEL) end)
        end
        return nil
    end
    return ns.GuildAdmin.confirm(string.format("清除你已經結束的委託紀錄？進行中的委託不會動。\n我下的 %d、我接的 %d、測試 %d、歷史 %d",
        n.w, n.j, n.test, n.history), function()
        O.clearClosed()
        Diag.refresh()
        if ns.OrdersUI and ns.OrdersUI.refresh then ns.OrdersUI.refresh() end
    end)
end

-- GF-FIX-C (review low-17): OnShow refreshes; an open window is refreshed once here.
function Diag.open()
    local w = create()
    if w:IsShown() then Diag.refresh() else w:Show() end
    return window
end

function Diag.toggle()
    if window and window:IsShown() then window:Hide(); return false end
    Diag.open()
    return true
end

function Diag.isShown() return window ~= nil and window:IsShown() end
function Diag.lines() return lines end
function Diag.heads() return heads end
function Diag.window() return window end

-- GF-UI-S (owner 2026-11-28): the 「診斷」 buttons at the bottom right of
-- 名冊／委託／冒險 are gone; the sync status colour is on the version at the
-- top right (Framework.paintInfo), which opens this window too.
local function onChange()
    if ns.Framework and ns.Framework.paintInfo then ns.Framework.paintInfo() end
    if Diag.isShown() then ns.coalesce("diag", 1, function() if Diag.isShown() then Diag.refresh() end end) end
end
ns.Sync.onChange(onChange)
ns.Share.onUpdate(onChange)

-- GF-PROBE-2 (D-025, owner: buttons only): 「探測」 at the left of 問題回報's
-- row opens the live probe window (Probe.Live, in Probe.lua).
Diag.PROBE_LABEL = "探測"
Diag.PROBE_TIP = "測外包通訊、冒險訊號、位面、營火法術；結果寫在畫面上，只存在這台電腦"
do
    local open = Diag.open
    function Diag.open(...)
        local w = open(...)
        local L = ns.Probe and ns.Probe.Live
        if w and L and not Diag.probeButton then
            local b = ns.OrdersUI.textButton(w, Diag.PROBE_LABEL, function() L.ui.open() end)
            b:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 20, Diag.REPORT_ROW_Y)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(Diag.PROBE_TIP, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            -- No 問題回報 row: the text area ends above this button instead.
            if Diag.reportURL() == "" and w.scroll then
                w.scroll:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -40, Diag.REPORT_ROW_Y + 38)
            end
            Diag.probeButton = b
        end
        return w
    end
end
