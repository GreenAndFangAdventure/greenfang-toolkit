-- SupplyUI (GF-009-05/08, v2.0 §7, 附錄 A §7): the 綠皮調貨所 page and the
-- listing form. Built from the theme (Theme.lua) and the toolkit's widgets
-- only; every item row is the game's own item icon + name + quantity. Only
-- the visible rows have frames; the page reads local results and never sends
-- anything by itself. 聯絡 only fills the whisper box; the player sends it.

local _, ns = ...
local str = ns.str

local UI = {}
ns.SupplyUI = UI
local Supply, L = ns.Supply, ns.SupplyListings
local Th, W = ns.Theme, ns.Widgets

UI.ID = "supply"
UI.ROW_H, UI.ICON = 44, 36
UI.ROWS = 10 -- GF-009-16: one row less for the filter row
-- GF-UI-P: the narrow list gives 22 px to its scroll bar (it ends before the divider at 570).
UI.LIST_X, UI.LIST_W = 22, 518
UI.BAR_GAP = 4 -- between a list's rows and its scroll bar (the wide list and the detail end at 1078)
-- GF-UI-I (owner 0.16.2: 中間一條直線、右半邊空著): with nothing to show on
-- the right (no row chosen, or a row without matches) the list takes the
-- whole width and the divider goes away; the extra width goes to 物品.
UI.LIST_W_WIDE = 1056
-- GF-UI-V: always the whole width now (the right column is gone).
function UI.listWidth() return UI.LIST_W_WIDE end
UI.DETAIL_X, UI.DETAIL_W = 586, 492
UI.DETAIL_ROWS = 9
-- GF-UI-F: a column header over the list (物品 / 數量 / 可能提供 or 需要 / 時效),
-- the rows under it; the detail on the right starts at the header too.
-- GF-UI-H (owner 0.16.0: 分頁「調貨所」壓在標題上、「我的刊登」和「刊登」貼在一起、
-- 「手動刊登」貼右邊界): no page title of its own (the window title and the
-- sub-tab already name it); under the sub-tab row (its line ends 29 px into
-- the page) come two rows: BAR_Y the tabs + the two check boxes over the
-- detail column; TOOL_Y 刊登 then 收集組 on the left (GF-UI-K; was 刊登 at the list's right edge).
UI.BAR_Y, UI.TOOL_Y = -40, -84
-- GF-FIX-F (owner: 「如果是開關，要很明確地展現」): the two switches sit on
-- the right, one per row (BAR_Y 自動集料, TOOL_Y 手動刊登), apart from the
-- tabs and 收集組 on the left. Each: its name, a button that reads 開 or 關
-- (the state in words; gold when on), one line of what it does now, and 說明
-- (a card with the full text; 自動集料's also lists the collection items).
UI.AUTO_TEXT, UI.MANUAL_TEXT = "自動集料", "手動刊登" -- switches, not filters (GF-UI-I): names kept
-- GF-009-15 (owner): the state is two cells side by side, 「開｜關」: the
-- current one lit (gold edge, gold text), the other grey; a click on a cell
-- sets that state. SWITCH_W is the pair's width.
UI.SWITCH_X = { name = 586, button = 664, line = 760 } -- line: 8 px after the pair
UI.SWITCH_CELL_W = 44
UI.SWITCH_W = 2 * UI.SWITCH_CELL_W
-- GF-UI-X (owner: 「開關改 ON OFF」): the cells read ON / OFF. Each cell is 44 px:
-- 「OFF」 is 33 px at the upper estimate (ns.labelWidth), so the width stays.
UI.SWITCH_STATE = { on = "ON", off = "OFF" }
-- GF-UI-S (owner 2026-11-28): one button, 集料項目 (the list of what 自動集料 looks at);
-- 手動刊登's 說明 is gone. What the two cards explained is in the 說明 mode (HelpText.lua).
UI.SWITCH_HELP = { auto = { text = "集料項目", w = 84 } }
UI.SWITCH_RIGHT = 1078 -- the detail column's right edge (DETAIL_X + DETAIL_W)
UI.SWITCH_LINE = {
    auto = { on = "依任務與存貨算缺件並分享", off = "已關閉：不計算、不分享" }, -- GF-009-15
    manual = { on = "自己發布徵求或供應並分享", off = "已關閉：不分享、不顯示刊登" },
}
-- GF-067-A (D-038 ③, GF-064-A §三): the two switches and 分享的餘料 are on
-- 職工檔案 → 個人設定 → 物資調度 now (the same setters and saved fields);
-- here one line of state and 「個人設定」 (SettingsUI.hint) at the top right,
-- 集料項目 at its right end. The words above stay: 個人設定 uses them.
UI.HINT_X, UI.HINT_W = UI.SWITCH_X.name, 270
UI.ITEMS_BUTTON = UI.SWITCH_HELP.auto
UI.SWITCH_TIP = {
    auto = "自動集料（預設開，可隨時關）：依白名單任務的進度和你的行囊、材料袋、銀行、信箱，自動算出缺的和可能多的物品，"
        .. "只把這些物品的數量分享給公會。按「集料項目」看包含的物品。",
    manual = "手動刊登：自己發布徵求或供應，分享給公會。關掉後不再分享我的刊登，也不顯示別人的刊登。",
}
-- The card (a W.flowCard frame, built when first opened). GF-UI-S: only 自動集料's,
-- 集料項目: 分享的餘料 and the items; its sentences moved to the 說明 mode.
UI.CARD_NAME = { auto = "GreenFangToolkit_SupplyAutoCard" }
UI.CARD_W = 640
UI.CARD_TITLE = { auto = "集料項目" }
UI.CARD_SUB, UI.CARD_LINES = {}, {}
UI.CARD_ITEMS_TITLE = "包含的項目"
-- GF-009-15 (owner 2026-11-27): each player chooses what the shared surplus
-- counts; the same two-cell look as 「開｜關」; default 全部.
UI.SHARE_TEXT = "分享的餘料"
UI.SHARE_STATE = { on = "全部", off = "只算身上" }
UI.SHARE_CELL_W = { on = 56, off = 84 }
UI.SHARE_TIP = "分享給公會的「可能多幾個」要算哪裡：全部＝行囊、材料袋、銀行、信箱（未收）；只算身上＝行囊和材料袋。缺幾個一律四處都算。"
UI.CARD_RULE_STATE = { experimental = "實驗，尚未實機確認", enabled = "正式規則" }
-- GF-009-Q: four across (a four-page chapter is one row), so four collections still fit on screen.
-- GF-009-R (owner: 「介面有點重疊」): the icon fits inside its row (a 36 px icon in a 28 px
-- row reached up into the chapter label), and a chapter whose names do not fit four
-- across (紅色水晶 x7) uses fewer columns.
UI.CARD_COLS, UI.CARD_ROW_H, UI.CARD_ICON = 4, 30, 24
-- GF-UI-K: an ended listing of mine sits after the live ones, faded.
UI.ENDED_ALPHA = 0.55
-- GF-UI-K: 交易條件 / 備註 lines of my listing: label 4..80, value from 84.
UI.LISTING_VALUE_X, UI.LISTING_VALUE_W = 84, 400
UI.POST_W = 96
-- GF-UI-K (owner) had no 「＋」; GF-UI-P (owner 2026-11-28): 「＋」 in front, as ＋冒險單 /
-- ＋職工單 / ＋下單, so it reads as adding one.
UI.POST_TEXT = "＋刊登"
-- GF-009-16: the filter row (FILTER_Y) sits between the tool row and the column header.
UI.HEAD_Y, UI.HEAD_H = -172, 28
UI.FILTER_Y = -128
UI.TOP = UI.HEAD_Y - UI.HEAD_H - 4
UI.EXPAND = 16
-- Row columns (x inside a row, width); the quantity is right-aligned.
UI.COL = {
    expand = { x = 4, w = 16 },
    icon = { x = 24, w = 36 },
    -- GF-UI-P: 22 px less for the scroll bar, taken from 物品 (the others move left).
    name = { x = 66, w = 158 },
    qty = { x = 230, w = 92 },
    match = { x = 334, w = 96 },
    fresh = { x = 438, w = 72 },
}
-- GF-009-16 (owner 0.16.19: 「1／0」 could not be told apart or filtered): 調貨看板
-- has one column each for 徵求, 供應 and 黑箱 (people, people, pieces), then
-- 在線 and 時效. The columns after 物品 per tab (x, w at the narrow width;
-- right = right-aligned); 我的刊登 keeps its three (UI.COL).
UI.COLS = {
    guild = {
        name = { x = 66, w = 138 },
        { key = "need", x = 210, w = 56, right = true },
        { key = "offer", x = 272, w = 56, right = true },
        { key = "stock", x = 334, w = 64, right = true },
        { key = "on", x = 410, w = 44 },
        { key = "fresh", x = 458, w = 52 },
    },
    mine = {
        name = { x = 66, w = 158 },
        { key = "qty", x = 230, w = 92, right = true },
        { key = "match", x = 334, w = 96 },
        { key = "fresh", x = 438, w = 72 },
    },
}
-- GF-UI-V (owner 0.16.25: 「調貨看板右邊的細項欄感覺很多餘…主要清單應該要能看到
-- 幾乎大部分的項目」): no column on the right any more. The list takes the page's
-- width and shows most of what the right side had: who (刊登人), 可申領 and
-- 交易條件 on 調貨看板; 交易條件 and 備註 on 我的刊登. A click on a row opens
-- the rest (every person with 聯絡; 修改／續期／結束／刪除) in a small window
-- next to the row (UI.detailPop), placed like a recipe's window (Widgets.tipPlace).
-- baseW: the width the x's are for (no stretching).
UI.COLS_WIDE = {
    guild = {
        -- GF-063-B: three place columns of four characters (會友手上, 臨時黑箱,
        -- 公會倉庫); 物品, 刊登人 and 交易條件 gave the room.
        baseW = 1056, name = { x = 66, w = 176 },
        { key = "need", x = 248, w = 56, right = true },
        { key = "offer", x = 310, w = 72, right = true }, -- 會友手上
        { key = "stock", x = 388, w = 72, right = true }, -- 臨時黑箱 (custodians)
        { key = "vault", x = 466, w = 72, right = true }, -- 公會倉庫
        { key = "avail", x = 544, w = 60, right = true },
        { key = "on", x = 612, w = 52 },
        { key = "fresh", x = 670, w = 52 },
        { key = "who", x = 730, w = 156 },
        { key = "terms", x = 892, w = 156 },
    },
    mine = {
        baseW = 1056, name = { x = 66, w = 220 },
        { key = "qty", x = 292, w = 92, right = true },
        { key = "match", x = 396, w = 96 },
        { key = "fresh", x = 500, w = 72 },
        { key = "terms", x = 580, w = 160 },
        { key = "note", x = 748, w = 300 },
    },
}
UI.CELLS = 9 -- the most columns after 物品 (調貨看板's, GF-UI-V; GF-063-B: 公會倉庫 of its own)
-- Cell colours on 調貨看板: 徵求 gold, 供應 green, 黑箱 the 黑箱 purple.
UI.NEED_COLOR, UI.OFFER_COLOR = { 1, 0.82, 0 }, { 0.45, 0.9, 0.45 }
-- The detail list: who, how many, online, how fresh, where from, 聯絡.
UI.DETAIL_HEAD_Y = UI.HEAD_Y - 52
UI.DETAIL_TOP = UI.DETAIL_HEAD_Y - UI.HEAD_H - 4
UI.DCOL = {
    name = { x = 4, w = 130 }, what = { x = 138, w = 96 }, on = { x = 238, w = 44 },
    fresh = { x = 286, w = 44 }, src = { x = 334, w = 84 },
}
UI.FORM_NAME = "GreenFangToolkit_SupplyForm"
UI.PICKER_NAME = "GreenFangToolkit_SupplyBagPicker"
UI.FINDER_NAME = "GreenFangToolkit_SupplyItemFinder"
UI.PLACEHOLDER = "Interface\\Icons\\INV_Misc_QuestionMark"
-- GF-UI-F: no sentence under the list; the same words are the 聯絡 tooltip.
UI.CONTACT_TIP = "僅供資訊媒合，交換條件由雙方自行協議"
UI.POPUP_DISCARD = "GREENFANGTOOLKIT_SUPPLY_DISCARD"
UI.DISCARD_TEXT = "放棄未儲存的修改？"

-- Column names per tab (GF-UI-F).
UI.HEADINGS = {
    guild = { "物品", "徵求", "供應", "黑箱", "在線", "時效" }, -- GF-009-16
    mine = { "物品", "類型／數量", "狀態", "時效" }, -- GF-UI-K: the cell reads 「徵求 1」
}
UI.HEADINGS_WIDE = { -- GF-UI-V
    -- GF-063-B (owner 0.16.74: 「調貨所應該要可以篩選出在黑庫還是公倉等等的存放地點」):
    -- one column per place, so a row says where the thing is: 會友手上 (was
    -- 供應: people), 臨時黑箱 (custodians only, pieces), 公會倉庫 (pieces). An
    -- item in more than one place has a number in each of those columns.
    guild = { "物品", "徵求", "會友手上", "臨時黑箱", "公會倉庫", "可申領", "在線", "時效", "刊登人", "交易條件" },
    mine = { "物品", "類型／數量", "狀態", "時效", "交易條件", "備註" },
}
UI.WHO_MAX = 2 -- 刊登人: two names, then 「等 N 位」
UI.TERMS_MANY = "多種（點列看）"
-- The detail window (GF-UI-V): page coordinates of the old right column map
-- into it by (x - POP_X, y - POP_Y); its size holds the old column.
UI.DETAIL_NAME = "GreenFangToolkit_SupplyDetail"
UI.DETAIL_TITLE = "細項"
UI.POP_X, UI.POP_Y = 586 - 16, -172 + 48 -- DETAIL_X - 16, HEAD_Y + 48 (a title row above)
UI.POP_W = 492 + 32 + 4 + 16              -- DETAIL_W, margins, the scroll bar
UI.POP_H = 48 + 472 + 16                  -- the title, HEAD_Y .. the old column's bottom, a margin
UI.DETAIL_HEADINGS = { "職工", "數量", "在線", "時效", "條件" } -- GF-009-14 B: 來源 → 交易條件 (自動 rows say 自動)
UI.NOTE_ICON = "Interface\\Buttons\\UI-GuildButton-PublicNote-Up" -- shown only when there is a note
UI.NOTE_ICON_SIZE = 14
-- GF-UI-M (owner: 「看板物品的備註應該要可以完整顯示清楚」): a person row's
-- note is written out in full on its own line(s) under the row, after the
-- note icon (the icon now sits in front of the text it stands for); a row
-- without a note keeps its 40 px. The rows stack by their own height from
-- DETAIL_TOP down to DETAIL_BOTTOM; what does not fit is reached with the
-- mouse wheel (the same pooled rows, refilled). 條件 may take two lines.
UI.MAIN_H, UI.ROW_GAP = 40, 4
UI.NOTE_X = 4 + UI.NOTE_ICON_SIZE + 4
UI.NOTE_W = UI.DETAIL_W - UI.NOTE_X - 4
UI.NOTE_LINE_H = 20 -- GF-009-17: offline estimate only (the client measures); a line of the label font and its gap
UI.NOTE_PREFIX = "備註："
UI.MORE_TEXT = "還有 %d 位，用滑鼠滾輪往下看"
UI.MORE_H = 22
UI.DETAIL_BOTTOM = UI.TOP - UI.ROWS * UI.ROW_H -- the left list's bottom
-- GF-UI-K (owner: 刊登 stood alone mid-page): 刊登 at the list's left edge on
-- every tab, over the filter row.
UI.POST_X = 22
-- GF-012-C (owner 2026-11-28): 臨時黑箱's stock on 調貨看板 too, marked 黑箱
-- (the game's box icon and the word, in its own colour). Only BankStock.rows()
-- is used (valid custodians in the roster, the epoch rule): nothing is read here.
UI.STOCK_TEXT = "黑箱"
UI.STOCK_NAME = "臨時黑箱"
UI.STOCK_OWN_NAME = "我保管的臨時黑箱" -- GF-009-16: my own custody is listed too (聯絡 grey)
UI.MY_NAME = "我" -- GF-009-16: my own 徵求／供應／缺／多 in the detail (聯絡 grey)
UI.VAULT_NAME, UI.VAULT_SELF = "公會倉庫", "自取" -- GF-045-A: the game's guild bank
UI.STOCK_ICON = "Interface\\Icons\\INV_Box_01"
UI.STOCK_COLOR = { 0.78, 0.55, 1 }
function UI.stockTag(text) return "|T" .. UI.STOCK_ICON .. ":16:16|t " .. (text or UI.STOCK_TEXT) end
UI.EXPAND_CLOSED = "Interface\\Buttons\\UI-PlusButton-Up"
UI.EXPAND_OPEN = "Interface\\Buttons\\UI-MinusButton-Up"

-- GF-009-16 (owner 0.16.19: 「調貨看板請再確認每個看板的用途與必要性／如果是比較像
-- 篩選器的功能，請用篩選器做」): 我缺的, 我可能有多的 and 調貨看板 were three
-- looks at the same records (Supply.entries + 臨時黑箱); they are one list
-- now, 調貨看板, with a filter row (as 冒險業務's): 搜尋, 種類 (徵求／供應／
-- 黑箱), 範圍 (我缺的／我可能有多的／和我有關的) and 收集組. 我的刊登 stays a
-- tab: its rows are my listings (ended ones too) with 修改／續期／結束／刪除.
UI.TABS = {
    { key = "guild", text = "調貨看板" }, -- GF-UI-H: owner named it (was 公會供需); the key stays
    { key = "mine", text = "我的刊登" },
}
UI.EMPTY = {
    guild = "目前沒有任何徵求、供應或臨時黑箱物品",
    mine = "還沒有刊登",
}
UI.EMPTY_FILTERED = "目前的篩選沒有符合的物品" -- GF-067-A (was 沒有符合的項目，換個篩選試試): and 清除篩選 under it
UI.EMPTY_CLEAR = "清除篩選"
UI.SEARCH_DELAY = 0.15
UI.SEARCH_W, UI.KIND_W, UI.SCOPE_W, UI.GROUP_W = 150, 96, 130, 170
UI.FILTER_X = { searchLabel = 22, search = 66, kindLabel = 232, kind = 276, scopeLabel = 388, scope = 432,
    groupLabel = 578, group = 634 }
UI.GROUP_X = UI.FILTER_X.groupLabel -- (old name) 收集組's label
-- GF-FIX-I (owner 2026-12-07): 類別 after 收集組 on 調貨看板; on 我的刊登
-- (no 範圍, no 收集組) it takes 範圍's place.
UI.CLASS_W = 130
UI.FILTER_X.classLabel, UI.FILTER_X.class = 822, 866
UI.FILTER_X.mineClassLabel, UI.FILTER_X.mineClass = UI.FILTER_X.scopeLabel, UI.FILTER_X.scope
UI.OTHER_CLASS = -1 -- items whose class is not known (yet): 其他
-- GF-040-A (owner 2026-12-12: 「物品屬性沒有可選與篩選」): 部位 and 屬性 on the
-- tab row (BAR_Y), after the two tabs and before 自動集料 (the filter row is
-- full to 類別 at 996). Both tabs. Choices and the item check are 工匠配方's
-- (Recipes.ATTR_MENU, Recipes.itemFitsAll). Something not worn (材料, 藥水)
-- has no 部位 and no 屬性: hidden while either is chosen; 全部 shows it again.
UI.ATTR_W = 100
UI.ATTR_X = { slotLabel = 250, slot = 294, statLabel = 410, stat = 454 } -- the stat choice ends at 554
UI.ATTR_ROOM = 16 -- at least this much between the stat choice and 自動集料 (SWITCH_X.name)
UI.UNKNOWN_AGAIN = 2 -- seconds: a list with a class not loaded yet is built again after this
-- GF-063-B: 種類 says what is wanted or had (全部／徵求／有貨); where the
-- goods are is 存放地點's (UI.PLACE_ITEMS), so the two never say the same.
-- 我的刊登's 有貨 reads 供應 (my 供應 listings). setKind still takes the old
-- "offer" / "stock" (= 有貨 + 會友手上 / 臨時黑箱).
UI.KIND_ITEMS = {
    guild = { { value = "all", text = "全部" }, { value = "need", text = "徵求" }, { value = "have", text = "有貨" } },
    mine = { { value = "all", text = "全部" }, { value = "need", text = "徵求" }, { value = "have", text = "供應" } },
}
UI.KIND_TIP = "徵求＝有人在找；有貨＝會友手上、臨時黑箱或公會倉庫有（放在哪裡用「存放地點」選）；我的刊登：徵求或供應"
UI.SCOPE_ITEMS = { { value = "all", text = "全部" }, { value = "need", text = "我缺的" }, { value = "offer", text = "我可能有多的" },
    { value = "match", text = "和我有關的" } }
UI.SCOPE_TIP = "我缺的／我可能有多的：自動集料算出的或我自己刊登的；和我有關的：我缺而有人供應或臨時黑箱有、我多而有人徵求"
-- GF-063-B (owner 0.16.74: 公會倉庫 was the last 保管人 choice, after 種類＝黑箱;
-- he could not find it): 存放地點, always there on 調貨看板 (the 刊登 row, right
-- half, under 個人設定): 全部／臨時黑箱／公會倉庫／會友手上. A place other than
-- 全部 sets 種類 to 有貨 (a place is where goods are); 種類 全部 or 徵求 sets
-- it back to 全部. 我的刊登 has none (my listings are all mine).
UI.MEMBER_NAME = "會友手上"
UI.PLACE_ITEMS = { { value = "all", text = "全部" }, { value = "stock", text = "臨時黑箱" },
    { value = "vault", text = "公會倉庫" }, { value = "member", text = UI.MEMBER_NAME } }
UI.PLACE_TIP = "東西放在哪裡：臨時黑箱＝保管人身上；公會倉庫＝遊戲的公會倉庫，自己去領；會友手上＝會友有多的或刊登供應。選了地點，種類會變成有貨"
UI.PLACE_W = 110
UI.PLACE_X = { label = 586, drop = 664, holderLabel = 790, holder = 852 } -- on UI.TOOL_Y; 保管人 ends at 982
-- GF-063-A (D-038: 存貨只在調貨看板看與申領): 保管人 (全部保管人／只看在線的／
-- each custodian), what 臨時黑箱's own stock list had. GF-063-B: right of
-- 存放地點, only while it is 臨時黑箱; 公會倉庫 is a place of its own now.
UI.HOLDER_W = 130
UI.FILTER_X.holderLabel, UI.FILTER_X.holder = UI.PLACE_X.holderLabel, UI.PLACE_X.holder
UI.HOLDER_ALL, UI.HOLDER_ONLINE = "全部保管人", "只看在線的"
UI.HOLDER_TIP = "存放地點選臨時黑箱時：只看某一位保管人身上的，或只看在線的保管人"
-- GF-026-A3: the theme's 黑箱 name in the page's fixed words.
ns.Themes.register(UI.HEADINGS); ns.Themes.register(UI.HEADINGS_WIDE); ns.Themes.register(UI.EMPTY)
ns.Themes.register(UI.KIND_ITEMS); ns.Themes.register(UI.PLACE_ITEMS)
ns.Themes.register(UI, { "STOCK_TEXT", "STOCK_NAME", "STOCK_OWN_NAME", "KIND_TIP", "SCOPE_TIP", "HOLDER_TIP", "PLACE_TIP" })
-- state.filter: the page's filters; search is lower case, trimmed.
UI.FILTER_OFF = { search = "", kind = "all", scope = "all", holder = "all", place = "all" }
UI.filterStats = { built = 0, hits = 0, base = 0 }

local panel, tabs, statePanel, postButton, header, detailHeader
local groupLabel, groupButton
local classLabel, classButton
local rows, detailRows = {}, {}
local detail = {}
local state = { tab = "guild", offset = 0, selected = nil, items = {}, base = {}, group = nil,
    filter = { search = "", kind = "all", scope = "all", holder = "all", place = "all" } }
UI.state = state

-- f.tip under the mouse (check boxes, buttons, edit boxes of this page).
local function withTip(f)
    if not f or not f.HookScript then return f end
    f:HookScript("OnEnter", function(self)
        if self.tip and GameTooltip then
            self.gfSupplyTip = true -- GF-009-13: hidden with its window (UI.hideTip)
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
        end
    end)
    f:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return f
end
UI.withTip = withTip

---------------------------------------------------------------------------
-- Texts (pure, tested offline)
---------------------------------------------------------------------------

local function sourceText(e)
    if e.auto and e.manual then return "自動＋手動" end
    if e.manual then return "手動" end
    return "自動"
end
UI.sourceText = sourceText

-- The quantity next to an item: 「缺 1」「可能多 2」「徵求 3」「供應 1」.
function UI.qtyText(kind, it)
    if kind == "need" then return "缺 " .. it.qty end
    if kind == "offer" then
        if it.mine and it.mine.manual and not it.mine.auto then return "供應 " .. it.qty end
        return "可能多 " .. it.qty
    end
    if kind == "guild" then
        local parts = {}
        if #it.needs > 0 then parts[#parts + 1] = "徵求 " .. #it.needs .. " 位" end
        if #it.offers > 0 then parts[#parts + 1] = "供應 " .. #it.offers .. " 位" end
        return table.concat(parts, "　")
    end
    return ""
end

-- The right side of a row: who matches.
function UI.matchText(kind, it)
    local n = #it.others
    if kind == "need" then return n > 0 and ("可能提供 " .. n .. " 位") or "暫無提供者" end
    if kind == "offer" then return n > 0 and ("需要的 " .. n .. " 位") or "暫無需要者" end
    if kind == "guild" then return it.onlineCount > 0 and ("在線 " .. it.onlineCount .. " 位") or "都不在線" end
    return ""
end

-- The short cells under the column header (GF-UI-F): 「2 位」「暫無」.
function UI.matchShort(kind, it)
    if kind == "guild" then return it.onlineCount > 0 and (it.onlineCount .. " 位") or "離線" end
    local n = #it.others
    return n > 0 and (n .. " 位") or "暫無"
end
function UI.qtyShort(kind, it)
    if kind == "guild" then
        if it.stock and #it.needs == 0 and #it.offers == 0 then return UI.STOCK_TEXT end -- GF-012-C
        return #it.needs .. "／" .. #it.offers
    end
    return UI.qtyText(kind, it)
end
-- 時效 of a row: the best match's, else my own entry's.
function UI.freshShort(it)
    local e = it.others and it.others[1] or it.mine
    return e and (Supply.FRESH_TEXT[e.fresh or "unknown"] or "未知") or ""
end

-- One person line in the detail list.
-- GF-009-14 B: the manual listing behind a person row (the largest one).
function UI.manualOf(e) return e and e.manual or nil end
-- Its tooltip lines: terms, the full note, the source.
function UI.listingTipLines(e, withName)
    local m = UI.manualOf(e)
    local out = {}
    local who = withName and e.member and (ns.shortName(e.member.name) .. "：") or ""
    if m then
        out[#out + 1] = who .. L.DIRECTION_TEXT[e.direction] .. " " .. (m.quantity or e.qty) .. "｜交易條件："
            .. L.termsText(m.terms, m.price)
        if m.note and m.note ~= "" then out[#out + 1] = (withName and "　" or "") .. "備註：" .. m.note end
    end
    if e.auto and not withName then out[#out + 1] = "來源：" .. sourceText(e) end
    if e.xg then out[#out + 1] = (withName and "　" or "") .. "來源：" .. (e.xg.label or "") end -- GF-035-C
    return out
end
function UI.condText(e)
    if e.vault then return "" end -- GF-045-A: the name says it
    if e.stock then return UI.stockTag() end -- GF-012-C
    local m = UI.manualOf(e)
    if not m then return "自動" end
    return L.termsText(m.terms, m.price, true)
end

function UI.personText(e)
    if e.stock then
        -- GF-012-C: one 黑箱 line per item: how many in all, how many custodians online.
        local on = 0
        for _, p in ipairs(e.stock.places) do if ns.BankStock.isOnline(p.h) then on = on + 1 end end
        if e.own then on = 1 end -- GF-009-16: my own custody (I am here)
        if e.vault then return UI.VAULT_NAME, "共 " .. e.qty, UI.VAULT_SELF, Supply.FRESH_TEXT[e.fresh or "unknown"] or "未知" end -- GF-045-A
        return e.own and UI.STOCK_OWN_NAME or UI.STOCK_NAME, "共 " .. e.qty, on > 0 and (on .. " 位") or "離線", -- GF-009-17: 「在線 2」 was cut in its 44 px cell
            Supply.FRESH_TEXT[e.fresh or "unknown"] or "未知"
    end
    local name = e.own and UI.MY_NAME or (e.member and ns.shortName(e.member.name) or "未知")
    -- GF-UI-H: automatic candidates read 可能提供 (manual ones 徵求／供應, below).
    local what = e.direction == "need" and ("缺 " .. e.qty) or ("可能提供 " .. e.qty)
    if e.manual and not e.auto then what = (e.direction == "need" and "徵求 " or "供應 ") .. e.qty end
    local on = (e.own or (e.member and e.member.online)) and "在線" or "離線"
    return name, what, on, Supply.FRESH_TEXT[e.fresh or "unknown"] or "未知"
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function setItemIcon(tex, itemID)
    local icon = itemID and Supply.itemIcon(itemID)
    local okSet = icon and ns.Icons.set(tex, icon)
    if not okSet then ns.Icons.set(tex, UI.PLACEHOLDER) end
    if tex.SetTexCoord then tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    tex:Show()
    return okSet and true or false
end
UI.setItemIcon = setItemIcon

local function itemTooltip(owner, itemID, extra)
    if not GameTooltip then return end
    owner.gfSupplyTip = true
    ns.Widgets.rowTip(owner) -- GF-UI-P: next to the mouse, beside the row
    local shown = false
    if itemID and type(GameTooltip.SetItemByID) == "function" then shown = pcall(GameTooltip.SetItemByID, GameTooltip, itemID) end
    if not shown then GameTooltip:AddLine((Supply.itemLabel(itemID))) end
    for _, line in ipairs(extra or {}) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end

-- Move a row's (or the header's) cells for list width w: 物品 grows, the
-- other columns keep their width and move right. cells[1] is 物品, then one
-- per column of the tab (UI.COLS[tab]); cells past the tab's columns are
-- emptied by the caller. tab defaults to the page's.
function UI.colsOf(tab, w)
    tab = tab or state.tab
    if (w or UI.listWidth()) >= UI.LIST_W_WIDE then return UI.COLS_WIDE[tab] or UI.COLS_WIDE.guild end
    return UI.COLS[tab] or UI.COLS.guild
end
function UI.placeCells(owner, cells, w, dy, tab)
    dy = dy or 0
    local spec = UI.colsOf(tab, w)
    local d = w - (spec.baseW or UI.LIST_W)
    for i, fs in ipairs(cells) do
        local x, cw
        if i == 1 then
            x = fs.gfHeadX or spec.name.x
            cw = (fs.gfHeadX and (spec.name.x + spec.name.w - fs.gfHeadX) or spec.name.w) + d
        else
            local c = spec[i - 1] or spec[#spec]
            x, cw = c.x + d, c.w
            local align = c.right and "RIGHT" or "LEFT"
            if fs.gfAlign ~= align then fs:SetJustifyH(align); fs.gfAlign = align end
        end
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", owner, "LEFT", x, dy)
        fs:SetWidth(cw)
    end
end
-- GF-009-15: a row with r.whereText set has two lines: the cells move up
-- and 「行囊 3｜銀行 5（11-27 14:05）」 runs under them (full width; the
-- tooltip has the whole list).
UI.WHERE_DY = 8
function UI.placeRow(r, w)
    r:SetWidth(w)
    local two = r.gfTwoLine == true
    UI.placeCells(r, r.cells, w, two and UI.WHERE_DY or 0)
    if r.where then
        r.where:ClearAllPoints()
        r.where:SetPoint("LEFT", r, "LEFT", UI.COL.name.x, -UI.WHERE_DY - 2)
        r.where:SetWidth(w - UI.COL.name.x - 8)
    end
end

local function newRow(i)
    local r = CreateFrame("Button", nil, panel)
    r:SetSize(UI.LIST_W, UI.ROW_H - 4)
    r:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.LIST_X, UI.TOP - (i - 1) * UI.ROW_H)
    r.bg = Th.fill(r, Th.C.fill, "BACKGROUND")
    r.sel = W.rowSelect(r)
    local C = UI.COL
    -- GF-UI-F: the game's + / - in front of a row that opens a detail.
    r.expand = r:CreateTexture(nil, "ARTWORK")
    r.expand:SetSize(UI.EXPAND, UI.EXPAND)
    r.expand:SetPoint("LEFT", r, "LEFT", C.expand.x, 0)
    r.expand:Hide()
    r.noteIcon = r:CreateTexture(nil, "OVERLAY") -- GF-009-14 B: only when there is a note
    r.noteIcon:SetSize(UI.NOTE_ICON_SIZE, UI.NOTE_ICON_SIZE)
    r.noteIcon:SetTexture(UI.NOTE_ICON)
    r.noteIcon:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(UI.ICON, UI.ICON)
    r.icon:SetPoint("LEFT", r, "LEFT", C.icon.x, 0)
    local function cell(font)
        local fs = r:CreateFontString(nil, "ARTWORK", font)
        fs:SetJustifyH("LEFT")
        fs.gfAlign = "LEFT"
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end
    -- GF-009-16: 物品 and up to UI.CELLS columns (placed per tab by UI.placeCells).
    r.cells = { cell(ns.LABEL_FONT) }
    for k = 1, UI.CELLS do r.cells[k + 1] = cell(k == 1 and ns.FIELD_FONT or ns.LABEL_FONT) end
    r.name = r.cells[1]
    r.where = r:CreateFontString(nil, "ARTWORK", ns.DISABLED_FONT) -- GF-009-15
    r.where:SetJustifyH("LEFT")
    if r.where.SetWordWrap then r.where:SetWordWrap(false) end
    r.where:Hide()
    UI.placeRow(r, UI.listWidth())
    r:SetScript("OnClick", function(self) UI.openDetail(self) end) -- GF-UI-V: the detail window next to it
    r:SetScript("OnEnter", function(self)
        -- GF-UI-V2: the row whose 細項 is open shows no tooltip (it lay over the
        -- window); its item is on the window's icon instead.
        if UI.detailOpenFor(self.index) then return end
        if self.itemID then itemTooltip(self, self.itemID, self.tipLines) end
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if r.EnableMouseWheel then r:EnableMouseWheel(true) end
    r:SetScript("OnMouseWheel", function(_, delta) UI.scroll(delta) end)
    rows[i] = r
    return r
end
function UI.rows() return rows end

-- GF-009-10: 「教：亞麻斗篷｜裁縫」 for a recipe item whose recipe is known by
-- its ID (RecipeLink), else nil (nothing guessed).
function UI.teachText(itemID)
    local RL = ns.RecipeLink
    return RL and RL.teachText(itemID) or nil
end

---------------------------------------------------------------------------
-- GF-009-16: 調貨看板 (one list: everybody's 徵求／供應, mine included, and
-- 臨時黑箱, my own custody included) and its filters.
---------------------------------------------------------------------------

-- 「我缺 3」「我徵求 1」「我可能多 2」「我供應 1」 (my own part of an item).
function UI.mineText(it)
    local parts = {}
    local n, o = it.mineNeed, it.mineOffer
    if n then parts[#parts + 1] = ((n.manual and not n.auto) and "我徵求 " or "我缺 ") .. n.qty end
    if o then parts[#parts + 1] = ((o.manual and not o.auto) and "我供應 " or "我可能多 ") .. o.qty end
    return table.concat(parts, "｜")
end
-- How many people ask / offer (me included), and the 黑箱 pieces (my custody included).
function UI.needCount(it) return #it.needs + (it.mineNeed and 1 or 0) end
function UI.offerCount(it) return #it.offers + (it.mineOffer and 1 or 0) end
function UI.stockQty(it) return (it.stock and it.stock.qty or 0) + (it.stockOwn and it.stockOwn.qty or 0) + UI.vaultQty(it) end
function UI.vaultQty(it) return it.vault and it.vault.qty or 0 end -- GF-045-A: 公會倉庫's part of it
-- The cells of a 調貨看板 row: 徵求, 供應, 黑箱, 在線, 時效 (empty = none).
-- GF-UI-V: then 可申領 (黑箱), 在線, 時效, 刊登人, 交易條件.
-- GF-063-B: 徵求 (people), 會友手上 (people), 臨時黑箱 (custodians' pieces),
-- 公會倉庫 (pieces), 可申領, 在線, 時效, 刊登人, 交易條件.
function UI.boardCells(it)
    local n, o, vq = UI.needCount(it), UI.offerCount(it), UI.vaultQty(it)
    local k = UI.stockQty(it) - vq
    local on = ""
    if #it.others > 0 then on = it.onlineCount > 0 and (it.onlineCount .. " 位") or "離線" end
    if it.vault and #it.others == 1 then on = UI.VAULT_SELF end -- GF-045-A: nobody to ask
    local avail = k > 0 and UI.stockAvail(it) or nil
    return { n > 0 and (n .. " 位") or "", o > 0 and (o .. " 位") or "", k > 0 and (k .. " 個") or "",
        vq > 0 and (vq .. " 個") or "", avail and (avail .. " 個") or "", on, UI.freshShort(it), UI.whoText(it),
        UI.termsSummary(it) }
end
UI.BOARD_CELL_COLORS = { UI.NEED_COLOR, UI.OFFER_COLOR, UI.STOCK_COLOR, UI.STOCK_COLOR, UI.STOCK_COLOR }
-- GF-012-D: what of an item's 黑箱 may be asked for now (shared - reserved); nil without BankRequests.
function UI.stockAvail(it)
    if not ns.BankRequests then return nil end
    local avail = 0
    for _, key in ipairs({ "stock", "stockOwn" }) do
        local e = it[key]
        if e then avail = avail + (tonumber(ns.BankRequests.itemAvailable(e.stock)) or 0) end
    end
    return avail
end
-- The people of an item for 刊登人 / 交易條件 (the 黑箱 has its own columns).
local function listers(it)
    local list = {}
    for _, e in ipairs(it.others or {}) do if not e.stock then list[#list + 1] = e end end
    for _, key in ipairs({ "mineNeed", "mineOffer" }) do if it[key] then list[#list + 1] = it[key] end end
    return list
end
-- GF-UI-V 刊登人: 「甲 徵求 3、我 供應 1 等 4 位」.
function UI.whoText(it)
    local list = listers(it)
    local parts = {}
    for i = 1, math.min(#list, UI.WHO_MAX) do
        local name, what = UI.personText(list[i])
        parts[#parts + 1] = name .. " " .. what
    end
    local text = table.concat(parts, "、")
    if #list > UI.WHO_MAX then text = text .. " 等 " .. #list .. " 位" end
    return text
end
-- GF-UI-V 交易條件: the one all manual listings share, 「多種（點列看）」, or 「」 (自動 only).
function UI.termsSummary(it)
    local seen, first, n = {}, nil, 0
    for _, e in ipairs(listers(it)) do
        local m = UI.manualOf(e)
        if m then
            local t = L.termsText(m.terms, m.price, true)
            if not seen[t] then seen[t] = true; n = n + 1; first = first or t end
        end
    end
    if n == 0 then return "" end
    return n == 1 and first or UI.TERMS_MANY
end
-- The detail's line under the item name: 「徵求 2 位｜供應 1 位｜黑箱 12 個｜在線 1 位」.
function UI.boardSub(it)
    local parts = {}
    local n, o, k = UI.needCount(it), UI.offerCount(it), UI.stockQty(it)
    if n > 0 then parts[#parts + 1] = "徵求 " .. n .. " 位" end
    if o > 0 then parts[#parts + 1] = "供應 " .. o .. " 位" end
    local vq = UI.vaultQty(it) -- GF-045-A
    if k > vq then parts[#parts + 1] = ns.Themes.tr("臨時黑箱") .. " " .. (k - vq) .. " 個" end
    if vq > 0 then parts[#parts + 1] = UI.VAULT_NAME .. " " .. vq .. " 個" end
    if vq > 0 and #it.others == 1 then return table.concat(parts, "｜") end
    if #it.others > 0 then parts[#parts + 1] = it.onlineCount > 0 and ("在線 " .. it.onlineCount .. " 位") or "都不在線" end
    return table.concat(parts, "｜")
end

-- 調貨看板's rows (no filter): { itemID, item, cells, tip, hasNote, where,
-- mineText, teach, stockLine }.
function UI.boardRows()
    UI.filterStats.base = UI.filterStats.base + 1
    local out = {}
    for _, it in ipairs(Supply.view("board", UI.guildEntries())) do
        local tip = {}
        local mine = it.mineNeed or it.mineOffer
        if mine then tip[#tip + 1] = "來源：" .. sourceText(mine) end
        -- GF-009-15: where my own items are (自動集料 on; never sent).
        local mineAuto = mine and ((it.mineNeed and it.mineNeed.auto) or (it.mineOffer and it.mineOffer.auto)) and Supply.autoOn()
        local where = mineAuto and Supply.whereShort(it.itemID) or nil
        if where == "" then where = nil end
        if mineAuto then
            tip[#tip + 1] = "我的存放位置："
            for _, line in ipairs(Supply.whereLines(it.itemID)) do tip[#tip + 1] = "　" .. line end
        end
        -- GF-009-14 B: every viewable manual listing: terms and the full note.
        local hasNote = false
        for _, e in ipairs(it.others) do
            if UI.manualOf(e) then
                for _, line in ipairs(UI.listingTipLines(e, true)) do tip[#tip + 1] = line end
                if (UI.manualOf(e).note or "") ~= "" then hasNote = true end
            end
        end
        local teach = UI.teachText(it.itemID) -- GF-009-10
        if teach then table.insert(tip, 1, teach) end
        -- GF-012-C: the 黑箱 mark (the row's second line when nothing of mine is
        -- there), and who holds it in the tooltip. GF-009-16: my custody counts.
        local stockLine
        local vq = UI.vaultQty(it) -- GF-045-A
        local k = UI.stockQty(it) - vq
        if vq > 0 then
            stockLine = UI.stockTag(UI.VAULT_NAME .. " " .. vq .. " 個（自己去領）")
            for _, line in ipairs(ns.BankUI.tipLines(it.vault.stock)) do tip[#tip + 1] = line end
        end
        if k > 0 then
            local holders, mineToo = 0, it.stockOwn ~= nil
            if it.stock then holders = #it.stock.stock.places end
            if mineToo then holders = holders + 1 end
            local avail = UI.stockAvail(it) or 0
            stockLine = UI.stockTag(UI.STOCK_NAME .. " " .. k .. " 個（" .. holders .. " 位保管人" .. (mineToo and "，含我" or "") .. "）"
                -- GF-012-D: what may be asked for now (shared − reserved).
                .. (ns.BankRequests and ("，可申領 " .. avail) or "")
                .. (vq > 0 and ("｜" .. UI.VAULT_NAME .. " " .. vq .. " 個") or ""))
            tip[#tip + 1] = UI.STOCK_NAME .. "："
            for _, key in ipairs({ "stock", "stockOwn" }) do
                local e = it[key]
                if e then for _, line in ipairs(ns.BankUI.tipLines(e.stock)) do tip[#tip + 1] = "　" .. line end end
            end
        end
        local mt = UI.mineText(it)
        out[#out + 1] = { itemID = it.itemID, item = it, cells = UI.boardCells(it), cellColors = UI.BOARD_CELL_COLORS,
            fresh = UI.freshShort(it), tip = tip, hasNote = hasNote, where = where,
            mineText = mt ~= "" and mt or nil, teach = teach, stockLine = stockLine }
    end
    return out
end

-- The rows of a tab before the filters: 我的刊登 (my listings, ended ones too)
-- or 調貨看板 (UI.boardRows).
function UI.baseFor(tab)
    if tab ~= "mine" then return UI.boardRows() end
    local out = {}
    -- GF-UI-K: live listings first, ended ones after (each group keeps L.own()'s order).
    local own, live, ended = L.own(), {}, {}
    for _, l in ipairs(own) do
        if l.status == "active" then live[#live + 1] = l else ended[#ended + 1] = l end
    end
    for _, l in ipairs(ended) do live[#live + 1] = l end
    for _, l in ipairs(live) do
        local left = (l.expiresAt or 0) - ns.Share.serverNow()
        local days = left > 0 and math.max(1, math.ceil(left / 86400)) or 0
        local q = L.DIRECTION_TEXT[l.direction] .. " " .. l.quantity
        local st = L.STATUS_TEXT[l.status] or ""
        local tip = { L.categoryText(l.category), "交易條件：" .. L.termsText(l.terms, l.price) }
        if (l.note or "") ~= "" then tip[#tip + 1] = "備註：" .. l.note end
        if L.xgOn and L.xgOn() then tip[#tip + 1] = "範圍：" .. L.SCOPE_TEXT[L.scopeOf(l)] end -- GF-035-C
        local teach = UI.teachText(l.itemID) -- GF-009-10
        if teach then table.insert(tip, 1, teach) end
        local fresh = l.status == "active" and ("剩 " .. days .. " 天") or ""
        out[#out + 1] = { itemID = l.itemID, listing = l, qty = q, qtyShort = q, match = st, matchShort = st,
            -- GF-UI-V: 交易條件 and 備註 on the row too.
            fresh = fresh, cells = { q, st, fresh, L.termsText(l.terms, l.price, true), l.note or "" }, ended = l.status ~= "active",
            tip = tip, hasNote = (l.note or "") ~= "", teach = teach }
    end
    return out
end

-- The words a row is searched in: the item's name and the people's names
-- (lower case, kept on the row until the rows are built again).
local function plainLower(t)
    t = tostring(t or ""):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return string.lower(t)
end
UI.plainLower = plainLower
function UI.hayOf(d)
    if d.hay then return d.hay end
    local words = { Supply.itemName(d.itemID) or "" }
    for _, e in ipairs(d.item and d.item.others or {}) do
        if e.member and e.member.name then words[#words + 1] = ns.shortName(e.member.name) end
        if e.stock then for _, p in ipairs(e.stock.places or {}) do words[#words + 1] = p.h.name or "" end end
    end
    -- An item whose name is not loaded yet is looked at again next time.
    local h = plainLower(table.concat(words, " "))
    if words[1] ~= "" then d.hay = h end
    return h
end

-- Does an entry (a person line) pass 種類? need / offer / stock (all = yes).
-- GF-063-B: have = offer or stock; and 存放地點 (place): stock = a custodian
-- line, vault = 公會倉庫's, member = a 供應 (both kept; all / nil = yes).
function UI.kindPass(e, kind, place)
    if place == "stock" then return e.direction == "stock" and not e.vault end
    if place == "vault" then return e.vault == true end
    if place == "member" then return e.direction == "offer" end
    if not kind or kind == "all" then return true end
    if kind == "have" then return e.direction == "offer" or e.direction == "stock" end
    return e.direction == kind
end
-- Does a row pass the filters f = { search, kind, scope, group } on tab?
local unknownSeen = false -- a row's class not loaded yet (UI.filteredItems builds again later)
function UI.rowPass(d, f, tab, rule)
    if f.slot or f.stat then -- GF-040-A
        local R = ns.Recipes
        local fit = R.itemFitsAll(d.itemID, R.attrConcepts(f.slot, f.stat))
        if fit == nil then unknownSeen = true end
        if not fit then return false end
    end
    if f.classes then
        local c, unknown = UI.classOf(d.itemID)
        if unknown then unknownSeen = true end
        if not f.classes[c] then return false end
    end
    if tab == "mine" then
        local l = d.listing
        local want = f.kind == "have" and "offer" or f.kind -- GF-063-B: 有貨 reads 供應 here
        if want ~= "all" and (not l or l.direction ~= want) then return false end
    else
        local it = d.item
        if rule and not (rule.items and rule.items[d.itemID]) then return false end
        local k = f.kind
        if k == "need" and UI.needCount(it) == 0 then return false end
        if k == "offer" and UI.offerCount(it) == 0 then return false end
        if k == "stock" and UI.stockQty(it) == 0 then return false end
        if k == "have" and UI.offerCount(it) == 0 and UI.stockQty(it) == 0 then return false end -- GF-063-B
        local pl = f.place
        if pl == "member" and UI.offerCount(it) == 0 then return false end
        if pl == "stock" and UI.stockQty(it) - UI.vaultQty(it) <= 0 then return false end
        if pl == "vault" and UI.vaultQty(it) == 0 then return false end
        local s = f.scope
        if s == "need" and not it.mineNeed then return false end
        if s == "offer" and not it.mineOffer then return false end
        if s == "match" and not ((it.mineNeed and (#it.offers > 0 or it.stock ~= nil or it.vault ~= nil)) or (it.mineOffer and #it.needs > 0)) then
            return false
        end
    end
    if f.search ~= "" then
        local h = d.listing and plainLower(Supply.itemName(d.itemID) or "") or UI.hayOf(d)
        if not h:find(f.search, 1, true) then return false end
    end
    return true
end
-- The rows that pass f (a new list; base untouched).
function UI.filterRows(base, f, tab, rule)
    f = f or UI.FILTER_OFF
    local out = {}
    for _, d in ipairs(base) do if UI.rowPass(d, f, tab, rule) then out[#out + 1] = d end end
    return out
end
function UI.filtersOn()
    local f = state.filter
    return f.search ~= "" or f.kind ~= "all" or f.classes ~= nil or f.slot ~= nil or f.stat ~= nil
        or (state.tab ~= "mine" and (f.scope ~= "all" or state.group ~= nil or (f.place or "all") ~= "all"))
end
-- The filtered rows of the page, kept until the rows or a filter change.
local filtered = {}
function UI.filteredItems()
    local f = state.filter
    local rule = state.tab ~= "mine" and UI.groupRule() or nil
    local key = table.concat({ state.tab, f.search, f.kind, state.tab == "mine" and "all" or f.scope,
        state.tab == "mine" and "all" or (f.place or "all"), tostring(rule and rule.collectionID),
        UI.classKey(f.classes), f.slot or "*", f.stat or "*" }, "\2")
    if filtered.base == state.base and filtered.key == key
        and (not filtered.at or ns.now() - filtered.at < UI.UNKNOWN_AGAIN) then
        UI.filterStats.hits = UI.filterStats.hits + 1
        return filtered.out
    end
    UI.filterStats.built = UI.filterStats.built + 1
    unknownSeen = false
    local out = UI.filtersOn() and UI.filterRows(state.base, f, state.tab, rule) or state.base
    filtered.base, filtered.key, filtered.out = state.base, key, out
    filtered.at = unknownSeen and ns.now() or nil
    return out
end

-- GF-040-A: an item 部位／屬性 waited for arrived: filter again (at most every 0.5 s).
UI.ATTR_REDRAW = 0.5
function UI.attrItemArrived()
    local f = state.filter
    if not (f.slot or f.stat) or not filtered.at then return false end
    ns.coalesce("supply-attr", UI.ATTR_REDRAW, function()
        filtered.base = nil
        if panel and panel:IsShown() then UI.applyFilters() end
    end)
    return true
end
if ns.Widgets and ns.Widgets.onItemAnswer then ns.Widgets.onItemAnswer(function() UI.attrItemArrived() end) end

-- The rows of a tab the way UI.setTab(kind) shows them (no filter but the
-- one the old tab stood for): "need" / "offer" are 調貨看板 with 範圍 set.
function UI.listFor(kind)
    if kind == "need" or kind == "offer" then
        return UI.filterRows(UI.baseFor("guild"), { search = "", kind = "all", scope = kind }, "guild")
    end
    return UI.baseFor(kind == "mine" and "mine" or "guild")
end

-- The people of a row for the detail, the 種類 filter applied: the others
-- (best first), then my own lines (聯絡 grey). Kept on the row per 種類.
function UI.peopleOf(d)
    local it = d and d.item
    if not it then return {} end
    local kind = state.tab ~= "mine" and state.filter.kind or "all"
    local place = state.tab ~= "mine" and state.filter.place or "all" -- GF-063-B
    local pk = kind .. "|" .. place
    d.people = d.people or {}
    if d.people[pk] then return d.people[pk] end
    local out = {}
    for _, e in ipairs(it.others) do if UI.kindPass(e, kind, place) then out[#out + 1] = e end end
    for _, key in ipairs({ "mineNeed", "mineOffer", "stockOwn" }) do
        local e = it[key]
        if e and UI.kindPass(e, kind, place) then out[#out + 1] = e end
    end
    d.people[pk] = out
    return out
end

-- GF-012-C: 臨時黑箱's entries, one per item for the others' custody and
-- (GF-009-16) one for my own (own = true: 「我保管的黑箱」, 聯絡 grey). Only
-- BankStock.rows() is read: valid custodians in the roster, the epoch rule.
-- GF-063-A: the 保管人 choice in force (nil = every custodian): only while
-- 存放地點 is 臨時黑箱 on 調貨看板 (GF-063-B; was 種類＝黑箱).
function UI.holderFilter()
    local h = state.filter.holder
    if state.tab == "mine" or state.filter.place ~= "stock" or h == nil or h == "all" then return nil end
    return h
end
-- A place passes the 保管人 choice h: one custodian (his author id), 公會倉庫
-- (GuildStock.HOLDER_ID) or "online" (the rule of 臨時黑箱's 只看在線的保管人:
-- BankStock.isOnline; 公會倉庫 is nobody to meet, so it is not online).
function UI.placePasses(p, h)
    if not h then return true end
    if h == "online" then return ns.BankStock.isOnline(p.h) and not p.h.guild end
    return p.h.a == h
end
-- A stock row with only the places that pass h (the row itself when all do).
function UI.cutStockRow(r, h)
    if not h then return r end
    local places, total, vault = {}, 0, false
    for _, p in ipairs(r.places) do
        if UI.placePasses(p, h) then
            places[#places + 1] = p
            total = total + p.bags + p.bank
            if p.h.guild then vault = true end
        end
    end
    if #places == #r.places then return r end
    if #places == 0 then return nil end
    -- (the time of the custodians' part alone when 公會倉庫 was cut off)
    return ns.BankStock.rowNotes({ itemID = r.itemID, total = total, places = places,
        t = vault and r.t or (r.keepT or r.t), keepT = vault and r.keepT or nil, base = r })
end

function UI.stockEntries()
    local K = ns.BankStock
    local out = {}
    if not K then return out end
    local only = UI.holderFilter() -- GF-063-A
    for _, r0 in ipairs((K.rows())) do
      local r = UI.cutStockRow(r0, only)
      if r then
        local theirs, mine, qt, qm = {}, {}, 0, 0
        local people = #r.places
        for _, p in ipairs(r.places) do
            if p.h.guild then -- GF-045-A: 公會倉庫, a line of its own
                people = people - 1
                out[#out + 1] = { key = "vault|" .. r.itemID, a = "~vault", own = false, vault = true, itemID = r.itemID,
                    direction = "stock", qty = p.bank, t = p.t, fresh = Supply.freshness(p.t, math.huge),
                    stock = { itemID = r.itemID, total = p.bank, places = { p }, t = p.t } }
            elseif p.h.own then mine[#mine + 1] = p; qm = qm + p.bags + p.bank
            else theirs[#theirs + 1] = p; qt = qt + p.bags + p.bank end
        end
        local t = (people < #r.places and r.keepT or r.t) or 0
        local fresh = t > 0 and Supply.freshness(t, math.huge) or "unknown"
        if #theirs > 0 then
            -- GF-009-17: a cut row keeps only its own custodians' notes (as BankStock.filter).
            local row = #theirs == people and people == #r.places and r or K.rowNotes({ itemID = r.itemID, total = qt, places = theirs, t = t, base = r })
            local entry = K.contactEntry(row)
            out[#out + 1] = { key = "stock|" .. r.itemID, a = "~stock", member = entry and entry.member or nil, own = false,
                itemID = r.itemID, direction = "stock", qty = qt, t = t, fresh = fresh, stock = row }
        end
        if #mine > 0 then
            local row = #mine == people and people == #r.places and r or K.rowNotes({ itemID = r.itemID, total = qm, places = mine, t = t, base = r })
            out[#out + 1] = { key = "stock-own|" .. r.itemID, a = "~stock-own", member = mine[1].h.member, own = true,
                itemID = r.itemID, direction = "stock", qty = qm, t = t, fresh = fresh, stock = row }
        end
      end
    end
    return out
end
function UI.guildEntries()
    local list = Supply.entries()
    for _, e in ipairs(UI.stockEntries()) do list[#list + 1] = e end
    -- GF-035-C: listings from outside the guild (none while cross-guild is off).
    if L.xgEntries then for _, e in ipairs(L.xgEntries()) do list[#list + 1] = e end end
    return list
end

function UI.scroll(delta)
    local maxOffset = math.max(0, #state.items - UI.ROWS)
    state.offset = math.max(0, math.min(maxOffset, state.offset - (delta or 0)))
    UI.drawList()
end

function UI.drawList()
    if not panel then return end
    local list = state.items
    for i = 1, UI.ROWS do
        local data = list[state.offset + i]
        local r = rows[i]
        if data then
            r = r or newRow(i)
            r.index, r.itemID, r.tipLines = state.offset + i, data.itemID, data.tip
            setItemIcon(r.icon, data.itemID)
            local name = Supply.itemLabel(data.itemID)
            r.name:SetText(name)
            -- GF-009-16: the tab's columns (調貨看板: 徵求 gold, 供應 green, 黑箱 purple).
            local cells = data.cells or { data.qtyShort or data.qty, data.matchShort or data.match, data.fresh }
            if r.gfTab ~= state.tab then r.gfTab = state.tab; UI.placeRow(r, UI.listWidth()) end
            for k = 1, UI.CELLS do
                local fs = r.cells[k + 1]
                fs:SetText(cells[k] or "")
                local c = data.cellColors and data.cellColors[k] or ns.COLOR.white
                fs:SetTextColor(c[1], c[2], c[3])
            end
            -- GF-009-15: where my own items are, on a second line (GF-009-16: after
            -- 「我缺 3」). GF-012-C: else the 黑箱 mark. GF-009-10: else what a recipe teaches.
            local mineLine
            if data.mineText then mineLine = data.mineText .. (data.where and ("｜" .. data.where) or "")
            elseif data.where then mineLine = data.where end
            local second = mineLine or data.stockLine or data.teach
            local two = (second or "") ~= ""
            if two ~= (r.gfTwoLine == true) then r.gfTwoLine = two; UI.placeRow(r, UI.listWidth()) end
            r.where:SetText(two and second or "")
            -- GF-012-C: the 黑箱 line in its own colour (else the grey of the font).
            local wc = (second ~= nil and second == data.stockLine) and UI.STOCK_COLOR or ns.COLOR.disabled
            r.where:SetTextColor(wc[1], wc[2], wc[3])
            if two then r.where:Show() else r.where:Hide() end
            r.noteIcon:ClearAllPoints()
            r.noteIcon:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 4, -4)
            if data.hasNote then r.noteIcon:Show() else r.noteIcon:Hide() end
            r.sel.set(state.selected == state.offset + i)
            -- GF-UI-K (owner): no + / - in front: the detail on the right is the one way to open it.
            r.expandFile = nil
            r.expand:Hide()
            r.ended = data.ended == true
            if r.SetAlpha then r:SetAlpha(r.ended and UI.ENDED_ALPHA or 1) end
            r:Show()
        elseif r then
            r:Hide()
        end
    end
    if UI.listBar then UI.listBar.sync(state.offset, #list, UI.ROWS) end
    UI.drawState()
end

-- GF-UI-F: the list's state panel (W.statePanel): 空 / 載入中 / 資料過期 /
-- 暫時無法讀取. Only when the list has no rows (or reading it failed).
function UI.pageState()
    if state.preview then return state.preview end
    if state.failed then return "error" end
    if #state.items > 0 then return nil end
    local tab = state.tab
    if #(state.base or {}) > 0 then return "empty" end -- GF-009-16: the filters hide them all
    if tab ~= "mine" and Supply.autoOn() then
        local last = Supply.last or {}
        if last.questOK == false or last.bagOK == false then return "error" end
        if not last.scanAt then return "loading" end
    end
    if tab ~= "mine" then
        local okCount, counts = pcall(Supply.snapshotCounts)
        if okCount and counts and (counts.expired or 0) > 0 then return "stale" end
    end
    return "empty"
end
-- GF-063-A: 種類＝黑箱 and no 黑箱 line at all (not only filtered away): why
-- (BankStock.rows' reason: no custodian, nobody shares, no 公產範圍, the bank
-- not opened, nothing tradable, no list yet), two lines, the words of 臨時黑箱's
-- own list (BankUI.STOCK_EMPTY). Returns key, title, sub or nil.
function UI.stockEmpty()
    if state.tab == "mine" or state.filter.place ~= "stock" or #state.items > 0 then return nil end -- GF-063-B (was 種類＝黑箱)
    local K, Bk, B = ns.BankStock, ns.Bank, ns.BankUI
    if not (K and Bk and B and B.STOCK_EMPTY) then return nil end
    local okRows, all, why = pcall(K.rows)
    if not okRows then return nil end
    local key
    if Bk.current().state ~= "ok" then key = "list"
    elseif #all == 0 then key = why
    else return nil end -- there is stock: the filters hide it (the usual words)
    local t = B.STOCK_EMPTY[key] or B.STOCK_EMPTY.none
    return key, t[1], t[2]
end
function UI.drawState()
    if not statePanel then return end
    local kind = UI.pageState()
    local words = UI.EMPTY[state.tab]
    local filtered = #(state.base or {}) > 0 or UI.holderFilter() -- (保管人 cuts the rows themselves)
    if filtered then words = UI.EMPTY_FILTERED end
    if UI.emptyClear then UI.emptyClear:Hide() end
    if not state.preview and not state.failed then
        local key, title, sub = UI.stockEmpty()
        if key then statePanel.set(key == "list" and "unknown" or "empty", title, sub); return end
    end
    statePanel.set(kind, kind == "empty" and words or nil)
    -- GF-067-A: the filters hide every row: 「清除篩選」 under the words.
    if UI.emptyClear and kind == "empty" and filtered and not state.preview then UI.emptyClear:Show() end
end
-- /gftk supply state <empty|loading|stale|error|off>: show one state for a
-- screenshot (MANUAL §3uif); nothing is read or changed.
UI.PREVIEW_KINDS = { empty = true, loading = true, stale = true, error = true }
function UI.previewState(kind)
    if kind == "off" or kind == "" then kind = nil end
    if kind and not UI.PREVIEW_KINDS[kind] then return false end
    state.preview = kind
    UI.refresh()
    return true
end

---------------------------------------------------------------------------
-- 類別 (GF-FIX-I, owner 2026-12-07): the item classes (classID, no
-- subclasses) of the tab's rows, several at once as in 刊登; nothing chosen =
-- 全部. An item not loaded yet is 其他 and looked at again after UI.UNKNOWN_AGAIN.
---------------------------------------------------------------------------

-- classID (or UI.OTHER_CLASS), and true when the item is not loaded yet.
function UI.classOf(itemID)
    local K = ns.BankStock
    local c = itemID and K and K.classOf(itemID) or nil
    return c or UI.OTHER_CLASS, c == nil
end
local classMemo = {}
function UI.classOptions()
    local base = state.base or {}
    if classMemo.base == base and classMemo.list and (not classMemo.at or ns.now() - classMemo.at < UI.UNKNOWN_AGAIN) then
        return classMemo.list
    end
    local L = ns.SupplyListings
    local seen, out, unknown = {}, {}, false
    for _, d in ipairs(base) do
        local c, u = UI.classOf(d.itemID)
        if u then unknown = true end
        if not seen[c] then
            seen[c] = true
            out[#out + 1] = { value = c, text = c == UI.OTHER_CLASS and "其他" or (L and L.className(c)) or "其他" }
        end
    end
    -- By classID, 其他 last.
    table.sort(out, function(a, b)
        if (a.value == UI.OTHER_CLASS) ~= (b.value == UI.OTHER_CLASS) then return b.value == UI.OTHER_CLASS end
        return a.value < b.value
    end)
    classMemo.base, classMemo.list, classMemo.at = base, out, unknown and ns.now() or nil
    return out
end
-- The chosen classes as a cache key ("*" = 全部).
function UI.classKey(set)
    if not set then return "*" end
    local list = {}
    for c in pairs(set) do list[#list + 1] = c end
    table.sort(list)
    return "c" .. table.concat(list, ",")
end
local function copySet(set)
    if not set then return nil end
    local o = {}
    for k, v in pairs(set) do if v then o[k] = true end end
    return o
end
-- set: { [classID] = true } or nil (全部). Returns true when it changed.
function UI.setClasses(set)
    set = copySet(set)
    if UI.classKey(set) == UI.classKey(state.filter.classes) then return false end
    state.filter.classes = set
    if classButton then classButton.selected = copySet(set); classButton.refreshText() end
    UI.applyFilters()
    return true
end
-- The 類別 button's text: 全部 / 未選 / the one class / N 類.
function UI.classSummary(b)
    if b.selected == nil then return "全部" end
    local on = {}
    for _, o in ipairs(b.currentOptions()) do if b.isOn(o.value) then on[#on + 1] = o end end
    if #on == 0 then return "未選" end
    if #on == 1 then return on[1].text end
    return #on .. " 類"
end
-- A tab change: chosen classes the new tab's rows do not have are dropped
-- (all dropped = 全部). Called with the new tab's rows in state.base.
function UI.pruneClasses()
    local set = state.filter.classes
    if not set or next(set) == nil then return end
    local have = {}
    for _, o in ipairs(UI.classOptions()) do have[o.value] = true end
    local keep, n = {}, 0
    for c in pairs(set) do if have[c] then keep[c] = true; n = n + 1 end end
    if n == 0 then keep = nil end
    state.filter.classes = keep
    if classButton then classButton.selected = copySet(keep); classButton.refreshText() end
end

---------------------------------------------------------------------------
-- 收集組 (spec v2.0 附錄 A §7.2): the guild's enabled rules, 自動集料 on or off
-- (GF-FIX-I); 全部 = no filter.
---------------------------------------------------------------------------

function UI.groupOptions()
    local list = { { value = nil, text = "全部" } }
    for _, r in ipairs(Supply.boardRules()) do list[#list + 1] = { value = r.collectionID, text = r.title } end
    return list
end
function UI.groupRule()
    if not state.group then return nil end
    for _, r in ipairs(Supply.boardRules()) do if r.collectionID == state.group then return r end end
    return nil
end
function UI.setGroup(id)
    if id == state.group then return false end
    state.group = id
    if groupButton then groupButton.value = id; groupButton.refreshText() end
    UI.applyFilters()
    return true
end
-- GF-009-16: the filter row. 搜尋 and 種類 on both tabs (我的刊登: 全部／徵求／
-- 供應); 範圍 and 收集組 on 調貨看板 only.
local function showIf(f, on) if f then if on then f:Show() else f:Hide() end end end
local function drawFilters()
    if not groupButton then return end
    if state.group and not UI.groupRule() then state.group = nil; groupButton.value = nil end
    groupButton.refreshText()
    local board = state.tab ~= "mine"
    showIf(groupLabel, board); showIf(groupButton, board)
    -- GF-063-B: 範圍 always; 存放地點 on 調貨看板; 保管人 only while it is 臨時黑箱.
    local holders = board and state.filter.place == "stock"
    showIf(UI.scopeLabel, board); showIf(UI.scopeDrop, board)
    showIf(UI.placeLabel, board); showIf(UI.placeDrop, board)
    if UI.placeDrop then UI.placeDrop.setValue(state.filter.place) end
    showIf(UI.holderLabel, holders); showIf(UI.holderDrop, holders)
    if UI.holderDrop and holders then
        local items = UI.holderOptions()
        local found = false
        for _, o in ipairs(items) do if o.value == state.filter.holder then found = true end end
        if not found then state.filter.holder = "all" end -- the custodian is gone: 全部 again
        UI.holderDrop.setItems(items)
        UI.holderDrop.setValue(state.filter.holder)
    end
    W.setEnabled(groupButton, #Supply.boardRules() > 0)
    if classButton then
        local FX = UI.FILTER_X
        classLabel:ClearAllPoints(); classButton:ClearAllPoints()
        classLabel:SetPoint("TOPLEFT", classButton.gfParent, "TOPLEFT", board and FX.classLabel or FX.mineClassLabel, UI.FILTER_Y - 6)
        classButton:SetPoint("TOPLEFT", classButton.gfParent, "TOPLEFT", board and FX.class or FX.mineClass, UI.FILTER_Y)
        classButton.refreshText()
    end
    if UI.kindDrop then
        UI.kindDrop.setItems(UI.KIND_ITEMS[board and "guild" or "mine"])
        UI.kindDrop.setValue(state.filter.kind)
    end
    if UI.scopeDrop then UI.scopeDrop.setValue(state.filter.scope) end
end
UI.drawFilters = drawFilters
-- Filter setters: nothing is read again, the kept rows are filtered (UI.filteredItems).
function UI.setSearch(text)
    local q = plainLower(text):gsub("^%s+", ""):gsub("%s+$", "")
    if q == state.filter.search then return false end
    state.filter.search = q
    UI.applyFilters()
    return true
end
-- GF-063-B: 種類 and 存放地點 together (nothing checked): the page's filters
-- are set to kind / place (holder back to 全部 unless place is 臨時黑箱), the
-- drop-downs follow, the rows are read again when a 保管人 cut goes away.
local function setKindPlace(kind, place)
    if kind == state.filter.kind and place == state.filter.place then return false end
    local hadHolder = UI.holderFilter() ~= nil
    state.filter.kind, state.filter.place = kind, place
    if place ~= "stock" then state.filter.holder = "all" end
    if UI.kindDrop then UI.kindDrop.setValue(kind) end
    if UI.placeDrop then UI.placeDrop.setValue(place) end
    if hadHolder and UI.holderFilter() == nil then UI.refresh() else drawFilters(); UI.applyFilters() end
    return true
end
-- 種類 (全部／徵求／有貨). GF-063-B: 全部 or 徵求 puts 存放地點 back to 全部
-- (有貨 keeps it). The old values still work (a jump, BankUI.toBoard):
-- "stock" = 有貨 + 臨時黑箱, "offer" = 有貨 + 會友手上 (我的刊登: 供應).
UI.OLD_KIND_PLACE = { stock = "stock", offer = "member" }
function UI.setKind(kind)
    local board = state.tab ~= "mine"
    local place = board and UI.OLD_KIND_PLACE[kind] or nil -- (我的刊登 has no 存放地點: 供應 only)
    if UI.OLD_KIND_PLACE[kind] then kind = "have" end
    local ok = false
    for _, it in ipairs(UI.KIND_ITEMS[board and "guild" or "mine"]) do if it.value == kind then ok = true end end
    if not ok then kind = "all" end
    if kind ~= "have" then place = "all" elseif not place then place = state.filter.place end
    return setKindPlace(kind, place)
end
-- 存放地點 (全部／臨時黑箱／公會倉庫／會友手上; unknown = 全部). GF-063-B: a
-- place sets 種類 to 有貨; 全部 leaves 種類 as it is.
function UI.setPlace(place)
    local ok = false
    for _, it in ipairs(UI.PLACE_ITEMS) do if it.value == place then ok = true end end
    if not ok then place = "all" end
    local kind = place ~= "all" and "have" or state.filter.kind
    return setKindPlace(kind, place)
end
-- GF-063-A: the 保管人 choices: 全部保管人, 只看在線的, every custodian on the
-- list in force (mine marked （自己）). The same people as 臨時黑箱's own
-- list (BankStock.holders). GF-063-B: 公會倉庫 is a 存放地點 now, not here.
function UI.holderOptions()
    local out = { { value = "all", text = UI.HOLDER_ALL }, { value = "online", text = UI.HOLDER_ONLINE } }
    local K = ns.BankStock
    if not K then return out end
    local self = ns.BankUI and ns.BankUI.CONTACT_SELF or "（自己）"
    for _, h in ipairs((K.holders())) do out[#out + 1] = { value = h.a, text = h.name .. (h.own and self or "") } end
    return out
end
-- The 保管人 choice (存放地點 臨時黑箱; GF-063-B: a 保管人 sets it). The 黑箱
-- lines are cut by it, so the rows are read again (UI.refresh), not only filtered.
-- The old 公會倉庫 choice (GuildStock.HOLDER_ID) is 存放地點 公會倉庫.
function UI.setHolder(value)
    local GS = ns.GuildStock
    if GS and value == GS.HOLDER_ID then return UI.setPlace("vault") end
    local ok = false
    for _, o in ipairs(UI.holderOptions()) do if o.value == value then ok = true end end
    if not ok then value = "all" end
    if value ~= "all" and state.filter.place ~= "stock" then UI.setPlace("stock") end
    if value == state.filter.holder then return false end
    state.filter.holder = value
    if UI.holderDrop then UI.holderDrop.setValue(value) end
    state.offset = 0
    if ns.BankUI then ns.BankUI.closeContact() end
    UI.refresh()
    return true
end
function UI.setScope(scope)
    local ok = false
    for _, it in ipairs(UI.SCOPE_ITEMS) do if it.value == scope then ok = true end end
    if not ok then scope = "all" end
    if scope == state.filter.scope then return false end
    state.filter.scope = scope
    if UI.scopeDrop then UI.scopeDrop.setValue(scope) end
    UI.applyFilters()
    return true
end
-- GF-040-A: 部位 / 屬性 (nil = 全部; an unknown key = 全部). Returns true when it changed.
function UI.setAttr(kind, key)
    local R = ns.Recipes
    if not R.concept(key) then key = nil end
    if state.filter[kind] == key then return false end
    state.filter[kind] = key
    local b = kind == "slot" and UI.slotChoice or UI.statChoice
    if b then b.value = key; b.refreshText() end
    UI.applyFilters()
    return true
end
-- Every filter off (a jump from a notice, 職工檔案).
function UI.clearFilters()
    state.filter.search, state.filter.kind, state.filter.scope = "", "all", "all"
    state.filter.holder = "all" -- GF-063-A
    state.filter.place = "all" -- GF-063-B
    state.filter.slot, state.filter.stat = nil, nil -- GF-040-A
    if UI.slotChoice then UI.slotChoice.value = nil; UI.slotChoice.refreshText() end
    if UI.statChoice then UI.statChoice.value = nil; UI.statChoice.refreshText() end
    state.group = nil
    if groupButton then groupButton.value = nil end
    state.filter.classes = nil
    if classButton then classButton.selected = nil; classButton.refreshText() end
    if UI.searchBox then UI.searchBox:SetText(""); UI.searchBox.gfText = "" end
end

-- Column header texts of the current tab.
local function drawHeader()
    if not header then return end
    local names = UI.HEADINGS_WIDE[state.tab] or UI.HEADINGS_WIDE.guild -- GF-UI-V
    for i, fs in ipairs(header.cells) do fs:SetText(names[i] or "") end
    UI.placeCells(header, header.cells, UI.listWidth())
end

---------------------------------------------------------------------------
-- Detail (the selected item)
---------------------------------------------------------------------------

-- GF-UI-K: a detail row's place: person rows under the detail header; my
-- listing's lines (no header) start where the header would be, the value
-- right after its label.
-- GF-UI-M: y is the row's top (rows have their own height now).
function UI.placeDetailRow(r, y, listing)
    r:ClearAllPoints()
    UI.detailPoint(r, UI.DETAIL_X, y)
    r.what:ClearAllPoints()
    r.what:SetPoint("LEFT", r, "TOPLEFT", listing and UI.LISTING_VALUE_X or UI.DCOL.what.x, -UI.MAIN_H / 2)
    r.gfListing = listing
    r.gfTop = y
end

-- GF-UI-M: the height a wrapped text takes: what the client measures, else
-- an estimate from the characters (wider than the font, so never too short).
function UI.wrapHeight(fs, text, w)
    local h = fs and fs.GetStringHeight and ns.num((fs:GetStringHeight())) or nil
    if h and h > 0 then return h end
    -- GF-009-17: a text of several lines ("\n", 黑箱 notes) is counted line by line.
    local lines = 0
    for part in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
        lines = lines + math.max(1, math.ceil((ns.labelWidth(part) - 6) / w))
    end
    return math.max(1, lines) * UI.NOTE_LINE_H
end

-- GF-UI-M: a row's note line: the icon and the full text, or nothing (the
-- row keeps its 40 px). x, w: where the text goes; top: its offset in the
-- row. Returns the row's height.
function UI.setRowNote(r, text, x, w, top, icon)
    r.note:ClearAllPoints()
    r.noteIcon:ClearAllPoints()
    if not text or text == "" then
        r.note:SetText(""); r.note:Hide(); r.noteIcon:Hide()
        r.gfNoteH = 0
        r:SetHeight(UI.MAIN_H)
        r.gfHeight = UI.MAIN_H
        return UI.MAIN_H
    end
    r.note:SetPoint("TOPLEFT", r, "TOPLEFT", x, top)
    r.note:SetWidth(w)
    r.note:SetText(text)
    r.note:Show()
    if icon then
        r.noteIcon:SetPoint("TOPLEFT", r, "TOPLEFT", 4, top - 1)
        r.noteIcon:Show()
    else
        r.noteIcon:Hide()
    end
    local h = UI.wrapHeight(r.note, text, w)
    r.gfNoteH = h
    local total = math.max(UI.MAIN_H, -top + h + 6)
    r:SetHeight(total)
    r.gfHeight = total
    return total
end

-- GF-035-C: a person row's lines under it. An outside listing (e.xg) gets
-- the cross-guild source tag (CrossGuildUI.sourceTag: 其他公會（自稱…）,
-- 沒有公會, 黑名單, 轉述) on the first line, the note under it; every other
-- row exactly as before (UI.setRowNote).
function UI.personNote(r, e, noteText, noteIcon)
    if not (e and e.xg and ns.CrossGuildUI) then
        if r.xgTag then r.xgTag.set(nil); r.xgTag:Hide() end
        return UI.setRowNote(r, noteText, UI.NOTE_X, UI.NOTE_W, -UI.MAIN_H, noteIcon)
    end
    if not r.xgTag then r.xgTag = ns.CrossGuildUI.sourceTag(r) end
    r.xgTag:ClearAllPoints()
    r.xgTag:SetPoint("TOPLEFT", r, "TOPLEFT", UI.NOTE_X, -UI.MAIN_H)
    if r.xgTag.SetWidth then r.xgTag:SetWidth(UI.NOTE_W) end
    r.xgTag.set(e.xg.author, e.xg.by)
    r.xgTag:Show()
    local h = UI.setRowNote(r, noteText, UI.NOTE_X, UI.NOTE_W, -UI.MAIN_H - UI.NOTE_LINE_H, noteIcon)
    local total = math.max(h, UI.MAIN_H + UI.NOTE_LINE_H + 6)
    r:SetHeight(total)
    r.gfHeight = total
    return total
end

local function newDetailRow(i)
    local r = CreateFrame("Frame", nil, UI.detailPop)
    r:SetSize(UI.DETAIL_W, UI.MAIN_H)
    UI.detailPoint(r, UI.DETAIL_X, UI.DETAIL_TOP)
    local function cell(key, font)
        local fs = r:CreateFontString(nil, "ARTWORK", font)
        fs:SetPoint("LEFT", r, "TOPLEFT", UI.DCOL[key].x, -UI.MAIN_H / 2)
        fs:SetWidth(UI.DCOL[key].w)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end
    r.name = cell("name", ns.LABEL_FONT)
    r.what = cell("what", ns.FIELD_FONT)
    r.on = cell("on", ns.LABEL_FONT)
    r.fresh = cell("fresh", ns.LABEL_FONT)
    r.src = cell("src", ns.DISABLED_FONT)
    -- GF-UI-M: 條件 is never cut: two lines when it needs them.
    if r.src.SetWordWrap then r.src:SetWordWrap(true) end
    -- GF-UI-M: the note under the row, in full (wraps); the note icon in front of it.
    r.note = r:CreateFontString(nil, "ARTWORK", ns.LABEL_FONT)
    r.note:SetJustifyH("LEFT")
    if r.note.SetJustifyV then r.note:SetJustifyV("TOP") end
    if r.note.SetWordWrap then r.note:SetWordWrap(true) end
    r.note:Hide()
    r.noteIcon = r:CreateTexture(nil, "OVERLAY")
    r.noteIcon:SetSize(UI.NOTE_ICON_SIZE, UI.NOTE_ICON_SIZE)
    r.noteIcon:SetTexture(UI.NOTE_ICON)
    r.noteIcon:Hide()
    if r.EnableMouse then r:EnableMouse(true) end
    if r.EnableMouseWheel then r:EnableMouseWheel(true) end
    r:SetScript("OnMouseWheel", function(_, delta) UI.scrollDetail(delta) end)
    r:SetScript("OnEnter", function(self)
        if not (self.tipLines and #self.tipLines > 0 and GameTooltip) then return end
        self.gfSupplyTip = true
        ns.Widgets.rowTip(self) -- GF-UI-P
        for i, line in ipairs(self.tipLines) do
            if i == 1 then GameTooltip:AddLine(line, 1, 0.82, 0) else GameTooltip:AddLine(line, 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r.contact = Th.button(r, "聯絡", 72, ns.BUTTON_H)
    r.contact:SetPoint("RIGHT", r, "TOPRIGHT", 0, -UI.MAIN_H / 2)
    r.contact:SetScript("OnClick", function(self)
        if not self.entry then return end
        -- GF-012-C: a 黑箱 line picks the custodian like 臨時黑箱's 聯絡 does.
        if self.entry.stock then ns.BankUI.contact(self, self.entry.stock) else Supply.contact(self.entry) end
    end)
    -- GF-UI-F: the page's one sentence lives here now (no footer line).
    r.contact.tip = UI.CONTACT_TIP
    withTip(r.contact)
    -- GF-009-17 (owner 2026-12-03): 申領 on the others' 臨時黑箱 line, left of
    -- 聯絡 where 條件 is (the line's 條件 only said 黑箱). The stock page's own
    -- button (BankUI.askButton): the same form, the same greyed reasons.
    if ns.BankUI and ns.BankUI.askButton then
        r.ask = ns.BankUI.askButton(r)
        r.ask:SetPoint("RIGHT", r, "TOPRIGHT", -(72 + UI.ASK_GAP), -UI.MAIN_H / 2)
        r.ask.done = UI.askDone
        r.ask:Hide()
    end
    -- GF-063-A: 備註 on my own 黑箱 line (where 申領 is on the others'): what
    -- 臨時黑箱's own stock list had (UI.openStockNote).
    r.noteBtn = Th.button(r, UI.STOCK_NOTE_BUTTON, 72, ns.BUTTON_H)
    r.noteBtn:SetPoint("RIGHT", r, "TOPRIGHT", -(72 + UI.ASK_GAP), -UI.MAIN_H / 2)
    r.noteBtn:SetScript("OnClick", function(self) if self.entry then UI.openStockNote(self.entry) end end)
    r.noteBtn.tip = UI.STOCK_NOTE_TIP
    withTip(r.noteBtn)
    r.noteBtn:Hide()
    detailRows[i] = r
    return r
end

function UI.detailRowList() return detailRows end
local function hideDetailRows(from)
    for i = from, #detailRows do detailRows[i]:Hide() end
end

-- Buttons under a listing of my own: 修改, 續期, 結束 while it is active;
-- GF-UI-H: 刪除 once it has ended (已結束／已取消／已過期).
local function shown(f, on) if on then f:Show() else f:Hide() end end
local function listingButtons(l)
    local on = l ~= nil and l.status == "active"
    shown(detail.edit, on); shown(detail.renew, on); shown(detail.finish, on)
    shown(detail.delete, l ~= nil and l.status ~= "active")
    detail.edit.listing, detail.renew.listing, detail.finish.listing, detail.delete.listing = l, l, l, l
    UI.scopeButton(on and l or nil) -- GF-035-C
end

-- GF-035-C: 改成不限定／改成只在公會內 right of 結束, only while cross-guild
-- is on and I am in a guild (without a guild every listing is 不限定). Made
-- the first time it is needed (never while the switch stays off).
UI.SCOPE_TO = { g = "改成不限定", x = "改成只在公會內" }
UI.SCOPE_BUTTON_W = 130
function UI.scopeButton(l)
    local want = l ~= nil and L.xgOn() and not L.noGuild()
    if not want then
        if detail.scope then detail.scope:Hide(); detail.scope.listing = nil end
        return
    end
    if not detail.scope then
        local b = Th.button(UI.detailPop, UI.SCOPE_TO.g, UI.SCOPE_BUTTON_W, ns.BUTTON_H)
        b:SetPoint("LEFT", detail.finish, "RIGHT", 8, 0)
        b:SetScript("OnClick", function(self) UI.toggleScope(self.listing) end)
        b.tip = "不限定＝公會外裝了工具箱的人也看得到；改回只在公會內就從公會外撤回"
        withTip(b)
        detail.scope = b
    end
    detail.scope.listing = l
    detail.scope:SetText(UI.SCOPE_TO[L.scopeOf(l)])
    detail.scope:Show()
end
function UI.toggleScope(l)
    if not l then return false end
    local okSet, why = L.setScope(l.id, L.scopeOf(l) == "x" and "g" or "x")
    UI.refresh()
    return okSet, why
end

-- A row has something for the right side: my listing (its buttons) or matches.
function UI.hasDetail(data)
    return data ~= nil and (data.listing ~= nil or (data.item ~= nil and #UI.peopleOf(data) > 0))
end

-- Narrow (list + detail) or wide (list only); also moves 刊登 and the divider.
function UI.applyLayout()
    state.wide = true -- GF-UI-V: no right column any more
    local w = UI.listWidth()
    for _, r in pairs(rows) do UI.placeRow(r, w) end
    if header then
        header:SetWidth(w)
        UI.placeCells(header, header.cells, w)
    end
    if statePanel then statePanel:SetWidth(w) end
    if UI.listBar then
        UI.listBar:ClearAllPoints()
        UI.listBar:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.LIST_X + w + UI.BAR_GAP, UI.TOP)
    end
    if postButton then
        postButton:ClearAllPoints()
        postButton:SetPoint("TOPLEFT", panel, "TOPLEFT", UI.POST_X, UI.TOOL_Y)
    end
    if UI.divider then UI.divider:Hide() end
    return state.wide
end

function UI.drawDetail()
    if not panel then return end
    local data = state.selected and state.items[state.selected]
    if not UI.hasDetail(data) then data = nil end
    if not data then
        detail.icon:Hide()
        detail.name:SetText("")
        detail.sub:SetText("")
        if detailHeader then detailHeader:Hide() end
        listingButtons(nil)
        hideDetailRows(1)
        if detail.more then detail.more:Hide() end
        if detail.said then detail.said:Hide() end
        if UI.detailBar then UI.detailBar:Hide() end
        if UI.detailPop then UI.detailPop:Hide() end -- GF-UI-V
        return
    end
    if UI.detailBar then UI.detailBar:Hide() end -- shown again below for a list of people
    setItemIcon(detail.icon, data.itemID)
    detail.name:SetText((Supply.itemLabel(data.itemID)))
    if data.listing then
        local l = data.listing
        local left = l.expiresAt - ns.Share.serverNow()
        local days = left > 0 and math.max(1, math.ceil(left / 86400)) or 0
        detail.sub:SetText(string.format("%s %d｜%s｜%s%s", L.DIRECTION_TEXT[l.direction], l.quantity, L.categoryText(l.category),
            L.STATUS_TEXT[l.status] or "", l.status == "active" and ("，剩 " .. days .. " 天") or "")
            .. ((L.xgOn and L.xgOn()) and ("｜" .. L.SCOPE_TEXT[L.scopeOf(l)]) or "")) -- GF-035-C
        listingButtons(l)
        if detailHeader then detailHeader:Hide() end
        hideDetailRows(1)
        -- GF-009-14 B: 交易條件, then the full note (when there is one).
        -- GF-UI-K: in the header's place (it is hidden here), the value right after its label.
        -- GF-UI-M: the note wraps in full right of its label (was one cut line).
        local lines = { { "交易條件", L.termsText(l.terms, l.price) } }
        if l.note and l.note ~= "" then lines[#lines + 1] = { "備註", l.note, true } end
        local y = UI.DETAIL_HEAD_Y
        for i, ln in ipairs(lines) do
            local r = detailRows[i] or newDetailRow(i)
            UI.placeDetailRow(r, y, true)
            r.name:SetText(ln[1])
            r.on:SetText(""); r.fresh:SetText(""); r.src:SetText("")
            r.what:SetWidth(UI.LISTING_VALUE_W)
            r.what:SetText(ln[3] and "" or ln[2])
            local h = UI.setRowNote(r, ln[3] and ln[2] or nil, UI.LISTING_VALUE_X,
                UI.DETAIL_W - UI.LISTING_VALUE_X - 4, -(UI.MAIN_H / 2) + 9, false)
            r.tipLines = nil -- GF-UI-M: everything is on the page
            r.contact:Hide()
            if r.ask then r.ask:Hide() end
            r.noteBtn:Hide() -- GF-063-A
            r:Show()
            y = y - h - UI.ROW_GAP
        end
        if detail.more then detail.more:Hide() end
        if detail.said then detail.said:Hide() end
        -- GF-UI-V2: the buttons right under the lines, the window as tall as that.
        for _, b in ipairs({ detail.edit, detail.delete }) do b:ClearAllPoints(); UI.detailPoint(b, UI.DETAIL_X, y - 4) end
        UI.fitDetail(y - 4 - ns.BUTTON_H, false)
        return
    end
    listingButtons(nil)
    local list = UI.peopleOf(data)
    if detailHeader then if #list > 0 then detailHeader:Show() else detailHeader:Hide() end end
    local it = data.item
    detail.sub:SetText(UI.boardSub(it))
    -- GF-UI-M: rows stack by their own height, from the scrolled-to person on.
    state.detailOffset = math.max(0, math.min(state.detailOffset or 0, math.max(0, #list - 1)))
    local y, used = UI.DETAIL_TOP, 0
    local bottom = UI.DETAIL_BOTTOM + UI.MORE_H + (state.askSaid and UI.MORE_H or 0)
    for i = 1, UI.DETAIL_ROWS do
        local e = list[state.detailOffset + i]
        local r = detailRows[i]
        if e and y > bottom then
            r = r or newDetailRow(i)
            local name, what, on, fresh = UI.personText(e)
            r.name:SetText(name)
            r.what:SetWidth(UI.DCOL.what.w)
            r.what:SetText(what)
            r.on:SetText(on)
            r.fresh:SetText(fresh)
            r.src:SetText(UI.condText(e))
            local sc = e.stock and UI.STOCK_COLOR or ns.COLOR.disabled -- GF-012-C
            r.src:SetTextColor(sc[1], sc[2], sc[3])
            local nc = e.stock and UI.STOCK_COLOR or ns.COLOR.white
            if e.own and not e.stock then nc = ns.COLOR.disabled end -- GF-009-16: my own line
            r.name:SetTextColor(nc[1], nc[2], nc[3])
            local noteText, noteIcon = UI.detailNoteText(e) -- GF-009-17: 黑箱 notes too
            local h = UI.personNote(r, e, noteText, noteIcon) -- GF-035-C: + the source tag for outside rows
            if y - h < bottom and used > 0 then
                r:Hide() -- does not fit: the wheel brings it up
                break
            end
            UI.placeDetailRow(r, y, false)
            -- GF-UI-M: the tooltip names the person in full (the cell may end in 「…」).
            r.tipLines = UI.listingTipLines(e, false)
            table.insert(r.tipLines, 1, name)
            if e.stock then for _, line in ipairs(ns.BankUI.tipLines(e.stock)) do r.tipLines[#r.tipLines + 1] = line end end
            r.contact.entry = e
            if e.vault then r.contact:Hide() else r.contact:Show() end -- GF-045-A: nobody to whisper
            W.setEnabled(r.contact, Supply.canContact(e))
            -- GF-009-17: 申領 on the others' 黑箱 line only (not on my own custody).
            if r.ask then
                if UI.askShown(e) then
                    ns.BankUI.setAsk(r.ask, e.stock)
                    r.src:SetText("")
                    r.ask:Show()
                else
                    r.ask:Hide()
                end
            end
            -- GF-063-A: 備註 on my own 黑箱 line.
            r.noteBtn.entry = e
            if UI.stockNoteShown(e) then r.src:SetText(""); r.noteBtn:Show() else r.noteBtn:Hide() end
            r:Show()
            used = used + 1
            y = y - h - UI.ROW_GAP
        elseif r then
            r:Hide()
        end
    end
    hideDetailRows(used + 1)
    state.detailShown = used
    if UI.detailBar then
        UI.detailBar:Show()
        UI.detailBar.sync(state.detailOffset, #list, math.max(used, 1))
    end
    local rest = #list - state.detailOffset - used
    if detail.more then
        if rest > 0 then
            detail.more:SetText(string.format(UI.MORE_TEXT, rest))
            detail.more:Show()
        else
            detail.more:Hide()
        end
    end
    -- GF-009-17: after 申領's 送出, where to follow it (one line under the people).
    if detail.said then
        if state.askSaid then
            detail.said:SetText(state.askSaid)
            detail.said:ClearAllPoints(); UI.detailPoint(detail.said, UI.DETAIL_X + 4, y - 2)
            detail.said:Show()
            y = y - UI.MORE_H
        else
            detail.said:Hide()
        end
    end
    -- GF-UI-V2: as tall as its people; the scroll bar only when they do not all fit.
    local scrolls = rest > 0 or state.detailOffset > 0
    if UI.detailBar and not scrolls then UI.detailBar:Hide() end
    if detail.more and rest > 0 then
        detail.more:ClearAllPoints(); UI.detailPoint(detail.more, UI.DETAIL_X + 4, y - 2)
    end
    -- GF-009-17: with the scroll bar the window is never shorter than the bar (a
    -- tall row, a 黑箱 line with notes, may stop the rows well above the bottom).
    local fitBottom = y - (rest > 0 and UI.MORE_H or 0)
    if scrolls then fitBottom = math.min(fitBottom, UI.DETAIL_BOTTOM) end
    UI.fitDetail(fitBottom, scrolls)
end

-- GF-UI-M: the wheel over the detail moves one person at a time; it stops
-- once the last person is in view.
function UI.scrollDetail(delta)
    local data = state.selected and state.items[state.selected]
    if not (data and data.item and not data.listing) then return end
    local n = #UI.peopleOf(data)
    local before = state.detailOffset or 0
    local after = math.max(0, math.min(n - 1, before - (delta or 0)))
    if after == before then return end
    if after > before and before + (state.detailShown or 0) >= n then return end
    state.detailOffset = after
    UI.drawDetail()
end

-- GF-009-17: 申領 is on a line of the others' 臨時黑箱 (BankRequests loaded).
UI.ASK_GAP = 4
UI.ASK_DONE = "已送出，到「臨時黑箱」的「申領」看進度、可取消"
ns.Themes.register(UI, { "ASK_DONE" }) -- GF-026-A3
function UI.askShown(e)
    return e ~= nil and e.stock ~= nil and not e.own and not e.vault and ns.BankRequests ~= nil and ns.BankUI ~= nil
end
-- After 送出 in the form opened from here: the line under the people, the
-- rows read again (可申領 went down).
function UI.askDone(result)
    if result ~= "ok" then return end
    local d = state.selected and state.items[state.selected]
    local id = d and d.itemID
    UI.refresh()
    d = state.selected and state.items[state.selected]
    if id and d and d.itemID == id then state.askSaid = UI.ASK_DONE; UI.drawDetail() end
end

---------------------------------------------------------------------------
-- GF-063-A (D-038): 備註 of my own custody, written from 調貨看板's 細項 (the
-- stock list of 臨時黑箱 had it; that list goes). One small window, reused:
-- the item, the box, 儲存／清除／取消 and the count. Written through
-- BankStock.setNote (the same record as before); only a custodian who may
-- write notes (BankStock.canNote) sees the button, only on his own line.
---------------------------------------------------------------------------

UI.STOCK_NOTE_NAME = "GreenFangToolkit_StockNote"
UI.STOCK_NOTE_W, UI.STOCK_NOTE_H = 560, 190
UI.STOCK_NOTE_BUTTON = "備註"
UI.STOCK_NOTE_TITLE = "備註：我保管的物品"
UI.STOCK_NOTE_TIP = "寫你保管的這個物品的備註（例如收費、用途），會友在看板上看得到"
UI.STOCK_NOTE_HINT = "最多 %d 字（%d/%d）" -- (BankUI.NOTE_HINT's words)
function UI.stockNoteShown(e)
    local K = ns.BankStock
    return e ~= nil and e.own == true and e.stock ~= nil and not e.vault and K ~= nil and K.canNote()
end

local function noteHint(msg)
    local f = UI.stockNote
    if not f then return end
    local K = ns.BankStock
    local col
    if msg then
        f.hint:SetText(msg); col = W.COLOR.bad
    else
        local raw = ns.str(f.box:GetText())
        local n, max = K.chars(K.cleanNote(raw) or raw), K.NOTE_MAX
        f.hint:SetText(string.format(UI.STOCK_NOTE_HINT, max, n, max))
        col = n > max and W.COLOR.bad or W.COLOR.muted
    end
    if col then f.hint:SetTextColor(col[1], col[2], col[3]) end
end
UI.stockNoteHint = noteHint

local function buildStockNote()
    local O = ns.OrdersUI
    local function label(parent, text, font) -- (the page's label() comes later in this file)
        local fs = ns.freeText(parent:CreateFontString(nil, "ARTWORK", font))
        fs:SetText(text); fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        return fs
    end
    local f = ns.popupWindow(UI.STOCK_NOTE_NAME, UI.STOCK_NOTE_W, UI.STOCK_NOTE_H)
    f:SetPoint("CENTER", 0, 80)
    f:EnableMouse(true)
    W.draggable(f) -- GF-067-A: drag it; back in place when opened again
    ns.exclusivePopup(f)
    if f.TitleText then f.TitleText:SetText(UI.STOCK_NOTE_TITLE) end
    f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(ns.ROW_ICON, ns.ROW_ICON)
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", O.FIELD_X, -44)
    f.item = label(f, "", ns.LABEL_FONT)
    f.item:SetPoint("TOPLEFT", f, "TOPLEFT", O.FIELD_X + ns.ROW_ICON + 8, -50)
    f.item:SetWidth(UI.STOCK_NOTE_W - O.FIELD_X * 2 - ns.ROW_ICON - 8)
    f.box = Th.editBox(f, UI.STOCK_NOTE_W - O.FIELD_X * 2, 30)
    f.box:SetPoint("TOPLEFT", f, "TOPLEFT", O.FIELD_X, -84)
    local B = ns.BankUI
    if f.box.SetMaxLetters then f.box:SetMaxLetters((B and B.NOTE_LETTERS) or 120) end
    f.box:SetScript("OnTextChanged", function() noteHint() end)
    f.box:SetScript("OnEnterPressed", function() UI.saveStockNote() end)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    f.hint = label(f, "", ns.DISABLED_FONT)
    f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", O.FIELD_X, -122)
    f.hint:SetWidth(UI.STOCK_NOTE_W - O.FIELD_X * 2)
    f.save = O.textButton(f, "儲存", function() UI.saveStockNote() end, 80)
    -- GF-072-A (D-041 rule 1): the main button left, 取消 on the right (as the game's boxes).
    f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20 - 184, 16)
    f.clear = O.textButton(f, "清除", function() UI.saveStockNote("") end, 80)
    f.clear:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20 - 92, 16)
    f.cancel = O.textButton(f, "取消", function() f:Hide() end, 80)
    f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 16)
    f:Hide()
    UI.stockNote = f
    return f
end

-- e: my own 黑箱 line of the 細項 (UI.stockNoteShown). Returns the window or nil.
function UI.openStockNote(e)
    if not UI.stockNoteShown(e) or ns.inCombat() then return nil end
    if ns.BankUI then ns.BankUI.closeContact() end
    local f = UI.stockNote or buildStockNote()
    f.itemID = e.itemID
    setItemIcon(f.icon, e.itemID)
    f.item:SetText(Supply.itemName(e.itemID) or ("物品 " .. e.itemID))
    f:Show()
    f.box:SetText(ns.BankStock.myNote(e.itemID))
    noteHint()
    if f.box.SetFocus then f.box:SetFocus() end
    return f
end
-- Keep the box's text (or value: "" clears). Returns BankStock.setNote's
-- result; the window closes when it was kept, and the board is read again.
function UI.saveStockNote(value)
    local f = UI.stockNote
    if not (f and f:IsShown() and f.itemID) then return nil end
    local K, B = ns.BankStock, ns.BankUI
    local r = K.setNote(f.itemID, value or f.box:GetText())
    local words = B and B.NOTE_RESULT or {}
    if r == "saved" or r == "cleared" or r == "same" then
        f:Hide()
        f.itemID = nil
        UI.refresh()
    elseif r == "too-long" then
        noteHint(string.format(words["too-long"] or "備註最多 %d 字，請刪短一點", K.NOTE_MAX))
    else
        noteHint(words[r] or tostring(r))
    end
    return r
end
function UI.closeStockNote() if UI.stockNote then UI.stockNote:Hide(); UI.stockNote.itemID = nil end end

-- GF-UI-M: a person row's note line: 「備註：…」 in full, or nil (no note).
-- GF-009-17 (owner 2026-12-02: 「看板清單中來自黑箱的物品點下去時，子視窗應該也要有
-- 備註等顯示」): a 黑箱 line has its custodians' notes (BankStock's r.notes: valid
-- custodians in the roster, not older than their entry, only of those holding
-- the item), one line each, 「備註（名字）：…」 when the line stands for several
-- custodians; at most STOCK_NOTES_MAX in full, then 「還有 N 位保管人的備註」
-- (all of them are in the line's tooltip, BankUI.tipLines).
UI.STOCK_NOTES_MAX = 3
UI.STOCK_NOTES_MORE = "還有 %d 位保管人的備註，滑鼠移到這列看全部"
function UI.stockNoteText(e)
    local row = e and e.stock
    local list = row and row.notes
    if not (list and #list > 0) then return nil end
    local named = #(row.places or {}) > 1
    local out = {}
    for i = 1, math.min(#list, UI.STOCK_NOTES_MAX) do
        local n = list[i]
        out[#out + 1] = (named and ("備註（" .. (n.h.name or "") .. "）：") or UI.NOTE_PREFIX) .. n.s
    end
    if #list > UI.STOCK_NOTES_MAX then out[#out + 1] = string.format(UI.STOCK_NOTES_MORE, #list - UI.STOCK_NOTES_MAX) end
    return table.concat(out, "\n")
end
-- GF-009-17: what 臨時黑箱's own page shows of an item and the 細項 line did not
-- (only in its tooltip): 「可申領 10｜保管：甲 背包 5、銀行 20｜乙 背包 3」
-- (at most STOCK_PLACES_MAX custodians, then 「等 N 位」).
UI.STOCK_PLACES_MAX = 3
function UI.stockInfoText(e)
    local row = e and e.stock
    if not row then return nil end
    local K = ns.BankStock
    if e.vault then return ns.GuildStock.tabsText(row.places[1]) .. "｜" .. ns.GuildStock.TEXT.take end -- GF-045-A
    local parts = {}
    if ns.BankRequests then parts[#parts + 1] = "可申領 " .. (tonumber(ns.BankRequests.itemAvailable(row)) or 0) end
    local places = {}
    for i, p in ipairs(row.places or {}) do
        if i > UI.STOCK_PLACES_MAX then break end
        places[#places + 1] = K.placeText(p)
    end
    if #places > 0 then
        local more = #row.places > UI.STOCK_PLACES_MAX and (" 等 " .. #row.places .. " 位") or ""
        parts[#parts + 1] = "保管：" .. table.concat(places, "｜") .. more
    end
    return #parts > 0 and table.concat(parts, "｜") or nil
end
-- A detail row's lines under it and whether the note icon goes in front.
function UI.detailNoteText(e)
    if not (e and e.stock) then
        local t = UI.noteText(e)
        return t, t ~= nil
    end
    local notes, info = UI.stockNoteText(e), UI.stockInfoText(e)
    if notes and info then return notes .. "\n" .. info, true end
    return notes or info, notes ~= nil
end
function UI.noteText(e)
    if e and e.stock then return UI.stockNoteText(e) end
    local m = UI.manualOf(e)
    local note = m and m.note or ""
    if note == "" then return nil end
    return UI.NOTE_PREFIX .. note
end

-- GF-UI-H: remove an ended listing of mine from 我的刊登 (it never comes back).
function UI.deleteListing(id)
    local okDel, why = L.remove(id)
    if okDel then state.selected = nil end
    UI.refresh()
    return okDel, why
end

function UI.select(index)
    state.selected = index
    state.detailOffset = 0
    state.askSaid = nil -- GF-009-17
    UI.applyLayout()
    UI.drawList()
    UI.placeDetail(index)
    UI.drawDetail()
end
-- GF-UI-V: choosing a row (a click on it) opens its detail window next to it
-- (above the row on the lower half of the screen, below on the upper half;
-- clamped to the screen), as a recipe's window. A row with nothing more to
-- show (no people, not my listing) opens nothing.
-- GF-UI-V2 (owner 0.16.26: 「看板點一下的子視窗，能否是右邊的開啟畫面? 這樣有點重疊
-- 且太大佔空間」): the window always opens on the toolkit window's right: just
-- outside its right edge when the screen has room (the list is not covered),
-- else inside it, against its right edge. Its top is level with the clicked
-- row; clamped to the screen. No longer follows the mouse (Widgets.tipPlace).
UI.POP_GAP, UI.POP_INSET = 4, 16
local function num(o, m)
    local f = o and o[m]
    if type(f) ~= "function" then return nil end
    local okCall, v = pcall(f, o)
    return okCall and ns.num(v) or nil
end
-- "outside" or "inside": does the window fit right of the toolkit window?
function UI.detailSide(win, popW)
    local uw = num(UIParent, "GetWidth")
    local right = num(win, "GetRight")
    if not (uw and right and uw >= 300) then return "outside" end
    local s, u = num(win, "GetEffectiveScale") or 1, num(UIParent, "GetEffectiveScale") or 1
    if u <= 0 then return "outside" end
    local ps = num(UI.detailPop, "GetEffectiveScale") or u
    return (right * s / u + UI.POP_GAP + popW * ps / u <= uw) and "outside" or "inside"
end
function UI.placeDetail(index)
    local pop = UI.detailPop
    if not pop then return nil end
    if not (index and UI.hasDetail(state.items[index])) then pop:Hide(); return nil end
    local row
    for _, r in pairs(rows) do if r:IsShown() and r.index == index then row = r end end
    local win = _G[ns.Framework.WINDOW_NAME] or panel
    -- The row's top under the window's top (both in the window's scale).
    local dy = 0
    local rt, wt = num(row, "GetTop"), num(win, "GetTop")
    if rt and wt then dy = math.min(0, rt - wt) end
    local side = UI.detailSide(win, UI.POP_W) -- the widest it gets
    pop:ClearAllPoints()
    if side == "outside" then
        pop:SetPoint("TOPLEFT", win, "TOPRIGHT", UI.POP_GAP, dy)
    else
        pop:SetPoint("TOPRIGHT", win, "TOPRIGHT", -UI.POP_INSET, dy)
    end
    if pop.SetClampedToScreen then pop:SetClampedToScreen(true) end
    pop.row, pop.side = row, side
    -- GF-UI-V2: the row's item tooltip (the mouse is on the row) never stays over it.
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    pop:Show()
    return pop
end
function UI.detailOpenFor(index)
    return index ~= nil and UI.detailPop ~= nil and UI.detailPop:IsShown() and state.selected == index
end
function UI.openDetail(row)
    if not (row and row.index) then return nil end
    UI.select(row.index)
    return UI.detailPop and UI.detailPop:IsShown() and UI.detailPop or nil
end
-- GF-UI-V2: the window's size from its content: bottom = the last thing's
-- bottom (page coordinates); at most POP_H (then the people scroll). As wide
-- as the content, the scroll bar's room only when it is shown.
UI.POP_W_MIN = 492 + 32 -- DETAIL_W and the margins
function UI.fitDetail(bottom, scrolls)
    local pop = UI.detailPop
    if not pop then return end
    local h = math.min(UI.POP_H, math.max(120, UI.POP_Y - bottom + 14))
    local w = scrolls and UI.POP_W or UI.POP_W_MIN
    pop:SetSize(w, h)
    pop.gfFitH, pop.gfFitW = h, w
end
-- Page coordinates of the old right column, in the detail window.
function UI.detailPoint(f, x, y, point)
    f:SetPoint(point or "TOPLEFT", UI.detailPop, "TOPLEFT", x - UI.POP_X, y - UI.POP_Y)
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

-- GF-035-C: the cross-guild filter (CrossGuildUI.filterBar: 同公會／其他公會／
-- 沒有公會／顯示黑名單) on the 刊登 row, right of 刊登, on 調貨看板 only and
-- only while the switch is on. Made the first time it is needed.
-- 0.16.58 (owner screenshot: 「顯示黑名單」 ran into 「手動刊登」): closer to
-- 刊登 and 8 px between boxes, so the bar ends XG_BAR_ROOM before 手動刊登.
UI.XG_BAR_X = UI.POST_X + UI.POST_W + 12
UI.XG_BAR_GAP, UI.XG_BAR_ROOM = 8, 16
UI.XG_OFF_TEXT = "要篩選其他公會的刊登："
function UI.drawXG()
    local on = L.xgOn and L.xgOn()
    if on and not UI.xgBar and ns.CrossGuildUI and panel then
        UI.xgBar = ns.CrossGuildUI.filterBar(panel, UI.XG_BAR_X, UI.TOOL_Y, function() UI.refresh() end, UI.XG_BAR_GAP)
    end
    -- Off (owner 2026-12-11「加提示」): where the filter would be, a sentence
    -- and 打開跨公會, so the filter can be found.
    if not on and state.tab ~= "mine" and not UI.xgOffHint and ns.CrossGuildUI and ns.CrossGuild and panel then
        UI.xgOffHint = ns.CrossGuildUI.offHint(panel, UI.XG_BAR_X, UI.TOOL_Y, UI.XG_OFF_TEXT)
    end
    if UI.xgOffHint then
        if not on and state.tab ~= "mine" then UI.xgOffHint:Show() else UI.xgOffHint:Hide() end
    end
    if not UI.xgBar then return end
    if on and state.tab ~= "mine" then
        UI.xgBar.refresh()
        UI.xgBar:Show()
    else
        UI.xgBar:Hide()
    end
end

function UI.refresh()
    if not panel then return end
    if ns.inCombat() then UI.pending = true; return end
    UI.pending = false
    if UI.personalHint then UI.personalHint.refresh() end -- GF-067-A
    W.setEnabled(postButton, Supply.manualOn())
    drawFilters()
    UI.drawXG() -- GF-035-C
    drawHeader()
    -- GF-UI-F: a failed read shows 暫時無法讀取 instead of breaking the page;
    -- a screenshot preview (UI.previewState) shows its state with no rows.
    -- GF-009-16: the rows are read here (data changed, tab, switches); a filter
    -- change only filters the kept rows (UI.applyFilters).
    local okList, list = pcall(UI.listFor, state.tab) -- (= UI.baseFor; the dev preview swaps listFor)
    state.failed = not okList
    if not okList and Supply.note then pcall(Supply.note, "調貨所列表讀取失敗：" .. tostring(list)) end
    state.base = (okList and not state.preview) and list or {}
    -- GF-FIX-I: 類別 picks the new tab does not have are dropped.
    if state.classTab ~= state.tab then state.classTab = state.tab; UI.pruneClasses() end
    UI.applyFilters()
end

-- GF-009-16: the kept rows through the filters, the chosen row kept when it is still there.
function UI.applyFilters()
    if not panel then return end
    local keep = state.selected and state.items[state.selected]
    local keepItem = keep and keep.itemID
    local keepListing = keep and keep.listing
    state.items = UI.filteredItems()
    state.selected = nil
    for i, d in ipairs(state.items) do
        if (keepListing and d.listing and d.listing.id == keepListing.id) or (not keepListing and keepItem and d.itemID == keepItem) then
            state.selected = i
        end
    end
    if not state.selected and #state.items > 0 then state.selected = 1 end
    state.offset = math.max(0, math.min(state.offset, #state.items - UI.ROWS))
    UI.applyLayout()
    UI.drawList()
    UI.drawDetail()
end

local refreshTimer = false
function UI.refreshSoon()
    if not panel or not ns.Framework.isModuleShown(UI.ID) then return end
    if refreshTimer then return end
    refreshTimer = true
    ns.after(0.5, function() refreshTimer = false; if ns.Framework.isModuleShown(UI.ID) then UI.refresh() end end)
end

-- A tab chosen by the player: the filters stay (種類 back to 全部 when the
-- tab has no such choice).
function UI.showTab(key)
    if key ~= "mine" then key = "guild" end
    state.tab, state.offset, state.selected = key, 0, nil
    if UI.detailPop then UI.detailPop:Hide() end -- GF-UI-V
    -- GF-063-B: 種類 有貨 reads 供應 on 我的刊登; 存放地點 is kept for 調貨看板.

    if tabs then tabs.select(key) end
    UI.refresh()
end
-- A jump (a notice, 職工檔案, the old tab keys): every filter off, then the
-- one the old tab stood for: "need" = 範圍 我缺的, "offer" = 我可能有多的.
-- Afterwards UI.listFor(key) and the page's rows are the same list.
function UI.setTab(key)
    UI.clearFilters()
    if key == "need" or key == "offer" then state.filter.scope = key end
    UI.showTab(key)
end


local function label(parent, text, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    return fs
end

-- GF-FIX-F: the switch text (pure): ON / OFF (GF-UI-X) and the line beside it.
function UI.switchState(on) return on and UI.SWITCH_STATE.on or UI.SWITCH_STATE.off end
function UI.switchLine(key, on) return UI.SWITCH_LINE[key][on and "on" or "off"] end

-- GF-FIX-F / GF-009-15: one switch: the name, the 「開｜關」 pair (c, a
-- frame holding the two cells c.cells.on / c.cells.off), the line of what it
-- does now and the 說明 button. c.label is the name; c.stateText is the lit
-- cell's text.
local function paintCell(b, lit)
    local col = lit and Th.C.gold or Th.C.muted
    b.text:SetTextColor(col[1], col[2], col[3])
    for _, t in ipairs(b.gfEdges or {}) do Th.color(t, lit and Th.C.selLine or Th.C.line) end
    Th.color(b.gfFill, lit and Th.C.goldFill or Th.C.fill)
    b.gfLit = lit
end
-- GF-009-15: a 「開｜關」-style pair: cells.on then cells.off side by side;
-- p.setOn(on) lights one; a click on the other cell calls onClick(state).
local function cellPair(parent, texts, widths, tip, onClick)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(widths.on + widths.off, ns.BUTTON_H)
    p.cells = {}
    for i, state in ipairs({ "on", "off" }) do
        local b = CreateFrame("Button", nil, p)
        b:SetSize(widths[state], ns.BUTTON_H)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", i == 1 and 0 or widths.on, 0)
        b.gfFill = Th.fill(b, Th.C.fill, "BACKGROUND")
        b.gfEdges = Th.border(b, Th.C.line, "BORDER")
        b.gfHover = Th.fill(b, Th.C.hover, "HIGHLIGHT")
        b.gfHoverEdges = Th.border(b, Th.C.lineHover, "HIGHLIGHT")
        b.text = b:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.text:SetText(texts[state])
        b.gfState = state
        b:SetScript("OnClick", function(self)
            local want = self.gfState == "on"
            if want ~= p.gfOn then onClick(want) end
        end)
        b.tip = tip
        withTip(b)
        Th.guardHover(b)
        p.cells[state] = b
    end
    function p.setOn(on)
        on = on and true or false
        p.gfOn = on
        paintCell(p.cells.on, on)
        paintCell(p.cells.off, not on)
    end
    return p
end
UI.cellPair = cellPair


-- GF-FIX-F: what 自動集料 covers, straight from SupplyRules (never a copy):
-- { { rule, title, state, chapters = { { title, items = { { itemID, label, need } } } } } }.
function UI.collectionGroups()
    local out = {}
    for _, r in ipairs(ns.SupplyRules.list) do
        if r.usable and r.state ~= "disabled" then
            local g = { rule = r, title = r.title, state = r.state, chapters = {} }
            for _, ch in ipairs(r.chapters or {}) do
                local c = { title = ch.title, items = {} }
                for _, it in ipairs(ch.items or {}) do c.items[#c.items + 1] = { itemID = it.itemID, label = it.label, need = it.need } end
                g.chapters[#g.chapters + 1] = c
            end
            out[#out + 1] = g
        end
    end
    return out
end

-- The card (the 規則 card's frame, W.flowCard): title, a muted subtitle,
-- the lines, and for 自動集料 the collection groups with each item's icon
-- and name (W.itemRow: the client's name, 載入中 until it arrives).
local cards = {}
UI.cards = cards
local function cardText(f, font)
    f.gfTexts = f.gfTexts or {}
    f.gfTextN = (f.gfTextN or 0) + 1
    local fs = f.gfTexts[f.gfTextN]
    if not fs then
        fs = f:CreateFontString(nil, "ARTWORK", font or ns.LABEL_FONT)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(true) end
        f.gfTexts[f.gfTextN] = fs
    end
    return fs
end
-- GF-009-15: the card's lines; {share} = the sources the shared surplus counts.
function UI.cardLines(key)
    local out = {}
    for i, line in ipairs(UI.CARD_LINES[key] or {}) do
        out[i] = (line:gsub("{share}", function() return Supply.shareSourcesText() end))
    end
    return out
end
-- GF-009-R: how many across a chapter's items fit: the most (up to CARD_COLS)
-- where every name and its 「x7」 fit beside the icon (the same sum as W.itemRow's layout).
function UI.cardCols(items, w)
    local textX = 6 + UI.CARD_ICON + 10
    for cols = UI.CARD_COLS, 2, -1 do
        local rowW = math.floor(w / cols) - 6
        local fits = true
        for _, it in ipairs(items) do
            local countW = (it.need or 1) > 1 and ns.labelWidth("x" .. it.need) or 0
            if it.label and ns.labelWidth(it.label) > rowW - textX - 1 - countW - 26 then fits = false; break end
        end
        if fits then return cols end
    end
    return 1
end
function UI.drawCard(key)
    local f = cards[key]
    if not f then return nil end
    local pad, w = W.CARD_PAD, UI.CARD_W - 2 * W.CARD_PAD
    f.gfTextN = 0
    local y = -46
    local function put(text, font, color, gap)
        local fs = cardText(f, font)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", pad, y)
        fs:SetWidth(w)
        fs:SetText(text)
        local c = color or Th.C.text
        fs:SetTextColor(c[1], c[2], c[3])
        fs:Show()
        y = y - ns.textHeight(fs, w) - (gap or 6)
        return fs
    end
    if UI.CARD_SUB[key] then f.sub = put(UI.CARD_SUB[key], ns.LABEL_FONT, Th.C.muted, 10) else f.sub = nil end
    if key == "auto" then
        -- GF-009-15: 分享的餘料 全部｜只算身上 (the player's own setting).
        -- GF-067-A: set on 個人設定 → 物資調度; here its state and 「個人設定」
        -- (which closes this card first).
        local SU = ns.SettingsUI
        if not f.shareHint and SU and SU.hint then f.shareHint = SU.hint(f, SU.shareAllState, "supply", f) end
        if f.shareHint then
            f.shareHint.text:ClearAllPoints()
            f.shareHint.text:SetPoint("TOPLEFT", f, "TOPLEFT", pad, y - 6)
            f.shareHint.text:SetWidth(UI.HINT_W)
            f.shareHint.button:ClearAllPoints()
            f.shareHint.button:SetPoint("TOPLEFT", f, "TOPLEFT", pad + UI.HINT_W + 6, y)
            f.shareHint.refresh()
            y = y - ns.BUTTON_H - 10
        end
    end
    f.lines = {}
    for _, line in ipairs(UI.cardLines(key)) do f.lines[#f.lines + 1] = put(line) end
    f.itemRows = f.itemRows or {}
    local used = 0
    f.groups = nil
    if key == "auto" then
        y = y - 6
        f.itemsTitle = put(UI.CARD_ITEMS_TITLE, ns.FIELD_FONT, Th.C.gold)
        f.groups = UI.collectionGroups()
        if #f.groups == 0 then put("目前沒有收集組", ns.LABEL_FONT, Th.C.muted) end
        for _, g in ipairs(f.groups) do
            local st = UI.CARD_RULE_STATE[g.state]
            put(g.title .. (st and ("（" .. st .. "）") or ""), ns.FIELD_FONT, Th.C.title, 4)
            for _, ch in ipairs(g.chapters) do
                put(ch.title, ns.LABEL_FONT, Th.C.sub, 4)
                local cols = UI.cardCols(ch.items, w)
                local colW = math.floor(w / cols)
                for i, it in ipairs(ch.items) do
                    used = used + 1
                    local row = f.itemRows[used]
                    if not row then row = W.itemRow(f, colW - 6, UI.CARD_ROW_H - 2, UI.CARD_ICON); f.itemRows[used] = row end
                    row.setWidth(colW - 6)
                    local col = (i - 1) % cols
                    if col == 0 and i > 1 then y = y - UI.CARD_ROW_H end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", f, "TOPLEFT", pad + col * colW, y)
                    -- GF-UI-N (owner: 「荊棘谷…」 said nothing): the page itself is the name (the
                    -- group and chapter above say whose pages); the item stays in the tooltip.
                    -- GF-009-Q: an item the quest wants more than one of shows 「×7」.
                    row.set(it.itemID, (it.need or 1) > 1 and ("x" .. it.need) or nil, { name = it.label })
                end
                y = y - UI.CARD_ROW_H - 4
            end
        end
    end
    for i = used + 1, #f.itemRows do f.itemRows[i]:Hide() end
    for i = f.gfTextN + 1, #(f.gfTexts or {}) do f.gfTexts[i]:Hide() end
    f:SetSize(UI.CARD_W, -y + W.CARD_PAD)
    return f
end
function UI.openCard(key, owner)
    if not UI.CARD_TITLE[key] then return nil end
    local f = cards[key]
    if not f then
        f = W.flowCard(UI.CARD_NAME[key], UI.CARD_TITLE[key])
        W.closeButton(f)
        if f.SetClampedToScreen then f:SetClampedToScreen(true) end
        W.draggable(f) -- GF-067-A: drag it; next to its button again when opened again
        cards[key] = f
    end
    UI.drawCard(key)
    f:ClearAllPoints()
    if owner then f:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 40) end
    f:Show()
    return f
end
function UI.card(key) return cards[key] end

local function build(p)
    panel = p
    -- GF-UI-H: no title line (it sat under the sub-tab row); see UI.BAR_Y.
    -- GF-067-A: the switches moved to 個人設定 (was GF-FIX-F's two switch rows):
    -- 「自動集料：ON｜手動刊登：ON」, 「個人設定」, and 集料項目 at the right end.
    local SU = ns.SettingsUI
    if SU and SU.hint then
        UI.personalHint = SU.hint(p, SU.supplyState, "supply")
        UI.personalHint.text:SetPoint("TOPLEFT", p, "TOPLEFT", UI.HINT_X, UI.BAR_Y - 6)
        UI.personalHint.text:SetWidth(UI.HINT_W)
        UI.personalHint.button:SetPoint("TOPLEFT", p, "TOPLEFT", UI.HINT_X + UI.HINT_W + 6, UI.BAR_Y)
    end
    local IB = UI.ITEMS_BUTTON
    UI.itemsButton = Th.button(p, IB.text, IB.w, ns.BUTTON_H)
    UI.itemsButton:SetPoint("TOPLEFT", p, "TOPLEFT", UI.SWITCH_RIGHT - IB.w, UI.BAR_Y)
    UI.itemsButton:SetScript("OnClick", function(self) UI.openCard("auto", self) end)
    UI.itemsButton.tip = "自動集料會看哪些物品"
    withTip(UI.itemsButton)
    tabs = Th.tabStrip(p, (function()
        local items = {}
        for _, t in ipairs(UI.TABS) do items[#items + 1] = { key = t.key, text = t.text } end
        return items
    end)(), UI.LIST_X, UI.BAR_Y, function(key) UI.showTab(key) end)
    tabs.select(state.tab)
    UI.tabs = tabs
    postButton = Th.button(p, UI.POST_TEXT, UI.POST_W, ns.BUTTON_H)
    postButton:SetPoint("TOPLEFT", p, "TOPLEFT", UI.POST_X, UI.TOOL_Y)
    UI.postButton = postButton
    postButton:SetScript("OnClick", function() UI.openForm() end)
    -- GF-009-16: the filter row (as 冒險業務's): 搜尋, 種類, 範圍, 收集組. Typing
    -- filters at most UI.SEARCH_DELAY late (ns.coalesce, nothing every frame).
    local FY, FX = UI.FILTER_Y, UI.FILTER_X
    UI.searchLabel = label(p, "搜尋", ns.FIELD_FONT)
    UI.searchLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.searchLabel, FY - 6)
    UI.searchBox = Th.editBox(p, UI.SEARCH_W, ns.BUTTON_H)
    UI.searchBox:SetPoint("TOPLEFT", p, "TOPLEFT", FX.search, FY)
    if UI.searchBox.SetMaxLetters then UI.searchBox:SetMaxLetters(40) end
    UI.searchBox.tip = "物品名或職工名"
    withTip(UI.searchBox)
    UI.searchBox:SetScript("OnTextChanged", function(self)
        self.gfText = ns.str(self:GetText())
        ns.coalesce("supply-search", UI.SEARCH_DELAY, function()
            if panel and panel:IsShown() then UI.setSearch(UI.searchBox.gfText) end
        end)
    end)
    UI.searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    UI.kindLabel = label(p, "種類", ns.FIELD_FONT)
    UI.kindLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.kindLabel, FY - 6)
    UI.kindDrop = W.dropdown(p, UI.KIND_W, function(v) UI.setKind(v) end)
    UI.kindDrop:SetPoint("TOPLEFT", p, "TOPLEFT", FX.kind, FY)
    UI.kindDrop.setItems(UI.KIND_ITEMS.guild); UI.kindDrop.setValue("all")
    UI.kindDrop.tip = UI.KIND_TIP
    withTip(UI.kindDrop)
    UI.scopeLabel = label(p, "範圍", ns.FIELD_FONT)
    UI.scopeLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.scopeLabel, FY - 6)
    UI.scopeDrop = W.dropdown(p, UI.SCOPE_W, function(v) UI.setScope(v) end)
    UI.scopeDrop:SetPoint("TOPLEFT", p, "TOPLEFT", FX.scope, FY)
    UI.scopeDrop.setItems(UI.SCOPE_ITEMS); UI.scopeDrop.setValue("all")
    UI.scopeDrop.tip = UI.SCOPE_TIP
    withTip(UI.scopeDrop)
    -- GF-063-B: 存放地點 on the 刊登 row (UI.PLACE_X), on 調貨看板 only.
    local PX, TY = UI.PLACE_X, UI.TOOL_Y
    UI.placeLabel = label(p, "存放地點", ns.FIELD_FONT)
    UI.placeLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PX.label, TY - 6)
    UI.placeDrop = W.dropdown(p, UI.PLACE_W, function(v) UI.setPlace(v) end)
    UI.placeDrop:SetPoint("TOPLEFT", p, "TOPLEFT", PX.drop, TY)
    UI.placeDrop.setItems(UI.PLACE_ITEMS); UI.placeDrop.setValue("all")
    UI.placeDrop.tip = UI.PLACE_TIP
    withTip(UI.placeDrop)
    -- GF-063-A: 保管人 (GF-063-B: right of 存放地點, while it is 臨時黑箱).
    UI.holderLabel = label(p, "保管人", ns.FIELD_FONT)
    UI.holderLabel:SetPoint("TOPLEFT", p, "TOPLEFT", PX.holderLabel, TY - 6)
    UI.holderDrop = W.dropdown(p, UI.HOLDER_W, function(v) UI.setHolder(v) end)
    UI.holderDrop:SetPoint("TOPLEFT", p, "TOPLEFT", PX.holder, TY)
    UI.holderDrop.setItems({ { value = "all", text = UI.HOLDER_ALL } }); UI.holderDrop.setValue("all")
    UI.holderDrop.tip = UI.HOLDER_TIP
    withTip(UI.holderDrop)
    UI.holderLabel:Hide(); UI.holderDrop:Hide()
    -- GF-UI-F: 收集組 (the collection rules in force; 全部 = no filter).
    groupLabel = label(p, "收集組", ns.FIELD_FONT)
    groupLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.groupLabel, FY - 6)
    groupButton = ns.choiceButton(p, UI.GROUP_W, FX.group, FY, UI.groupOptions,
        function(value) UI.setGroup(value) end, "全部")
    UI.groupLabel, UI.groupButton = groupLabel, groupButton
    -- GF-FIX-I: 類別 (multi-select; drawFilters places it per tab).
    classLabel = label(p, "類別", ns.FIELD_FONT)
    classLabel:SetPoint("TOPLEFT", p, "TOPLEFT", FX.classLabel, FY - 6)
    classButton = ns.multiChoiceButton(p, UI.CLASS_W, FX.class, FY, UI.classOptions,
        function() UI.setClasses(classButton.selected) end, UI.classSummary)
    classButton.gfParent = p
    classButton.refreshText()
    UI.classLabel, UI.classButton = classLabel, classButton
    -- GF-040-A: 部位 and 屬性 on the tab row (UI.ATTR_X).
    local R, AX, BY = ns.Recipes, UI.ATTR_X, UI.BAR_Y
    UI.slotLabel = label(p, R.ATTR_LABEL.slot, ns.FIELD_FONT)
    UI.slotLabel:SetPoint("TOPLEFT", p, "TOPLEFT", AX.slotLabel, BY - 6)
    UI.slotChoice = ns.choiceButton(p, UI.ATTR_W, AX.slot, BY, function() return R.attrOptions("slot") end,
        function(v) UI.setAttr("slot", v) end, R.ATTR_ALL)
    UI.statLabel = label(p, R.ATTR_LABEL.stat, ns.FIELD_FONT)
    UI.statLabel:SetPoint("TOPLEFT", p, "TOPLEFT", AX.statLabel, BY - 6)
    UI.statChoice = ns.choiceButton(p, UI.ATTR_W, AX.stat, BY, function() return R.attrOptions("stat") end,
        function(v) UI.setAttr("stat", v) end, R.ATTR_ALL)
    -- The list's column header: a faint bar, gold names; the quantity right-aligned.
    header = CreateFrame("Frame", nil, p)
    header:SetPoint("TOPLEFT", p, "TOPLEFT", UI.LIST_X, UI.HEAD_Y)
    header:SetSize(UI.LIST_W, UI.HEAD_H)
    Th.headerBar(header)
    header.cells = {}
    -- GF-009-16: 物品 (from the icon on) and the tab's columns (UI.placeCells).
    for i = 1, UI.CELLS + 1 do
        local fs = header:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        fs:SetJustifyH("LEFT")
        fs.gfAlign = "LEFT"
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        header.cells[i] = fs
    end
    header.cells[1].gfHeadX = UI.COL.icon.x
    UI.placeCells(header, header.cells, UI.LIST_W)
    UI.header = header
    -- Empty / loading / stale / error: the shared state panel in the list area.
    statePanel = W.statePanel(p, UI.LIST_W, 120)
    statePanel:SetPoint("TOPLEFT", p, "TOPLEFT", UI.LIST_X, UI.TOP - 24)
    UI.statePanel = statePanel
    -- GF-067-A: every filter off (UI.clearFilters, as a jump does), then the list again.
    UI.emptyClear = ns.OrdersUI.textButton(p, UI.EMPTY_CLEAR, function() UI.clearFilters(); UI.refresh() end)
    UI.emptyClear:SetPoint("TOP", statePanel, "BOTTOM", 0, -4)
    UI.emptyClear:Hide()
    -- A screenshot preview never outlives the page.
    if p.HookScript then p:HookScript("OnHide", function() state.preview = nil end) end
    -- GF-FIX-F: the switch cards go with the page too.
    if p.HookScript then p:HookScript("OnHide", function() for _, f in pairs(cards) do f:Hide() end end) end
    -- GF-009-13: the form and the finder never outlive the page (the window's
    -- X, another module, /gftk); an unsaved form is kept as a draft.
    if p.HookScript then p:HookScript("OnHide", function() UI.closeWithPage() end) end
    -- GF-012-C: 聯絡's custodian menu goes with the page.
    if p.HookScript then p:HookScript("OnHide", function() if ns.BankUI then ns.BankUI.closeContact() end end) end
    -- GF-UI-I: Th.vline's second y counts from the page's bottom; the old call
    -- gave the list's bottom from the top, so the line ran out of the window.
    -- Anchor the top and give the height instead.
    UI.divider = Th.vline(p, UI.DETAIL_X - 16, -UI.HEAD_Y, 0)
    UI.divider:ClearAllPoints()
    UI.divider:SetPoint("TOPLEFT", p, "TOPLEFT", UI.DETAIL_X - 16, UI.HEAD_Y)
    UI.divider:SetHeight(UI.HEAD_Y - (UI.TOP - UI.ROWS * UI.ROW_H))
    -- GF-UI-P: the scroll bars (Widgets.scrollBar) of the list and of the people on the right.
    UI.listBar = W.scrollBar(p, UI.ROWS * UI.ROW_H, function(o) state.offset = o; UI.drawList() end)
    UI.listBar:SetPoint("TOPLEFT", p, "TOPLEFT", UI.LIST_X + UI.LIST_W + UI.BAR_GAP, UI.TOP)
    -- GF-UI-V: the old right column is a small window now, opened by a click on a row.
    local dp = ns.popupWindow(UI.DETAIL_NAME, UI.POP_W, UI.POP_H)
    W.draggable(dp) -- GF-067-A: drag it; next to the row again when another row is opened
    if dp.title and dp.title.SetText then dp.title:SetText(UI.DETAIL_TITLE) end
    dp:Hide()
    UI.detailPop = dp
    if ns.Framework.alsoBehind then ns.Framework.alsoBehind(dp) end
    if p.HookScript then p:HookScript("OnHide", function() dp:Hide() end) end
    UI.detailBar = W.scrollBar(dp, UI.DETAIL_TOP - UI.DETAIL_BOTTOM - UI.MORE_H, function(o)
        state.detailOffset = o
        UI.drawDetail()
    end)
    UI.detailPoint(UI.detailBar, UI.DETAIL_X + UI.DETAIL_W + UI.BAR_GAP, UI.DETAIL_TOP)
    UI.detailBar:Hide()
    detail.icon = dp:CreateTexture(nil, "ARTWORK")
    detail.icon:SetSize(40, 40)
    UI.detailPoint(detail.icon, UI.DETAIL_X, UI.HEAD_Y)
    -- GF-UI-V2: the item's tooltip on the icon, left of the window (never over it).
    detail.iconHit = CreateFrame("Frame", nil, dp)
    detail.iconHit:SetAllPoints(detail.icon)
    if detail.iconHit.EnableMouse then detail.iconHit:EnableMouse(true) end
    detail.iconHit:SetScript("OnEnter", function(self)
        local d = state.selected and state.items[state.selected]
        if not (d and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPRIGHT", dp, "TOPLEFT", -UI.POP_GAP, 0)
        local shown = false
        if d.itemID and type(GameTooltip.SetItemByID) == "function" then shown = pcall(GameTooltip.SetItemByID, GameTooltip, d.itemID) end
        if not shown then GameTooltip:AddLine((Supply.itemLabel(d.itemID))) end
        for _, line in ipairs(d.tip or {}) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
        GameTooltip:Show()
    end)
    detail.iconHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    detail.name = label(dp, "", ns.TITLE_FONT)
    UI.detailPoint(detail.name, UI.DETAIL_X + 50, UI.HEAD_Y - 2)
    detail.name:SetWidth(UI.DETAIL_W - 50)
    if detail.name.SetWordWrap then detail.name:SetWordWrap(false) end
    -- The detail's own column header (成員 / 數量 / 在線 / 時效 / 來源).
    detailHeader = CreateFrame("Frame", nil, dp)
    UI.detailPoint(detailHeader, UI.DETAIL_X, UI.DETAIL_HEAD_Y)
    detailHeader:SetSize(UI.DETAIL_W, UI.HEAD_H)
    Th.headerBar(detailHeader)
    detailHeader.cells = {}
    for i, key in ipairs({ "name", "what", "on", "fresh", "src" }) do
        local fs = detailHeader:CreateFontString(nil, "ARTWORK", ns.FIELD_FONT)
        fs:SetPoint("LEFT", detailHeader, "LEFT", UI.DCOL[key].x, 0)
        fs:SetWidth(UI.DCOL[key].w)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        fs:SetText(UI.DETAIL_HEADINGS[i])
        detailHeader.cells[i] = fs
    end
    detailHeader:Hide()
    UI.detailHeader = detailHeader
    detail.sub = label(dp, "", ns.LABEL_FONT)
    UI.detailPoint(detail.sub, UI.DETAIL_X + 50, UI.HEAD_Y - 26)
    detail.sub:SetWidth(UI.DETAIL_W - 50)
    if detail.sub.SetWordWrap then detail.sub:SetWordWrap(false) end
    -- GF-009-17: 「已送出申領…」 under the people after 申領's 送出.
    detail.said = label(dp, "", ns.LABEL_FONT)
    detail.said:SetWidth(UI.DETAIL_W - 8)
    if detail.said.SetWordWrap then detail.said:SetWordWrap(false) end
    detail.said:Hide()
    -- GF-UI-M: 「還有 N 位」 under the detail rows when not all of them fit.
    detail.more = label(dp, "", ns.DISABLED_FONT)
    UI.detailPoint(detail.more, UI.DETAIL_X + 4, UI.DETAIL_BOTTOM + UI.MORE_H - 2)
    detail.more:Hide()
    local by = UI.TOP - UI.ROWS * UI.ROW_H + 40
    detail.edit = Th.button(dp, "修改", 80, ns.BUTTON_H)
    UI.detailPoint(detail.edit, UI.DETAIL_X, by)
    detail.edit:SetScript("OnClick", function(self) if self.listing then UI.openForm(self.listing) end end)
    detail.renew = Th.button(dp, "續期", 80, ns.BUTTON_H)
    detail.renew:SetPoint("LEFT", detail.edit, "RIGHT", 8, 0)
    detail.renew:SetScript("OnClick", function(self)
        if self.listing then L.renew(self.listing.id); UI.refresh() end
    end)
    detail.renew.tip = "從今天起重新計算有效期"
    withTip(detail.renew)
    detail.finish = Th.button(dp, "結束", 80, ns.BUTTON_H)
    detail.finish:SetPoint("LEFT", detail.renew, "RIGHT", 8, 0)
    detail.finish:SetScript("OnClick", function(self)
        local l = self.listing
        if not l then return end
        W.confirm("結束這筆" .. L.DIRECTION_TEXT[l.direction] .. "？其他職工之後不會再看到它。", function()
            L.finish(l.id, "closed"); UI.refresh()
        end)
    end)
    -- GF-UI-H: 刪除 an ended listing of mine (in place of the three above).
    detail.delete = Th.button(dp, "刪除", 80, ns.BUTTON_H)
    UI.detailPoint(detail.delete, UI.DETAIL_X, by)
    detail.delete:SetScript("OnClick", function(self)
        local l = self.listing
        if not l then return end
        W.confirm("刪除這筆已結束的" .. L.DIRECTION_TEXT[l.direction] .. "？", function()
            UI.deleteListing(l.id)
        end)
    end)
    UI.detail = detail
    listingButtons(nil)
end

---------------------------------------------------------------------------
-- The listing form (one window; ESC and X close it, a click outside does
-- not: it may hold what the player typed). GF-UI-F: with unsaved changes,
-- X / ESC / 取消 first ask with the game's own confirm box (StaticPopup);
-- with none they close at once.
---------------------------------------------------------------------------

local form
local formState = {}
UI.formState = formState

local function formMessage(text) if form then form.msg:SetText(text or "") end end

-- What the form holds now, as one string (compared with the one at opening).
local function formSnapshot()
    if not form then return nil end
    return table.concat({ tostring(formState.direction), tostring(formState.itemID), tostring(formState.category),
        tostring(formState.days), tostring(form.qty:GetText() or ""), tostring(form.note:GetText() or ""),
        tostring(formState.terms), tostring(form.gold:GetText() or ""), tostring(form.silver:GetText() or ""),
        tostring(form.copper:GetText() or "") }, "|")
end
function UI.formDirty()
    return form ~= nil and form:IsShown() and formState.initial ~= nil and formSnapshot() ~= formState.initial
end

-- Close the form; force skips the question (after 放棄, or after saving).
function UI.closeForm(force)
    if not form then return true end
    if not force and UI.formDirty() then UI.askDiscard(); return false end
    formState.initial = nil
    if force then UI.draft = nil end
    form.gfRawHide(form)
    UI.afterFormHide()
    return true
end

---------------------------------------------------------------------------
-- GF-009-13: windows, ESC and drafts. ESC closes the finder, then the form
-- (asking first when it changed), then the window. When the page goes away
-- first (the window's X, another module), the form closes without asking and
-- its contents are kept: the next 「＋刊登」 (or the same 修改) gets them back.
---------------------------------------------------------------------------

function UI.hideTip()
    if GameTooltip and GameTooltip.GetOwner then
        local o = GameTooltip:GetOwner()
        if o and o.gfSupplyTip and GameTooltip.Hide then GameTooltip:Hide() end
    end
end
function UI.afterFormHide()
    local p = UI.picker and UI.picker()
    if p and p:IsShown() then p:Hide() end
    UI.hideTip()
end
local function draftOf()
    return { editingID = formState.editing and formState.editing.id or nil, direction = formState.direction,
        itemID = formState.itemID, bagInfo = formState.bagInfo, days = formState.days,
        qty = form.qty:GetText(), note = form.note:GetText(), itemText = form.itemBox:GetText(),
        pickPos = formState.pickPos, terms = formState.terms,
        gold = form.gold:GetText(), silver = form.silver:GetText(), copper = form.copper:GetText() }
end
function UI.closeWithPage()
    local p = UI.picker and UI.picker()
    if p and p:IsShown() then p:Hide() end
    UI.closeStockNote() -- GF-063-A
    if form and form:IsShown() then
        if UI.formDirty() then UI.draft = draftOf() end
        formState.initial = nil
        form.gfRawHide(form)
    end
    UI.hideTip()
end
local function draftFits(d, listing)
    if not d then return false end
    if listing then return d.editingID == listing.id end
    return d.editingID == nil
end
UI.DRAFT_BACK = "已還原上次沒送出的內容"

-- Where the form and the finder go (UIParent units from the bottom left):
-- the finder right of the form, else left of it; when neither fits, the form
-- moves so both fit side by side; on a screen narrower than both, the finder
-- covers the form's right side. Nothing is placed off screen.
UI.FORM_W, UI.FORM_H, UI.FORM_Y = 600, 570, 40 -- GF-009-14 B: +交易條件, +每個 price row
UI.EDIT_STRATA, UI.FORM_LEVEL, UI.PICK_LEVEL = "DIALOG", 100, 140 -- GF-009-14: IME above edit-box windows
UI.PICK_GAP, UI.SCREEN_EDGE = 4, 8
function UI.layoutPair(sw, sh, fw, fh, pw, ph, formLeft, formTop)
    local E, gap = UI.SCREEN_EDGE, UI.PICK_GAP
    local function clampX(x, w) return math.max(E, math.min(x, sw - w - E)) end
    local function clampTop(t, h) return math.max(math.min(t, sh - E), math.min(sh - E, h + E)) end
    formLeft, formTop = clampX(formLeft, fw), clampTop(formTop, fh)
    local px
    if formLeft + fw + gap + pw <= sw - E then
        px = formLeft + fw + gap
    elseif formLeft - gap - pw >= E then
        px = formLeft - gap - pw
    elseif fw + gap + pw <= sw - 2 * E then
        formLeft = math.floor((sw - (fw + gap + pw)) / 2)
        px = formLeft + fw + gap
    else
        px = clampX(sw - pw - E, pw)
    end
    return formLeft, formTop, px, clampTop(formTop, ph)
end
-- GF-009-14 A: a dragged-to place, kept inside the screen (left, top).
function UI.clampPos(sw, sh, w, h, left, top)
    local E = UI.SCREEN_EDGE
    left = math.max(E, math.min(left, sw - w - E))
    top = math.max(math.min(top, sh - E), math.min(sh - E, h + E))
    return left, top
end
function UI.screenSize()
    local w = UIParent and UIParent.GetWidth and tonumber((UIParent:GetWidth())) or nil
    local h = UIParent and UIParent.GetHeight and tonumber((UIParent:GetHeight())) or nil
    if not w or w <= 0 or not h or h <= 0 then return 1365, 768 end
    return w, h
end
-- The form's left / top: the client's when it has laid the form out, else
-- where we put it.
function UI.formRect(sw, sh)
    local l = form and form.GetLeft and tonumber((form:GetLeft())) or nil
    local t = form and form.GetTop and tonumber((form:GetTop())) or nil
    if l and t then return l, t end
    if UI.formAt then return UI.formAt[1], UI.formAt[2] end
    return (sw - UI.FORM_W) / 2, sh / 2 + UI.FORM_Y + UI.FORM_H / 2
end

local function discardDialog()
    if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then return false end
    if not StaticPopupDialogs[UI.POPUP_DISCARD] then
        StaticPopupDialogs[UI.POPUP_DISCARD] = {
            text = UI.DISCARD_TEXT, button1 = "放棄", button2 = "繼續編輯",
            OnAccept = function() UI.closeForm(true) end,
            -- The form sits in FULLSCREEN_DIALOG: lift the box above it while it is open.
            OnShow = function(self)
                if self and self.SetFrameStrata and self.GetFrameStrata then
                    self.gfOldStrata = self:GetFrameStrata()
                    self:SetFrameStrata("FULLSCREEN_DIALOG")
                    if self.Raise then self:Raise() end
                end
            end,
            OnHide = function(self)
                if self and self.gfOldStrata and self.SetFrameStrata then self:SetFrameStrata(self.gfOldStrata); self.gfOldStrata = nil end
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    return true
end
function UI.askDiscard()
    if discardDialog() then return StaticPopup_Show(UI.POPUP_DISCARD) end
    return W.confirm(UI.DISCARD_TEXT, function() UI.closeForm(true) end)
end

UI.ITEM_TYPE_WAIT = 0.25 -- GF-FIX-F: the same wait as the finder's search
UI.PREVIEW_TEXT = { loading = "物品資料載入中", missing = "找不到這個物品", bad = "請貼物品連結或輸入物品編號",
    timeout = "物品資料逾時，請稍後再試" } -- GF-009-13: timeout / missing / blocked are three messages
-- GF-UI-V (owner 0.16.25: 「類型那一列是空的、無法選擇」): 類型 is never picked
-- (GF-UI-H: read from the item's classID / subclassID, which also gives the
-- listing's category), so the row says so instead of standing empty: grey
-- 「選了物品後自動帶出」 before an item, 「讀取中」 while the item loads.
UI.TYPE_HINT = { none = "選了物品後自動帶出，不用選", loading = "物品資料載入中，稍後自動帶出", unknown = "看不出類型（會列在「其他」）" }
function UI.typeLineFor(pv)
    if not pv then return UI.TYPE_HINT.none, true end
    if pv.typeText and pv.typeText ~= "" then return pv.typeText, false end
    if pv.state == "loading" then return UI.TYPE_HINT.loading, true end
    if pv.state == "missing" or pv.state == "timeout" then return UI.TYPE_HINT.none, true end
    return UI.TYPE_HINT.unknown, true
end
function UI.setTypeLine(pv)
    if not form then return end
    local text, hint = UI.typeLineFor(pv)
    form.typeText:SetText(text)
    if hint then ns.setTextColor(form.typeText, "muted") else form.typeText:SetTextColor(1, 1, 1) end
    form.typeHint = hint
end
local loadToken = 0
local function setFormItem(itemID, bagInfo, waited)
    formState.itemID, formState.bagInfo = itemID, bagInfo
    if not form then return end
    if itemID then
        -- GF-UI-I: a preview that knows the item may still be loading.
        local pv = L.preview(itemID, waited)
        formState.preview = pv.state
        setItemIcon(form.itemIcon, itemID)
        form.itemName:SetText(pv.name or ((pv.state == "missing" or pv.state == "timeout") and UI.PREVIEW_TEXT[pv.state])
            or (Supply.itemLabel(itemID)))
        -- GF-UI-H: the type comes from the item (classID / subclassID), never a pick.
        formState.category = L.categoryFor(pv.info, formState.editing and formState.editing.category or "other")
        UI.setTypeLine(pv)
        local problem = not formState.editing and L.itemProblem(itemID, bagInfo, formState.direction) or nil
        if (pv.state == "missing" or pv.state == "timeout") and not formState.editing then problem = UI.PREVIEW_TEXT[pv.state] end
        formMessage(problem)
        if pv.state == "loading" then
            loadToken = loadToken + 1
            local token = loadToken
            ns.after(L.LOAD_WAIT, function()
                if token == loadToken and formState.itemID == itemID and formState.preview == "loading" then
                    setFormItem(itemID, bagInfo, true)
                end
            end)
        end
    else
        formState.preview = nil
        form.itemIcon:Hide()
        UI.setTypeLine(nil)
        form.itemName:SetText("把物品拖到這裡、按住 Shift 點物品，或從背包選")
    end
end
UI.setFormItem = setFormItem

-- Item data arrived: a form still waiting for its item shows it now.
function UI.formItemInfo()
    -- GF-009-13 fix: a late answer also clears 逾時.
    if form and form:IsShown() and formState.itemID and (formState.preview == "loading" or formState.preview == "timeout") then
        setFormItem(formState.itemID, formState.bagInfo)
    end
end

-- GF-UI-I: a link, item:123 or an ItemID typed as digits.
function UI.formFromText(text)
    local id, kind = L.parseItemInput(text)
    if id then setFormItem(id)
    elseif kind == "bad" and form then formMessage(UI.PREVIEW_TEXT.bad) end
    return id, kind
end

-- Shift-click on an item while the item box has focus (the game puts links
-- into the chat box; we copy the ItemID only).
local hooked = false
local function hookLinks()
    if hooked or type(hooksecurefunc) ~= "function" then return end
    hooked = true
    local function onLink(link)
        if form and form:IsShown() and form.itemBox and form.itemBox.HasFocus and form.itemBox:HasFocus() then
            UI.formFromText(link)
        elseif UI.pickLink then
            UI.pickLink(link)
        end
    end
    if type(ChatEdit_InsertLink) == "function" then pcall(hooksecurefunc, "ChatEdit_InsertLink", onLink) end
    if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.InsertLink) == "function" then
        pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", onLink)
    end
end

-- An item held on the cursor (dragged from the bags or another window). The
-- form's slot and the finder share it (GF-009-13: one resolve path).
local function takeCursorItem()
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, itemID = GetCursorInfo()
    if kind ~= "item" or type(itemID) ~= "number" then return false end
    if type(ClearCursor) == "function" then ClearCursor() end
    setFormItem(itemID)
    return true
end
UI.takeCursorItem = takeCursorItem
-- GF-009-13: 方向 changed: 供應 looks at the bag stacks again.
function UI.formRecheck()
    if form and form:IsShown() and formState.itemID and not formState.editing then
        setFormItem(formState.itemID, formState.bagInfo, formState.preview == "timeout")
    end
end

local function buildForm()
    local f = ns.popupWindow(UI.FORM_NAME, UI.FORM_W, UI.FORM_H)
    -- GF-009-14 (Forever: the 注音 candidate list was hidden under the
    -- finder): windows with edit boxes stay in DIALOG, so the client's IME
    -- candidates draw above them; a high frame level keeps them above the
    -- toolkit window (also DIALOG). Menus and tooltips stay in TOOLTIP.
    f:SetFrameStrata(UI.EDIT_STRATA)
    if f.SetFrameLevel then f:SetFrameLevel(UI.FORM_LEVEL) end
    f:SetPoint("CENTER", UIParent, "CENTER", 0, UI.FORM_Y)
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    W.draggable(f) -- GF-067-A: drag it; back in place when opened again
    f.TitleText:SetText("刊登")
    local x, y = 24, -48
    local function row(text)
        local fs = label(f, text, ns.FIELD_FONT)
        fs:SetPoint("TOPLEFT", f, "TOPLEFT", x, y - 6)
        return fs
    end
    row("方向")
    f.dirs = Th.tabStrip(f, { { key = "need", text = "徵求" }, { key = "offer", text = "供應" } }, 104, y,
        function(key) formState.direction = key; UI.formRecheck() end)
    y = y - 50
    row("物品")
    f.slot = CreateFrame("Button", nil, f)
    f.slot:SetSize(40, 40)
    f.slot:SetPoint("TOPLEFT", f, "TOPLEFT", 104, y + 4)
    Th.border(f.slot, Th.C.line, "BORDER")
    f.itemIcon = f.slot:CreateTexture(nil, "ARTWORK")
    f.itemIcon:SetAllPoints()
    f.slot:SetScript("OnReceiveDrag", takeCursorItem)
    f.slot:SetScript("OnClick", function() if not takeCursorItem() then UI.openPicker() end end)
    f.slot.tip = "拖入物品，或按一下從背包選"
    withTip(f.slot)
    f.itemName = label(f, "", ns.LABEL_FONT)
    f.itemName:SetPoint("LEFT", f.slot, "RIGHT", 10, 0)
    f.itemName:SetWidth(430)
    if f.itemName.SetWordWrap then f.itemName:SetWordWrap(false) end
    y = y - 50
    f.itemBox = Th.editBox(f, 230, 30)
    f.itemBox:SetPoint("TOPLEFT", f, "TOPLEFT", 104, y)
    -- GF-FIX-F (review 低-20): typed digits wait 0.25 s (1, 12, 123 … are not
    -- each asked for); a link (Shift-click, paste) or Enter reads it at once.
    local itemToken = 0
    f.itemBox:SetScript("OnTextChanged", function(self, userInput)
        itemToken = itemToken + 1
        local token, text = itemToken, self:GetText()
        if userInput == false or ns.str(text):find("|Hitem:", 1, true) then UI.formFromText(text); return end
        ns.after(UI.ITEM_TYPE_WAIT, function() if token == itemToken then UI.formFromText(text) end end)
    end)
    f.itemBox:SetScript("OnEnterPressed", function(self)
        itemToken = itemToken + 1
        self:ClearFocus()
        UI.formFromText(self:GetText())
    end)
    f.itemBox.tip = "貼上物品連結或輸入物品編號"
    withTip(f.itemBox)
    f.pick = Th.button(f, "從背包選", 110, ns.BUTTON_H)
    f.pick:SetPoint("LEFT", f.itemBox, "RIGHT", 10, 0)
    f.pick:SetScript("OnClick", function() UI.openPicker("bag") end)
    -- GF-UI-H: 找物品 — every item the client knows (also what is not in my bags).
    f.find = Th.button(f, "找物品", 110, ns.BUTTON_H)
    f.find:SetPoint("LEFT", f.pick, "RIGHT", 8, 0)
    f.find:SetScript("OnClick", function() UI.openPicker("all") end)
    y = y - 50
    -- GF-UI-H: 類型 is read from the item (classID / subclassID); nothing to choose.
    row("類型")
    f.typeText = label(f, "", ns.LABEL_FONT)
    f.typeText:SetPoint("TOPLEFT", f, "TOPLEFT", 104, y - 6)
    f.typeText:SetWidth(460)
    if f.typeText.SetWordWrap then f.typeText:SetWordWrap(false) end
    y = y - 50
    row("數量")
    f.qty = Th.editBox(f, 80, 30)
    f.qty:SetPoint("TOPLEFT", f, "TOPLEFT", 104, y)
    if f.qty.SetNumeric then f.qty:SetNumeric(true) end
    if f.qty.SetMaxLetters then f.qty:SetMaxLetters(3) end
    y = y - 50
    -- GF-009-14 B: 交易條件 (面議 for a new listing); only 訂價 opens the price.
    row("交易條件")
    local terms = {}
    for _, t in ipairs(L.TERMS) do terms[#terms + 1] = { key = t.key, text = t.text, w = 76 } end
    f.terms = Th.tabStrip(f, terms, 104, y, function(key) UI.setFormTerms(key) end)
    y = y - 50
    f.priceRow = CreateFrame("Frame", nil, f)
    f.priceRow:SetPoint("TOPLEFT", f, "TOPLEFT", 24, y)
    f.priceRow:SetSize(552, 34)
    local pr = f.priceRow
    pr.label = label(pr, "價格", ns.FIELD_FONT)
    pr.label:SetPoint("TOPLEFT", pr, "TOPLEFT", 0, -6)
    pr.each = label(pr, "每個", ns.LABEL_FONT)
    pr.each:SetPoint("TOPLEFT", pr, "TOPLEFT", 80, -6)
    local px = 124
    local function coin(w, letters, unit)
        local box = Th.editBox(pr, w, 30)
        box:SetPoint("TOPLEFT", pr, "TOPLEFT", px, 0)
        if box.SetNumeric then box:SetNumeric(true) end
        if box.SetMaxLetters then box:SetMaxLetters(letters) end
        local u = label(pr, unit, ns.LABEL_FONT)
        u:SetPoint("LEFT", box, "RIGHT", 4, 0)
        px = px + w + 30
        return box
    end
    f.gold = coin(80, 6, "金")
    f.silver = coin(44, 2, "銀")
    f.copper = coin(44, 2, "銅")
    pr.hint = label(pr, "", ns.DISABLED_FONT)
    pr.hint:SetPoint("TOPLEFT", pr, "TOPLEFT", px + 4, -6)
    pr.hint:SetText(UI.PRICE_HINT_TEXT)
    f.priceRow:Hide()
    y = y - 50
    row("有效期")
    local days = {}
    for _, d in ipairs(L.DAYS) do days[#days + 1] = { key = d, text = d .. " 天", w = 76 } end
    f.days = Th.tabStrip(f, days, 104, y, function(key) formState.days = key end)
    y = y - 50
    row("備註")
    f.note = Th.editBox(f, 460, 30)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 104, y)
    if f.note.SetMaxLetters then f.note:SetMaxLetters(L.NOTE_MAX) end
    f.note.tip = "選填，最多 " .. L.NOTE_MAX .. " 字，例如想交換的東西"
    withTip(f.note)
    y = y - 44
    f.msg = label(f, "", ns.FIELD_FONT)
    f.msg:SetPoint("TOPLEFT", f, "TOPLEFT", 24, y)
    f.msg:SetWidth(552)
    f.save = Th.button(f, "刊登", 110, ns.BUTTON_H)
    -- GF-UI-K, GF-072-A (D-041 rule 1): 刊登 left, 取消 on the right (as the game's boxes).
    f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -138, 16)
    f.save:SetScript("OnClick", function() UI.submitForm() end)
    f.cancel = Th.button(f, "取消", 110, ns.BUTTON_H)
    f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16)
    f.cancel:SetScript("OnClick", function() UI.closeForm() end)
    f:Hide()
    -- X and ESC (ns.escape) both call f:Hide(): ask first when something changed.
    f.gfRawHide = f.Hide
    f.Hide = function(self) return UI.closeForm() end
    form = f
    hookLinks()
    return f
end

-- listing: edit that one (direction and item stay); nil: a new one.
-- GF-UI-F: an open form with unsaved changes is kept (force replaces it).
function UI.openForm(listing, force)
    if not Supply.manualOn() then return false end
    if not force and UI.formDirty() then
        if form.Raise then form:Raise() end
        return false
    end
    local f = form or buildForm()
    for k in pairs(formState) do formState[k] = nil end
    formState.editing = listing
    formState.direction = listing and listing.direction or "need"
    formState.category = listing and listing.category or "other"
    formState.days = listing and listing.days or L.DEFAULT_DAYS
    f.TitleText:SetText(listing and "修改刊登" or "刊登")
    f.save:SetText(listing and "儲存" or "刊登")
    f.dirs.select(formState.direction)
    f.days.select(formState.days)
    f.itemBox:SetText("")
    f.qty:SetText(tostring(listing and listing.quantity or 1))
    f.note:SetText(listing and listing.note or "")
    -- GF-009-14 B: a new listing 面議; an old one keeps its terms (or none: 未標示).
    UI.setFormTerms(listing and listing.terms or (not listing and L.DEFAULT_TERMS) or nil, listing and listing.price or nil)
    UI.formScope(listing) -- GF-035-C
    W.setEnabled(f.pick, listing == nil)
    W.setEnabled(f.find, listing == nil)
    for _, b in ipairs(f.dirs.buttons) do W.setEnabled(b, listing == nil) end
    if listing then f.itemBox:Hide() else f.itemBox:Show() end
    setFormItem(listing and listing.itemID or nil)
    formMessage("")
    -- GF-009-13: back in the middle (the finder may have moved it aside).
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, UI.FORM_Y)
    UI.formAt = nil
    f:Show()
    formState.initial = formSnapshot()
    -- GF-009-13: what was in it when the page closed comes back (still unsaved).
    local d = UI.draft
    if not force and draftFits(d, listing) then
        UI.draft = nil
        formState.direction, formState.days = d.direction, d.days
        f.dirs.select(d.direction)
        f.days.select(d.days)
        f.qty:SetText(d.qty or "")
        f.note:SetText(d.note or "")
        if not listing then f.itemBox:SetText(d.itemText or "") end
        setFormItem(d.itemID, d.bagInfo)
        formState.pickPos = d.pickPos
        UI.setFormTerms(d.terms, nil)
        f.gold:SetText(d.gold or ""); f.silver:SetText(d.silver or ""); f.copper:SetText(d.copper or "")
        if (f.msg:GetText() or "") == "" then formMessage(UI.DRAFT_BACK) end
    end
    return true
end

-- GF-009-10 「尋找圖紙」: a new listing with the item filled in (方向 徵求,
-- 數量 1, the rest as for 刊登); nothing is sent until the player presses 刊登.
-- category: the type until the client has the item (then its class decides).
-- An open form with unsaved changes is kept: false, "busy".
function UI.prefill(itemID, category)
    if not Supply.manualOn() then return false, "off" end
    if UI.formDirty() then
        if form.Raise then form:Raise() end
        return false, "busy"
    end
    if not UI.openForm(nil, true) then return false, "off" end
    setFormItem(itemID)
    if category and formState.category == "other" then formState.category = category end
    formState.initial = formSnapshot() -- filled in by us: closing it asks nothing
    return true
end

function UI.submitForm()
    if not form then return nil end
    local price, priceWhy
    if formState.terms == "price" then price, priceWhy = UI.formPrice() end
    if priceWhy then formMessage(priceWhy); return nil, priceWhy end
    local fields = { direction = formState.direction, itemID = formState.itemID, bagInfo = formState.bagInfo,
        category = formState.category, quantity = tonumber(form.qty:GetText()), days = formState.days,
        note = form.note:GetText(), terms = formState.terms, price = price, scope = formState.scope }
    local l, why, dup
    if formState.editing then l, why = L.update(formState.editing.id, fields)
    else l, why, dup = L.create(fields) end
    if not l then
        formMessage(why)
        if dup then
            -- An active listing of the same item: edit that one instead.
            ns.after(0, function() UI.openForm(dup, true); formMessage(why) end)
        end
        return nil, why
    end
    UI.closeForm(true)
    if not formState.editing then state.tab = "mine"; if tabs then tabs.select("mine") end end
    UI.refresh()
    return l
end

function UI.form() return form end

-- GF-035-C: 範圍 (只在公會內／不限定) on the 方向 row, right of 徵求／供應,
-- only while cross-guild is on (made the first time; hidden when off). A
-- new listing starts from the setting (XG.defaultScope("L")); an edited
-- one shows its own. Without a guild only 不限定.
UI.FORM_SCOPE_X, UI.FORM_SCOPE_Y = 290, -48
function UI.formScope(listing)
    if not form then return end
    local on = L.xgOn and L.xgOn()
    if not on then
        formState.scope = nil
        if form.scope then form.scopeLabel:Hide(); for _, b in ipairs(form.scope.buttons) do b:Hide() end end
        return
    end
    if not form.scope then
        form.scopeLabel = label(form, "範圍", ns.FIELD_FONT)
        form.scopeLabel:SetPoint("TOPLEFT", form, "TOPLEFT", UI.FORM_SCOPE_X, UI.FORM_SCOPE_Y - 6)
        form.scope = Th.tabStrip(form, { { key = "g", text = L.SCOPE_TEXT.g }, { key = "x", text = L.SCOPE_TEXT.x } },
            UI.FORM_SCOPE_X + 50, UI.FORM_SCOPE_Y, function(key) formState.scope = key end)
        form.scope.buttons[2].tip = "公會外裝了工具箱的人也看得到（物品、數量、交易條件、備註）"
        withTip(form.scope.buttons[2])
    end
    form.scopeLabel:Show()
    for _, b in ipairs(form.scope.buttons) do b:Show() end
    local scope = listing and L.scopeOf(listing) or L.scopeFor(nil)
    if L.noGuild() then scope = "x" end
    formState.scope = scope
    form.scope.select(scope)
    W.setEnabled(form.scope.buttons[1], not L.noGuild())
end

-- GF-009-14 B: the form's 交易條件 and price (gold / silver / copper, per item).
UI.PRICE_HINT = { offer = "我的開價", need = "我願意付" }
UI.PRICE_HINT_TEXT = "供應＝開價，徵求＝願付"
UI.SILVER_MAX_TEXT = "銀和銅各最多 99"
function UI.setFormTerms(key, price)
    formState.terms = key
    if not form then return end
    form.terms.select(key)
    if price ~= nil then
        price = math.floor(tonumber(price) or 0)
        local g, s, c = math.floor(price / 10000), math.floor(price / 100) % 100, price % 100
        form.gold:SetText(g > 0 and tostring(g) or ""); form.silver:SetText(s > 0 and tostring(s) or "")
        form.copper:SetText(c > 0 and tostring(c) or "")
    elseif key ~= "price" then
        form.gold:SetText(""); form.silver:SetText(""); form.copper:SetText("")
    end
    if key == "price" then form.priceRow:Show() else form.priceRow:Hide() end
end
-- Copper per item from the three boxes, or nil and why (empty: nil).
function UI.formPrice()
    if not form then return nil end
    local function n(box) return tonumber(box:GetText() or "") or 0 end
    local g, s, c = n(form.gold), n(form.silver), n(form.copper)
    if s > 99 or c > 99 then return nil, UI.SILVER_MAX_TEXT end
    local total = g * 10000 + s * 100 + c
    if total <= 0 then return nil, "訂價請填每個的價格" end
    if total > L.PRICE_MAX then return nil, "每個最多 " .. L.priceText(L.PRICE_MAX) end
    return total
end

---------------------------------------------------------------------------
-- The item picker (GF-009-14: a window: ESC, X, a pick or closing the form close it).
-- GF-UI-H: two sources: 背包 (unbound bag items, as before) and 全部 (every
-- item the client knows: L.catalog); a name / ItemID search; 類型 and 子類
-- filters from the item's classID / subclassID. Untradeable items are never
-- in the list.
---------------------------------------------------------------------------

local picker
UI.PICK_ROWS = 10
UI.PICK_W = 500
function UI.pickHeight() return UI.PICK_ROWS * 40 + 160 end
UI.PICK_BAR_W = 22   -- GF-009-14 A: the scroll bar right of the rows
UI.PICK_TITLE = "找物品" -- one title for both sources
UI.PICK_DRAG_H = 34
UI.PICK_SOURCES = { { key = "bag", text = "背包", w = 80 }, { key = "all", text = "全部", w = 80 } }
UI.PICK_EMPTY = { bag = "背包裡沒有可交易的物品", all = "找不到可交易的物品" }
-- GF-009-12: 全部 with a damaged catalog file (links, IDs and drops still work).
UI.PICK_NO_CATALOG = "沒有物品目錄"
UI.PICK_POS = "%d-%d／共 %d"
UI.PICK_COL = { icon = 2, name = 42, nameW = 230, type = 280, typeW = 140 }
UI.PICK_FILTER = { searchLabel = 12, search = 56, searchW = 150, class = 216, sub = 356, filterW = 130 }
local pickState = { offset = 0, items = {}, base = {}, source = "bag", text = "", class = nil, subclass = nil }
UI.pickState = pickState

local function pickFiltered()
    local out = {}
    for _, e in ipairs(pickState.base) do
        local c, s = L.rowKind(e)
        if (pickState.class == nil or c == pickState.class)
            and (pickState.subclass == nil or s == pickState.subclass) then
            out[#out + 1] = e
        end
    end
    return out
end

local function drawPicker()
    if not picker then return end
    pickState.items = pickFiltered()
    pickState.offset = math.max(0, math.min(pickState.offset, #pickState.items - UI.PICK_ROWS))
    for i = 1, UI.PICK_ROWS do
        local b = picker.rows[i]
        local it = pickState.items[pickState.offset + i]
        if it then
            -- GF-009-12: catalog rows show the catalog's name and icon until
            -- the client knows the item (no server request per row).
            if not (it.info.icon and ns.Icons.set(b.icon, it.info.icon)) then setItemIcon(b.icon, it.itemID) end
            if b.icon.SetTexCoord then b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
            b.icon:Show()
            b.name:SetText(it.info.name or (Supply.itemLabel(it.itemID)))
            b.kind:SetText(L.typeText(it.info))
            b.count:SetText(it.count and ("x" .. it.count) or "")
            b.item = it
            b:Show()
        else
            b.item = nil
            b:Hide()
        end
    end
    local empty = UI.PICK_EMPTY[pickState.source] or ""
    local Cat = ns.SupplyCatalog
    local catStatus = Cat and Cat.status()
    if pickState.source == "all" and catStatus == "bad" then empty = UI.PICK_NO_CATALOG end
    picker.empty:SetText(#pickState.items == 0 and empty or "")
    picker.pos:SetText(UI.pickPosText())
    UI.syncPickBar()
    picker.sources.select(pickState.source)
    picker.class.value, picker.sub.value = pickState.class, pickState.subclass
    picker.class.refreshText(); picker.sub.refreshText()
    W.setEnabled(picker.sub, pickState.class ~= nil)
end

-- GF-009-14 A: the scroll bar follows the list (the wheel, the arrows, a
-- new search); dragging its thumb only moves the offset, the 10 rows are
-- reused.
local syncing = false
function UI.pickMaxOffset() return math.max(0, #pickState.items - UI.PICK_ROWS) end
function UI.syncPickBar()
    local bar = picker and picker.bar
    if not bar then return end
    local max = UI.pickMaxOffset()
    syncing = true
    bar:SetMinMaxValues(0, max)
    bar:SetValue(pickState.offset)
    syncing = false
    bar.gfMax, bar.gfValue = max, pickState.offset
    W.setEnabled(picker.up, pickState.offset > 0)
    W.setEnabled(picker.down, pickState.offset < max)
    if max == 0 then bar:Hide() else bar:Show() end
end
function UI.pickScrollTo(offset)
    offset = math.max(0, math.min(UI.pickMaxOffset(), math.floor((tonumber(offset) or 0) + 0.5)))
    if offset == pickState.offset then UI.syncPickBar(); return offset end
    pickState.offset = offset
    drawPicker()
    return offset
end
function UI.pickScrollBy(rows) return UI.pickScrollTo(pickState.offset + rows) end
function UI.pickBarChanged(value)
    if syncing then return end
    UI.pickScrollTo(value)
end

-- GF-009-14 A: where the player dragged the finder (kept for this draft).
function UI.pickRemember()
    if not picker then return nil end
    local l = picker.GetLeft and tonumber((picker:GetLeft())) or nil
    local t = picker.GetTop and tonumber((picker:GetTop())) or nil
    if not (l and t) then return nil end
    formState.pickPos = { l, t }
    UI.pickAt = { l, t }
    return formState.pickPos
end

-- 「1-10／共 5414」: which rows are shown (the list is never cut short).
function UI.pickPosText()
    local n = #pickState.items
    if n == 0 then return "" end
    return string.format(UI.PICK_POS, pickState.offset + 1, math.min(n, pickState.offset + UI.PICK_ROWS), n)
end

-- Read the list again (source or search changed); the class filter stays
-- while it still has items.
function UI.pickReload()
    local Cat = ns.SupplyCatalog
    local t0 = Cat and Cat.clock()
    pickState.base = L.catalog({ source = pickState.source, text = pickState.text })
    local hasClass = false
    for _, c in ipairs(L.catalogClasses(pickState.base)) do if c.value == pickState.class then hasClass = true end end
    if not hasClass then pickState.class, pickState.subclass = nil, nil end
    drawPicker()
    if t0 and pickState.source == "all" then Cat.noteList(Cat.clock() - t0) end
    return pickState.items
end

function UI.pickSource(key)
    pickState.source, pickState.offset = key == "all" and "all" or "bag", 0
    return UI.pickReload()
end
function UI.pickSearch(text)
    pickState.text, pickState.offset = ns.str(text), 0
    if picker and picker.search and picker.search:GetText() ~= pickState.text then picker.search:SetText(pickState.text) end
    return UI.pickReload()
end
function UI.pickClass(classID)
    pickState.class, pickState.subclass, pickState.offset = classID, nil, 0
    drawPicker()
    return pickState.items
end
function UI.pickSubclass(subclassID)
    pickState.subclass, pickState.offset = subclassID, 0
    drawPicker()
    return pickState.items
end
UI.PICK_ID_LINE = "物品編號 %d"
-- GF-009-12: the item on the cursor (bags, or any game window that can put an
-- item on the cursor) into the form, the same path as 拖到物品欄.
function UI.pickDrop()
    if not takeCursorItem() then return false end
    if picker then picker:Hide() end
    return true
end

-- Row i of the visible list into the form.
function UI.pickChoose(i)
    local it = pickState.items[pickState.offset + i]
    if not it then return false end
    -- GF-009-13: no made-up bag info; 供應 checks the real bag stacks.
    setFormItem(it.itemID, it.bag and { isBound = false } or nil)
    if picker then picker:Hide() end
    return true
end

local searchToken = 0
local function buildPicker()
    local f = CreateFrame("Frame", UI.PICKER_NAME, UIParent)
    f:SetSize(UI.PICK_W, UI.pickHeight())
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    if f.HookScript then f:HookScript("OnHide", function() UI.hideTip() end) end
    -- GF-009-14: DIALOG, not TOOLTIP (the IME candidates were hidden under
    -- it); above the form; the filters' drop-down lists (TOOLTIP) stay above.
    f:SetFrameStrata(UI.EDIT_STRATA)
    if f.SetFrameLevel then f:SetFrameLevel(UI.PICK_LEVEL) end
    if f.SetToplevel then f:SetToplevel(true) end
    Th.panel(f)
    f:EnableMouse(true)
    f.title = label(f, UI.PICK_TITLE, ns.FIELD_FONT)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    -- GF-009-14 A: drag by the title bar; the client keeps it on screen
    -- (SetClampedToScreen); not saved in the game's layout file.
    if f.SetMovable then f:SetMovable(true) end
    f.drag = CreateFrame("Frame", nil, f)
    f.drag:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.drag:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(Th.CLOSE_SIZE or 28) - 4, 0)
    f.drag:SetHeight(UI.PICK_DRAG_H)
    f.drag:EnableMouse(true)
    if f.drag.RegisterForDrag then f.drag:RegisterForDrag("LeftButton") end
    f.drag:SetScript("OnDragStart", function() if f.StartMoving then f:StartMoving() end end)
    f.drag:SetScript("OnDragStop", function()
        if f.StopMovingOrSizing then f:StopMovingOrSizing() end
        if f.SetUserPlaced then f:SetUserPlaced(false) end
        UI.pickRemember()
    end)
    f.close = Th.closeButton(f)
    f.sources = Th.tabStrip(f, UI.PICK_SOURCES, 12, -40, function(key) UI.pickSource(key) end)
    local P = UI.PICK_FILTER
    f.searchLabel = label(f, "搜尋", ns.FIELD_FONT)
    f.searchLabel:SetPoint("TOPLEFT", f, "TOPLEFT", P.searchLabel, -86)
    f.search = Th.editBox(f, P.searchW, 30)
    f.search:SetPoint("TOPLEFT", f, "TOPLEFT", P.search, -80)
    f.search.tip = "名字或物品編號"
    withTip(f.search)
    f.search:SetScript("OnTextChanged", function(self)
        searchToken = searchToken + 1
        local token, text = searchToken, self:GetText()
        ns.after(0.25, function() if token == searchToken and text ~= pickState.text then UI.pickSearch(text) end end)
    end)
    f.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.search:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI.pickSearch(self:GetText()) end)
    f.class = ns.choiceButton(f, P.filterW, P.class, -80, function()
        local list = { { value = nil, text = "全部類型" } }
        for _, c in ipairs(L.catalogClasses(pickState.base)) do list[#list + 1] = c end
        return list
    end, function(value) UI.pickClass(value) end, "全部類型")
    f.sub = ns.choiceButton(f, P.filterW, P.sub, -80, function()
        local list = { { value = nil, text = "全部子類" } }
        for _, c in ipairs(L.catalogSubclasses(pickState.base, pickState.class)) do list[#list + 1] = c end
        return list
    end, function(value) UI.pickSubclass(value) end, "全部子類")
    f.empty = label(f, "", ns.LABEL_FONT)
    f.empty:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -126)
    f.pos = label(f, "", ns.DISABLED_FONT)
    f.pos:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 12)
    -- GF-009-12: an item dropped on the finder is chosen like a row.
    f:SetScript("OnReceiveDrag", function() UI.pickDrop() end)
    -- GF-009-14 A: a scroll bar like the game's (arrows, a thumb to drag),
    -- right of the rows; the wheel anywhere on the finder scrolls too.
    local rowsTop, rowsH = -120, UI.PICK_ROWS * 40
    local function arrow(dir, y)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(18, 18)
        b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, y)
        local base = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. dir .. "Button-"
        if b.SetNormalTexture then
            b:SetNormalTexture(base .. "Up"); b:SetPushedTexture(base .. "Down")
            b:SetDisabledTexture(base .. "Disabled"); b:SetHighlightTexture(base .. "Highlight")
        end
        return b
    end
    f.up = arrow("Up", rowsTop)
    f.up:SetScript("OnClick", function() UI.pickScrollBy(-1) end)
    f.down = arrow("Down", rowsTop - rowsH + 18)
    f.down:SetScript("OnClick", function() UI.pickScrollBy(1) end)
    f.bar = CreateFrame("Slider", nil, f)
    f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -9, rowsTop - 18)
    f.bar:SetSize(16, rowsH - 36)
    if f.bar.SetOrientation then f.bar:SetOrientation("VERTICAL") end
    if f.bar.SetThumbTexture then f.bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob") end
    if f.bar.SetValueStep then f.bar:SetValueStep(1) end
    if f.bar.SetObeyStepOnDrag then f.bar:SetObeyStepOnDrag(true) end
    f.bar.track = f.bar:CreateTexture(nil, "BACKGROUND")
    f.bar.track:SetAllPoints()
    f.bar.track:SetColorTexture(0, 0, 0, 0.35)
    f.bar:SetMinMaxValues(0, 0)
    f.bar:SetValue(0)
    f.bar:SetScript("OnValueChanged", function(_, value) UI.pickBarChanged(value) end)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    f:SetScript("OnMouseWheel", function(_, delta) UI.pickScrollBy(-delta) end)
    f.rows = {}
    local C = UI.PICK_COL
    for i = 1, UI.PICK_ROWS do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(UI.PICK_W - 24 - UI.PICK_BAR_W, 38)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -120 - (i - 1) * 40)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(32, 32)
        b.icon:SetPoint("LEFT", b, "LEFT", C.icon, 0)
        b.name = label(b, "", ns.LABEL_FONT)
        b.name:SetPoint("LEFT", b, "LEFT", C.name, 0)
        b.name:SetWidth(C.nameW)
        if b.name.SetWordWrap then b.name:SetWordWrap(false) end
        b.kind = label(b, "", ns.DISABLED_FONT)
        b.kind:SetPoint("LEFT", b, "LEFT", C.type, 0)
        b.kind:SetWidth(C.typeW)
        if b.kind.SetWordWrap then b.kind:SetWordWrap(false) end
        b.count = label(b, "", ns.LABEL_FONT)
        b.count:SetPoint("RIGHT", b, "RIGHT", -6, 0)
        b:SetScript("OnClick", function() UI.pickChoose(i) end)
        b:SetScript("OnEnter", function(self)
            if self.item then itemTooltip(self, self.item.itemID, { string.format(UI.PICK_ID_LINE, self.item.itemID) }) end
        end)
        b:SetScript("OnReceiveDrag", function() UI.pickDrop() end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        if b.EnableMouseWheel then b:EnableMouseWheel(true) end
        b:SetScript("OnMouseWheel", function(_, delta) UI.pickScrollBy(-delta) end)
        f.rows[i] = b
    end
    f:Hide()
    -- GF-009-14: a window (above the form for ESC), not a menu: no
    -- click-outside layer (TOOLTIP) over it. ESC, X, a pick or closing the
    -- form close it.
    ns.escRegister(f, ns.ESC_LEVEL.popup)
    picker = f
    return f
end

-- source: "bag" (從背包選, the default) or "all" (找物品).
function UI.openPicker(source)
    if not picker then buildPicker() end
    picker:ClearAllPoints()
    -- GF-009-13: placed from the screen size, so it never runs off a narrow
    -- screen or a large UI scale (UI.layoutPair).
    local sw, sh = UI.screenSize()
    local ph = UI.pickHeight()
    if form and form:IsShown() and formState.pickPos then
        -- GF-009-14 A: dragged before in this draft: there (still on screen).
        local px, pt = UI.clampPos(sw, sh, UI.PICK_W, ph, formState.pickPos[1], formState.pickPos[2])
        picker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", px, pt)
        UI.pickAt = { px, pt }
    elseif form and form:IsShown() then
        local fl, ft = UI.formRect(sw, sh)
        local nl, nt, px, pt = UI.layoutPair(sw, sh, UI.FORM_W, UI.FORM_H, UI.PICK_W, ph, fl, ft)
        if math.abs(nl - fl) > 0.5 or math.abs(nt - ft) > 0.5 then
            form:ClearAllPoints()
            form:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", nl, nt)
            UI.formAt = { nl, nt }
        end
        picker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", px, pt)
        UI.pickAt = { px, pt }
    else
        picker:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        UI.pickAt = { (sw - UI.PICK_W) / 2, (sh + ph) / 2 }
    end
    pickState.source = source == "all" and "all" or "bag"
    pickState.text, pickState.class, pickState.subclass, pickState.offset = "", nil, nil, 0
    L.forgetBags() -- GF-FIX-F: a fresh bag read per opening (then kept until the bags change)
    picker.search:SetText("")
    picker.title:SetText(UI.PICK_TITLE) -- GF-009-14 A: always 找物品 (背包 / 全部 are the tabs)
    UI.pickReload()
    picker:Show()
    return picker
end
function UI.picker() return picker end
-- GF-009-12: Shift-click on an item while the finder's search box has focus:
-- the link goes into the search (one row: that item).
function UI.pickLink(link)
    if not (picker and picker:IsShown() and picker.search.HasFocus and picker.search:HasFocus()) then return false end
    if not L.itemFromText(link) then return false end
    picker.search:SetText(link)
    UI.pickSearch(link)
    return true
end
-- Item data arrived: the open picker shows the newly known items (once per half second).
function UI.pickerItemInfo()
    if picker and picker:IsShown() then UI.pickReload() end
end
local pickTimer = false
function UI.pickerItemInfoSoon()
    if pickTimer or not (picker and picker:IsShown()) then return end
    pickTimer = true
    ns.after(0.5, function() pickTimer = false; UI.pickerItemInfo() end)
end

---------------------------------------------------------------------------

Supply.onChanged = UI.refreshSoon
-- GF-FIX-F (review 中-16): only answers to the toolkit's own requests come
-- here (Widgets.lua drops the rest). The rows on screen with that item are
-- drawn again at once; the lists are read again (the item may now be hidden
-- or shown) only where the item is in them.
local function hasItem(list, id, n)
    for i = 1, math.min(#list, n or #list) do
        local e = list[i]
        if e and e.itemID == id then return true end
    end
    return false
end
function UI.itemArrived(itemID)
    local id = tonumber(itemID)
    if panel and ns.Framework.isModuleShown(UI.ID) and id then
        local shownRows = {}
        for i = 1, UI.ROWS do shownRows[i] = state.items[state.offset + i] end
        if hasItem(shownRows, id) then UI.drawList(); UI.drawDetail() end
        if hasItem(state.items, id) then UI.refreshSoon() end
    end
    if picker and picker:IsShown() then
        local shownRows = {}
        for i = 1, UI.PICK_ROWS do shownRows[i] = pickState.items[pickState.offset + i] end
        if id == nil or hasItem(shownRows, id) then drawPicker() end
        UI.pickerItemInfoSoon()
    end
    UI.formItemInfo()
end
Supply.onItemInfo = function(itemID) UI.itemArrived(itemID) end
ns.Share.onUpdate(function() Supply.invalidate(); UI.refreshSoon() end)

local regen = CreateFrame("Frame")
pcall(regen.RegisterEvent, regen, "PLAYER_REGEN_ENABLED")
pcall(regen.RegisterEvent, regen, "ADDON_LOADED")
-- GF-UI-F (MANUAL §3uif): /gftk supply state <empty|loading|stale|error|off>
-- opens the page showing that state, for the owner's screenshots. Init.lua
-- sets the slash handler while loading; it is wrapped once all files are in.
local slashWrapped = false
function UI.command(rest)
    local kind = ns.str(rest):match("^state%s*(%a*)")
    if not kind then return false end
    ns.Framework.open(UI.ID)
    if not UI.previewState(kind:lower()) then ns.say("/gftk supply state empty｜loading｜stale｜error｜off") end
    return true
end
local function wrapSlash()
    if slashWrapped or type(SlashCmdList) ~= "table" or type(SlashCmdList.GREENFANGTOOLKIT) ~= "function" then return end
    slashWrapped = true
    local orig = SlashCmdList.GREENFANGTOOLKIT
    SlashCmdList.GREENFANGTOOLKIT = function(msg, ...)
        local rest = ns.str(msg):gsub("^%s+", ""):match("^[Ss][Uu][Pp][Pp][Ll][Yy]%s+(.+)$")
        if rest and UI.command(rest) then return end
        return orig(msg, ...)
    end
end
regen:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == "GreenFangToolkit" then wrapSlash() end
        return
    end
    ns.after(0, function() if UI.pending then UI.refreshSoon() end end)
end)

-- GF-026-A: without a guild the page shows its one sentence (noGuild).
-- GF-035-C (D-030 補充: 沒公會的人看得到所有「不限定」的單): while cross-guild
-- is on, the page opens without a guild too (outside listings, my own in
-- db.xg.own.L). Off, def.noGuild reads "supply" as before.
UI.NO_GUILD = "supply"
function UI.noGuildKey()
    if L.xgOn and L.xgOn() then return nil end
    return UI.NO_GUILD
end
UI.def = setmetatable({
    id = UI.ID,
    flow = "supply", -- GF-UI-AB: 流程 in the sub-tab row (FlowText.lua)
    title = "調貨所", -- GF-026-A3: the theme's name (Themes.lua) replaces it
    short = "調貨",
    group = "logistics", -- 物資調度 (GF-UI-E places it)
    order = 16,
    create = build,
    show = UI.refresh,
}, { __index = function(_, k) if k == "noGuild" then return UI.noGuildKey() end end })
ns.Framework.register(UI.def)

-- 0.16.0 (spec v2.0 §5.1, §7.1): 職工檔案「個人需求」opens this page on 我的刊登
-- (the same records; nothing is copied into the personnel file).
if ns.Profile and ns.Profile.setNeedsProvider then
    ns.Profile.setNeedsProvider({
        open = function()
            ns.Framework.open(UI.ID)
            UI.setTab("mine")
        end,
    })
end
