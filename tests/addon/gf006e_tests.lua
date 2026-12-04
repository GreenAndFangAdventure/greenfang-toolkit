-- GF-006-E (owner, 0.16.23: 「沒看到拍賣場掃描」): the 「掃描行情」 button is
-- always found and can always be pressed: the auction house window built late
-- (a few one-shot checks), another window or none (top middle of the screen),
-- a window at the screen's edge (left outside or inside), the guild still
-- loading, the interaction event as a second way in, the window seen without
-- any event, the button in the order form's 行情 row, the one line in 同步與診斷
-- (owner: 「我要按鈕，我不想用指令」: no /gftk scan), /gftk probe auction (dev
-- only). Offline; made-up data.

return function(T)
    local test, eq, ok, wow, ADDON_DIR = T.test, T.eq, T.ok, T.wow, T.ADDON_DIR

    local function has(s, sub) return tostring(s or ""):find(sub, 1, true) ~= nil end
    local function said(sub)
        for _, l in ipairs(wow.printed()) do if has(l, sub) then return true end end
        return false
    end
    local function lines()
        local out = {}
        for _, l in ipairs(GameTooltip._lines or {}) do out[#out + 1] = tostring(l.text) end
        return table.concat(out, "\n")
    end

    local oldFaction
    local function login()
        wow.reset()
        _G.AuctionHouseFrame, _G.AuctionFrame = nil, nil
        local ns = wow.login(ADDON_DIR)
        wow.advance(25)
        oldFaction = UnitFactionGroup
        UnitFactionGroup = function(u) if u == "npc" then return "Horde" end return oldFaction(u) end
        UIParent.GetWidth = function() return 1920 end
        UIParent.GetHeight = function() return 1080 end
        wow.clearPrinted()
        return ns
    end
    local function done()
        _G.AuctionHouseFrame, _G.AuctionFrame = nil, nil
        C_AuctionHouse, C_Item = nil, nil
        if oldFaction then UnitFactionGroup = oldFaction end
    end
    -- An auction house window from l to r (screen pixels).
    local function window(name, l, r)
        local f = CreateFrame("Frame", name, UIParent)
        f:SetSize(r - l, 500)
        f.GetLeft = function() return l end
        f.GetRight = function() return r end
        _G[name] = f
        return f
    end
    local function whole(n)
        local list = {}
        for i = 0, n - 1 do list[i] = { item = 3000 + i, count = 1, buyout = 100 + i } end
        C_AuctionHouse = {
            ReplicateItems = function() end,
            GetNumReplicateItems = function() return n end,
            GetReplicateItemInfo = function(i)
                local a = list[i]
                return "x", 1, a.count, 1, true, 1, 0, 0, 0, a.buyout, 0, false, nil, "s", nil, 0, a.item, true
            end,
        }
    end
    local function point(b) return (b._points or {})[1] or {} end

    test("GF-006-E window built after the event: the button shows at once (top middle), then moves to the window", function()
        local ns = login()
        local U = ns.OrdersUI
        wow.fire("AUCTION_HOUSE_SHOW")
        local b = U.scanButton()
        ok(b and b:IsShown(), "shown although no window is there yet")
        eq(b.where, "screen", "top middle of the screen")
        eq(point(b)[1], "TOP", "anchored to the screen's top"); eq(point(b)[2], UIParent, "on UIParent")
        eq(b._strata, "DIALOG", "above the auction house window")
        window("AuctionHouseFrame", 400, 1200)
        wow.advance(1)
        eq(b.where, "right", "moved to the window once it is there")
        eq(point(b)[2], _G.AuctionHouseFrame, "anchored to the window")
        eq(point(b)[3], "TOPRIGHT", "outside its top right")
        wow.fire("AUCTION_HOUSE_CLOSED")
        ok(not b:IsShown(), "goes when the auction house closes")
        -- The checks stop: a window appearing later does not move a hidden button.
        _G.AuctionHouseFrame:Hide()
        wow.advance(10)
        eq(b.where, "right", "no check runs after closing")
        done()
    end)

    test("GF-006-E the checks are one-shot: at most four, none once placed or closed", function()
        local ns = login()
        local U = ns.OrdersUI
        local n = 0
        local place = U.placeScanButton
        U.placeScanButton = function(...) n = n + 1; return place(...) end
        wow.fire("AUCTION_HOUSE_SHOW")
        wow.advance(30)
        eq(n, 1 + #U.SCAN_RETRY, "first place plus the one-shot checks, no window ever")
        wow.fire("AUCTION_HOUSE_CLOSED")
        n = 0
        window("AuctionHouseFrame", 400, 1200)
        wow.fire("AUCTION_HOUSE_SHOW")
        wow.advance(30)
        eq(n, 1, "window there and placed: no checks")
        U.placeScanButton = place
        done()
    end)

    test("GF-006-E a window at the screen's edge: left outside, or inside; another window or none: the screen", function()
        local ns = login()
        local U = ns.OrdersUI
        window("AuctionHouseFrame", 1100, 1880)
        wow.fire("AUCTION_HOUSE_SHOW")
        local b = U.scanButton()
        eq(b.where, "left", "right side runs off the screen: left outside")
        eq(point(b)[3], "TOPLEFT", "anchored to the window's top left")
        ok(point(b)[4] < -32, "the button and its name sit left of the window")
        wow.fire("AUCTION_HOUSE_CLOSED")
        window("AuctionHouseFrame", 20, 1900)
        wow.fire("AUCTION_HOUSE_SHOW")
        eq(b.where, "inside", "no room either side: inside the top right")
        eq(point(b)[1], "TOPRIGHT"); eq(point(b)[3], "TOPRIGHT")
        wow.fire("AUCTION_HOUSE_CLOSED")
        -- Another AddOn hid the game's window and shows its own.
        _G.AuctionHouseFrame:Hide()
        wow.fire("AUCTION_HOUSE_SHOW")
        eq(b.where, "screen", "the game's window hidden: top middle of the screen")
        ok(b:IsShown(), "still shown")
        wow.fire("AUCTION_HOUSE_CLOSED")
        ok(not b:IsShown(), "and goes on closing")
        -- The old auction window name counts too.
        _G.AuctionHouseFrame = nil
        window("AuctionFrame", 0, 600)
        wow.fire("AUCTION_HOUSE_SHOW")
        eq(b.where, "right"); eq(b.anchorName, "AuctionFrame")
        done()
    end)

    test("GF-006-E guild still loading: the opening waits a few seconds, then the button comes; diagnostics say so", function()
        local ns = login()
        wow.state.guildNameLoading = true
        wow.fire("AUCTION_HOUSE_SHOW")
        local P = ns.Prices
        ok(not P.ah.open, "not open while the guild loads")
        eq(P.ah.blocked, 1, "counted as held back")
        ok(P.ah.waiting, "waiting")
        ok(has(ns.Diag.auctionText(), "公會資料載入中"), "diagnostics: " .. ns.Diag.auctionText())
        ns.Prices.scanNow()
        ok(said("公會資料還在載入"), "the button says why")
        wow.state.guildNameLoading = false
        wow.advance(4)
        ok(P.ah.open, "open once the guild is known")
        ok(ns.OrdersUI.scanButton() and ns.OrdersUI.scanButton():IsShown(), "button shown")
        -- Never loads: the waiting ends by itself.
        wow.fire("AUCTION_HOUSE_CLOSED")
        wow.state.guildNameLoading = true
        wow.fire("AUCTION_HOUSE_SHOW")
        wow.advance(30)
        ok(not P.ah.waiting, "stopped waiting after the last check")
        wow.state.guildNameLoading = false
        done()
    end)

    test("GF-006-E the interaction event opens and closes it too; both events at once count once", function()
        local ns = login()
        local P = ns.Prices
        local shows = 0
        local show = ns.OrdersUI.auctionShown
        ns.OrdersUI.auctionShown = function(...) shows = shows + 1; return show(...) end
        wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 5) -- a merchant: not the auction house
        ok(not P.ah.open, "other interactions do nothing")
        wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 21)
        ok(P.ah.open, "auctioneer opens it")
        wow.fire("AUCTION_HOUSE_SHOW")
        eq(shows, 1, "the second event of the same opening is ignored")
        wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 21)
        ok(not P.ah.open, "and closes it")
        eq(P.ah.heard.AUCTION_HOUSE_SHOW, 1); eq(P.ah.heard.PLAYER_INTERACTION_MANAGER_FRAME_SHOW, 1)
        ns.OrdersUI.auctionShown = show
        -- A client without the event: diagnostics name it.
        ns.missingEvents[#ns.missingEvents + 1] = "AUCTION_HOUSE_SHOW"
        ok(has(ns.Diag.auctionText(), "這台客戶端沒有：AUCTION_HOUSE_SHOW"), ns.Diag.auctionText())
        ok(has(ns.Diag.pricesText(), "拍賣場檢查"), "in the 價格 part of 同步與診斷")
        done()
    end)

    test("GF-006-E the button: started, done with a count; combat; stop; closed; no command", function()
        local ns = login()
        local P = ns.Prices
        ns.handleSlash("scan")
        ok(not said("掃描行情"), "no /gftk scan (owner: buttons only)")
        P.scanNow()
        ok(said("請先找拍賣師打開拍賣場"), "closed: find an auctioneer")
        whole(40)
        wow.fire("AUCTION_HOUSE_SHOW")
        wow.clearPrinted()
        local b = ns.OrdersUI.scanButton()
        b._scripts.OnClick(b, "LeftButton")
        ok(said("開始了"), "started")
        P.onReplicate()
        wow.advance(5)
        eq(P.scanState().state, "done")
        ok(said("完成，記了 40 種物品的價格"), "done with how many items")
        wow.clearPrinted()
        wow.enterCombat()
        b._scripts.OnClick(b, "LeftButton")
        ok(said("戰鬥中不能掃描"), "combat")
        wow.leaveCombat()
        -- Left click starts, right click stops.
        wow.clearPrinted()
        b._scripts.OnClick(b, "LeftButton")
        ok(said("開始了"), "button starts with the same line")
        b._scripts.OnClick(b, "RightButton")
        ok(said("已停止"), "right click stops")
        eq(P.scanState().state, "stopped")
        -- Closing in the middle says it was cut off.
        wow.clearPrinted()
        b._scripts.OnClick(b, "LeftButton"); P.onReplicate()
        wow.fire("AUCTION_HOUSE_CLOSED")
        wow.advance(2)
        ok(said("拍賣場關了，掃描中斷"), "closed in the middle")
        -- Guild info still loading: says so, no scan (GF-026-A: any guild,
        -- or none, may scan; the prices then stay on this computer).
        wow.clearPrinted()
        ns.Prices.ah.open = false
        local real = ns.guildState
        ns.guildState = function() return "loading" end
        P.scanNow()
        ok(said("公會資料還在載入"), "loading")
        ns.guildState = real
        done()
    end)

    test("GF-006-E no event at all: the game's window showing opens it, and its closing ends it", function()
        local ns = login()
        local P = ns.Prices
        whole(5)
        local ah = window("AuctionHouseFrame", 400, 1200)
        ah:Hide()
        wow.fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
        ah:Show()
        ok(not P.ah.open, "waits a moment for an event")
        wow.advance(1)
        ok(P.ah.open and P.ah.recovered, "open from the window")
        ok(ns.OrdersUI.scanButton():IsShown(), "the button came")
        eq(ns.OrdersUI.scanButton().where, "right", "by the window")
        ok(has(ns.Diag.auctionText(), "沒事件靠視窗發現 1 次"), ns.Diag.auctionText())
        local b = ns.OrdersUI.scanButton()
        b._scripts.OnClick(b, "LeftButton")
        ok(said("開始了"), "the button scans")
        ah:Hide()
        ok(not P.ah.open, "window closed: closed")
        ok(not ns.OrdersUI.scanButton():IsShown(), "button gone")
        -- With the event, the window showing adds nothing.
        local shows = 0
        local show = ns.OrdersUI.auctionShown
        ns.OrdersUI.auctionShown = function(...) shows = shows + 1; return show(...) end
        ah:Show(); wow.fire("AUCTION_HOUSE_SHOW")
        wow.advance(1)
        eq(shows, 1, "one opening")
        ok(not P.ah.recovered, "from the event")
        ns.OrdersUI.auctionShown = show
        done()
    end)

    test("GF-006-E order form: no market and the auction house open: 「掃描行情」 right next to 行情", function()
        local ns = login()
        local U = ns.OrdersUI
        C_Item = { GetItemCount = function() return 0 end, GetItemNameByID = function() return "測試物品" end }
        ns.Prices.storeReagents(2660, { output = 2862, yield = 1, list = { { id = 2770, n = 1 } } })
        ns.Framework.open("orders")
        U.openOrder({ recipe = 2660, skill = 164, crafters = {} })
        local f = _G[U.POPUP_NAME]
        eq(f.market._text, U.TEXT.noMarket, "closed: the words say how")
        ok(not f.scanLink:IsShown(), "no button while closed")
        whole(3)
        wow.fire("AUCTION_HOUSE_SHOW")
        ok(f.scanLink:IsShown(), "open: the button")
        eq(f.market._text, U.TEXT.noMarketOpen, "and short words before it")
        eq(f.scanLink:GetText(), U.TEXT.scanName, "named 掃描行情")
        eq(point(f.scanLink)[2], f.market, "next to the 行情 words")
        wow.clearPrinted()
        f.scanLink._scripts.OnClick(f.scanLink)
        ok(said("開始了"), "pressing it scans")
        ns.Prices.onReplicate()
        wow.advance(5)
        ok(said("完成"), "done line")
        wow.fire("AUCTION_HOUSE_CLOSED")
        ok(not f.scanLink:IsShown(), "closed: gone again")
        done()
    end)

    test("GF-006-E 同步與診斷 價格: one line says events, the window, the button and whether it is on the screen", function()
        local ns = login()
        local t = ns.Diag.auctionText()
        ok(has(t, "拍賣場關著") and has(t, "請開著拍賣場時看這一行") and has(t, "還沒出現過"), t)
        window("AuctionHouseFrame", 400, 1200)
        wow.fire("AUCTION_HOUSE_SHOW")
        local b = ns.OrdersUI.scanButton()
        b.GetLeft = function() return 1204 end; b.GetRight = function() return 1236 end
        b.GetTop = function() return 900 end; b.GetBottom = function() return 868 end
        t = ns.Diag.auctionText()
        ok(has(t, "開關事件收到 1 次") and has(t, "拍賣場開著"), t)
        ok(has(t, "拍賣場視窗：AuctionHouseFrame"), "window by name")
        ok(has(t, "掃描行情按鈕：顯示中（拍賣場視窗外的右上角，在畫面內：是）"), t)
        ok(not has(t, "\n") and not has(t, "/gftk"), "one line, no command")
        ok(has(ns.Diag.pricesText(), "拍賣場檢查"), "in 價格")
        b.GetLeft = function() return 1900 end; b.GetRight = function() return 1932 end
        ok(has(ns.Diag.auctionText(), "在畫面內：否"), "off the screen")
        _G.AuctionHouseFrame:Hide()
        ok(has(ns.Diag.auctionText(), "拍賣場視窗：找不到"), "no window")
        done()
    end)

    test("GF-006-E /gftk probe auction (dev): events, window name, button and whether on screen, functions, last scan", function()
        local ns = login()
        whole(2)
        window("AuctionHouseFrame", 400, 1200)
        wow.fire("AUCTION_HOUSE_SHOW")
        local b = ns.OrdersUI.scanButton()
        b.GetLeft = function() return 1204 end; b.GetRight = function() return 1236 end
        b.GetTop = function() return 900 end; b.GetBottom = function() return 868 end
        wow.clearPrinted()
        ns.handleSlash("probe auction")
        local text = ns.Probe.copyText() or ""
        ok(has(text, "AUCTION_HOUSE_SHOW 收到 1 次"), "event came")
        ok(has(text, "AuctionHouseFrame 顯示中"), "window by name")
        ok(has(text, "掃描行情按鈕：顯示中"), "button shown")
        ok(has(text, "拍賣場視窗外的右上角"), "where, in words")
        ok(has(text, "在畫面內：是"), "on the screen")
        ok(has(text, "ReplicateItems 有") and has(text, "SendBrowseQuery 沒有"), "functions")
        ok(has(text, "還沒有掃描"), "last scan")
        ok(said("拍賣場探測"), "also in the chat")
        ok(not has(text, "測試甲") and not has(text, "Player-"), "no character name or GUID")
        -- Off the screen is reported.
        b.GetLeft = function() return 1900 end; b.GetRight = function() return 1932 end
        ns.handleSlash("probe auction")
        ok(has(ns.Probe.copyText(), "在畫面內：否"), "off the screen")
        -- Closed: a reminder to type it with the auction house open.
        wow.fire("AUCTION_HOUSE_CLOSED")
        ns.handleSlash("probe auction")
        ok(has(ns.Probe.copyText(), "請在拍賣場開著時"), "reminder")
        done()
    end)

    test("GF-006-E words: buttons only (no command); where the button is; the manual's steps", function()
        local ns = login()
        local U = ns.OrdersUI
        ok(has(U.TEXT.noMarket, "拍賣師") and has(U.TEXT.noMarket, "「掃描行情」"), U.TEXT.noMarket)
        ok(not has(U.TEXT.noMarket, "右上角旁"), "the old place is gone")
        ok(ns.labelWidth(U.TEXT.noMarket) <= 520, "one line in the form")
        local market = table.concat(U.HINT.market, "\n")
        ok(has(market, "螢幕上方中間") and has(market, "「行情」旁"), market)
        ok(has(ns.Help.TEXT.form_market[2], "掃描行情"), "help mode")
        local all = market .. U.TEXT.noMarket .. ns.Help.TEXT.form_market[2] .. table.concat(U.HINT.scan, "")
        for _, v in pairs(ns.Prices.SAY) do all = all .. v end
        ok(not has(all, "/gftk"), "no command in the players' words")
        local b
        window("AuctionHouseFrame", 400, 1200)
        wow.fire("AUCTION_HOUSE_SHOW")
        b = U.scanButton()
        b._scripts.OnEnter(b)
        ok(has(lines(), "聊天框") and not has(lines(), "/gftk"), "the button's hint: " .. lines())
        local h = io.open(ADDON_DIR .. "/../../tests/addon/MANUAL.md", "rb")
        local manual = h and h:read("*a") or ""
        if h then h:close() end
        local sec = manual:match("## GF%-006%-E.*$") or ""
        ok(has(sec, "拍賣場檢查") and has(sec, "同步與診斷"), "manual: the screenshot of 同步與診斷")
        ok(not has(sec, "/gftk"), "manual: no command for the owner")
        local h2 = io.open(ADDON_DIR .. "/../../CHANGELOG.md", "rb")
        local log = h2 and h2:read("*a") or ""
        if h2 then h2:close() end
        ok(not has(log, "/gftk scan"), "changelog: no /gftk scan")
        done()
    end)
end
