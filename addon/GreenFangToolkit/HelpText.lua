-- HelpText (GF-UI-R): every word of the 「說明」 mode in one place (H.TEXT:
-- key -> { 名稱, 一兩句白話：做什麼用 }), then each page's parts (H.register:
-- which frame, which words) and the pop-ups that have the button (H.POPUP).
-- Change a sentence here only; Help.lua draws them. Glyphs: only what the
-- game font has (no arrows or other symbols).

local _, ns = ...
local H = ns.Help
local F = ns.Framework

---------------------------------------------------------------------------
-- The words
---------------------------------------------------------------------------

-- GF-018-E: the archive's cap as words (「4 萬筆」), from GuildBank.ARCHIVE_MAX.
local function bankMax()
    local GB = ns.GuildBank
    return (GB and GB.countText and GB.ARCHIVE_MAX) and GB.countText(GB.ARCHIVE_MAX) or "4 萬筆"
end

H.TEXT = {
    -- The main window (every page)
    nav = { "主入口", "左邊六個主入口，按一下換到那一類業務；最下面的「事務設定」打開同步與診斷。" },
    subtabs = { "分頁", "同一個入口底下的幾頁，金色的是現在這一頁。" },
    version = { "版本", "目前裝的工具箱版本；字的顏色就是同步狀態（綠色＝正常記錄中），滑鼠移上去看說明，按一下打開「同步與診斷」。" },
    flow = { "流程", "委託訂單、調貨看板、臨時黑箱才有：一張卡列出每一步誰要按什麼；標【手動】的要有人按或自己做，標【自動】的是工具箱自己做。" }, -- GF-UI-AB
    bell = { "業務通知", "別人對你的委託、冒險單或臨時黑箱申領有動作時記在這裡；旁邊的數字是還沒看的則數。" },

    -- 職工檔案
    char_who = { "角色資料", "你這隻角色的名字、等級、公會和所在地，登入後自動讀取。" },
    char_prof = { "專業技能", "你的專業和熟練度。點一下有視窗的專業會直接打開它（戰鬥中不行）。" },
    char_recipes = { "配方", "看你自己學會的配方清單，公會其他人也看得到。" },
    char_services = { "我的服務", "設定你接哪些專業的委託、工錢多少；別人下單時看得到。" },
    prof_main = { "主職責", "選你最常擔任的職責（坦克、治療、輸出），開冒險單時大家照這個找人。" },
    prof_clear = { "清除定位", "把主職責和可支援一起清空（會先問你）。" },
    prof_can = { "可支援", "除了主職責，你也能擔任的職責，可以多選。" },
    prof_share = { "職責定位", "打勾，公會其他人才看得到你的主職責與可支援；職責本身在「角色資料」選。" }, -- GF-064-A: now on 個人設定
    prof_share_hint = { "分享給公會", "你的職責有沒有分享給公會；要改按「個人設定」。" }, -- GF-064-A
    prof_alts = { "主分身", "按「設定」從公會名冊選你的主要角色；對方按「確認」後公會才看得到。有人說是你的分身時也在這裡確認。" },
    prof_rec = { "推薦", "你的成交紀錄：成交幾單、和幾個人、收到幾個推薦和不推薦；按「明細」看每一筆、推薦、不推薦或撤回，「不參加評價」在「個人設定」改。跨公會打開時，公會外的成交也算進同一組數字，要雙方的工具箱都記到才算。" }, -- GF-UI-AC, GF-035-G
    prof_biz = { "我的業務", "你下的委託和參加的冒險單；點一列直接打開那張單。" },
    prof_needs = { "個人需求", "看你現在缺哪些物品（由物資調度算出）。" },
    prof_amulet = { "龍火護符", "你的龍火護符狀態（有、沒有、還沒標）；工具箱讀不到時可以自己按「有」或「沒有」。旁邊寫著有沒有分享給公會（只在公會內，不上傳網站），要改到「個人設定」。" }, -- GF-061-A, GF-064-A

    -- 職工名冊
    roster_update = { "更新", "重新讀一次公會名冊。平常會自動更新，資料不對時再按。" },
    roster_search = { "搜尋", "打名字、職業或專業的字，只列出符合的會友。" },
    roster_skill = { "專業篩選", "勾選專業，只看會這些專業的人；可以複選。" },
    roster_class = { "職業篩選", "勾選職業，只看這些職業；可以複選。" },
    roster_more = { "更多篩選", "打開後可以勾在線、接單中、有裝工具箱，或填等級（只看這個等級以上），可以同時勾好幾個；按鈕上的數字是開著幾項。每種重要道具（現在是龍火護符）各自一類，分有、沒有、還沒標，勾了以後右上角的人數就是符合的人數。" }, -- GF-061-A, GF-065-A
    roster_clear = { "清除", "把上面的篩選全部清掉，回到完整名冊。" },
    roster_census = { "職責人數", "公會裡坦克、治療、輸出各有幾人；點圖示只看那個職責，再點一次取消。" },
    roster_head = { "欄位名稱", "點欄位名稱依那一欄排序，再點一次反過來排。" },
    roster_list = { "會友清單", "滑鼠移上去看詳細資料和重要道具（像龍火護符）的狀態；點選或按右鍵可以密語、邀請、看配方，也可以把重要道具標成有、沒有或清除（標錯了在同一個選單按「復原」），會長還能在右鍵選單設定誰可以標記別人。要一次看全公會誰有，按下方的「重要道具」；分享自己的狀態到個人頁面設定。" }, -- GF-061-A, GF-065-A
    roster_bar = { "對選到的人", "選了一位會友後，這裡列出可以對他做的事。" },
    roster_invite = { "邀請", "邀請新人加入公會（要有公會的邀請權限）。" },
    roster_info = { "公會", "看公會訊息與公會資訊；有權限的人可以修改。" },
    roster_levels = { "等級統計", "各等級有幾個角色、幾個在線，分身也各算一個。點一列，名冊只看那個等級。" }, -- GF-052-A
    roster_keyitems = { "重要道具", "打開一頁看全公會誰有某樣重要道具（像龍火護符）：有、沒有、還沒標各幾人，有權限的人可以直接標記。" }, -- GF-065-A
    ls_rows = { "各等級人數", "點一列，名冊只看那個等級；再點一次或按「取消篩選」回到全部。" }, -- GF-052-A

    -- 委託業務｜製作委託
    orders_new = { "＋下單", "請公會工匠幫你做東西：按了切到「工匠配方」，在要的配方那列按「下單」，再填數量和下單價格送出。" },
    orders_services = { "我的服務", "設定你接哪些專業的委託、工錢多少。" },
    orders_prof = { "接單設定", "你會的專業：點圖示切換接單或不接，按「工錢」設定收多少、含不含材料。盜賊開鎖、法師解讀卷軸與傳送門、術士召喚也在這裡，工錢填 0 就顯示「免費」。" }, -- GF-041-A, GF-042-A
    orders_list = { "委託清單", "你下的單和別人交給你的單都在這裡；每一列右邊是能做的下一步。工匠可以按「修改」提出改價格或材料，下單人按「看修改」回覆；點對方的名字（後面有對話圖示）是「密語」。" },
    orders_others = { "別人的單", "勾起來，清單最下面多列出其他會友之間的委託，只能看、不能操作；點名字可以密語下單人或工匠。沒公開金額的單寫「不公開」，只有下單人、工匠和會做這個配方的人看得到金額。" },
    orders_history = { "歷史", "看已經結束的委託。" },
    orders_pay = { "付款", "金額下面寫未付款或已付款；交易收到足額、或取出下單人寄的金幣會自動記成已付款。工匠也可以直接按「未付款」（製作中也行）記成已收款，記錯了按「已付款」改回；成交但沒付款的單寫「待付款」，付款前不會移到歷史；下單人寄金幣給工匠後，自己這邊先寫「已寄款」等工匠收信，寄錯或錢被退回可以點它清掉。" },
    orders_rec = { "推薦", "成交後 30 天內，雙方可以在已成交那一列按「推薦」或「不推薦」（都不用寫字），30 天內可以改，5 秒內再按一次可復原。想撤回按「已推薦」或「已不推薦」，隨時都可以；不上傳，也不影響工匠排序。" }, -- GF-UI-AC, GF-035-G
    orders_paste = { "匯入", "貼上網站產生的匯入碼，把網站上的訂單帶進來。" },
    -- 委託業務｜工匠配方
    recipes_search = { "搜尋", "打配方、物品或工匠的名字，只列出符合的；打人名會列出他會做的配方。也可以打用途，例如「手套 敏捷」「上身 力量」「加耐」（看做出來的東西的部位和屬性；有些物品資料要等遊戲載入，第一次搜可能少幾筆，過一下會自己補上）。" },
    -- 0.16.55 (GF-036-A): 個人最愛.
    recipes_favOnly = { "只看最愛", "只列出你加了星星的配方和有星工匠會做的配方，有星的也排在前面；配方按右鍵或在細節右上點星星，工匠點名字旁的星星（一顆、兩顆、取消）。星星只存在這台電腦，別人看不到。" },
    recipes_favClear = { "清除最愛", "清掉全部星星；5 秒內按「復原」可以拿回來。" },
    recipes_skill = { "專業", "只看某些專業的配方，可以複選。最後幾項是職業服務（開鎖、解讀卷軸、傳送門、召喚）：會的人自動列出（名字後面是技能點，「約」是照等級估的；在線又分享位置的人寫在哪個地區），不用材料也能下單。" }, -- GF-041-A, GF-042-A
    recipes_who = { "會做的人", "依會做的人篩選，例如只看在公會裡有人會的。" },
    recipes_online = { "只看在線", "只列出現在有人在線上能做的配方。" },
    recipes_active = { "接單中", "只看有工匠開放接單的配方。" },
    recipes_fee = { "工錢", "依工錢篩選，例如只看免費的。" },
    recipes_slot = { "部位", "只看做出來的東西是這個部位的配方，例如手部、胸部。選回「全部」就不篩。" }, -- GF-040-A
    recipes_stat = { "屬性", "只看做出來的東西有這個屬性的配方，例如敏捷、耐力；和部位可以一起選。有些物品資料要等遊戲載入，過一下會自己補上。" }, -- GF-040-A
    recipes_crafter = { "工匠", "只看某位工匠會做的配方；接單中（前面有錘子）和在線的排前面，人多時用滾輪捲動，或在搜尋打名字比較快。選了再按「下單」會直接指定他；從個人頁面或名冊「看配方」點過來只帶這一次，清單上方「只看工匠」旁的「清除」看全部。" }, -- GF-066-A
    recipes_listAll = { "列出：有人會做／全部", "預設只列公會裡有人會做的配方；選「全部」也列出還沒人登記的配方和職業服務，一樣可以下不指定的公會單。搜尋一律找全部（沒人登記的排後面），也可以把物品拖到搜尋框，或在搜尋框貼物品、配方連結。" }, -- GF-044-A
    recipes_list = { "配方清單", "公會裡有人會做的配方、第一位會做的人（等 N 人＝共幾人）、工錢；滑鼠移上去在視窗旁邊看配方的基本說明，點一列在右邊看細節，按右鍵可以加入或移出最愛。按列上的「下單」直接下單（在搜尋按 Enter＝第一列下單）。" },
    recipes_detail = { "細節", "點左邊一列，這裡顯示那個配方的材料（背包有幾個）、遊戲的說明；滑鼠移到成品或材料的圖示上看物品說明。" },
    recipes_people = { "會做的人", "會做這個配方的全部會友，接單中、在線的排前面，後面是各自的工錢；點一位＝指定他，右鍵可以密語。" },
    recipes_order = { "下單", "開始下單：有點選工匠就指定他，沒選就和列上的「下單」一樣。自己的配方這裡是「我的工錢」。" },
    -- 下單
    form_item = { "成品", "這張單要做的東西；滑鼠移上去看物品說明。" },
    form_qty = { "數量", "要做幾份；一次做出好幾個的配方，一格就是一次的數量。" },
    form_target = { "對象", "交給整個公會（誰有空誰接），或指定一位工匠；名字後面寫「接單中」表示他現在有開接單。" },
    form_mats = { "材料", "這個配方要的材料、你背包裡有幾個、要不要自己帶去。術士召喚的單這裡改成填「要召到哪」，可以不寫。" }, -- GF-042-A
    form_matcost = { "材料費", "不是自己帶的材料大約要花多少錢；材料都沒有價格時寫「無法估價」。" },
    form_suggest = { "建議價格", "只是參考：工匠要準備的材料估價加上工匠標的工錢；工匠標「含料」時就是他的報價。公會單或工匠沒填工錢時寫「工錢未定」。" },
    form_price = { "下單價格", "你願意付給工匠的全部金額（一個總價），一定要填；算得出建議價格時會先幫你填好，可以自己改。工匠收到這個金額就算付清。" },
    form_market = { "行情", "「拍賣場價：」後面是這個成品在拍賣場的兩個價格，給你比較用：「今日」＝今天的價格，括號寫從哪來（「3 分鐘前掃描」＝你自己掃的，「會友分享」＝會友今天掃的），今天還沒有人掃時寫「今日 無」；「近 7 日最低」＝最近 7 天裡最便宜那一天的價格，今日比它高很多＝最近漲價了；排不下時括號會省略，滑鼠移到「拍賣場價」上看完整內容，最近的價格是 3 天以上前的時候用橘色提醒。要有行情：找拍賣師打開拍賣場，按拍賣場視窗旁的「掃描行情」（拍賣場開著時這裡「行情」旁也有一顆）；公會裡有人掃過也會自動分享給你。" },
    form_send = { "下單", "確認後送出，工匠會收到通知。" },
    form_public = { "公開金額", "勾起來，公會所有人都看得到這張單的金額；不勾時只有你、工匠和會做這個配方的人看得到，其他人看到「不公開」。" },
    prop_price = { "下單價格", "左邊是原本的價格；工匠在右邊填新的價格。下單人看到的是「原本」和「改成」。" },
    prop_mats = { "材料", "每種材料原本客人自備幾個，改成幾個；有變的數字是橘色。" },
    prop_reason = { "原因", "工匠寫一句話說明為什麼要改（約 15 個字）。" },
    prop_buttons = { "送出／回覆", "工匠：送出提議、或撤回提議。下單人：同意就照新內容做；不同意就維持原內容，工匠可以照做或退單。" },
    prop_talk = { "密語", "打開和對方的密語框，先講清楚再決定。" },

    -- 物資調度｜綠皮調貨所
    supply_tabs = { "看板與刊登", "調貨看板看全公會的徵求、供應和臨時黑箱存貨；我的刊登管理你自己發的。" },
    -- GF-UI-S: what the 自動集料說明 / 手動刊登說明 cards said, the main points.
    supply_auto = { "自動集料", "打開後照任務進度和你的行囊、材料袋、銀行、信箱算出缺幾個、多幾個，只分享數量，不公開背包、不自動交易。預設開，可隨時關；關掉就不算、不分享。" },
    supply_auto_help = { "集料項目", "列出自動集料會看哪些物品；也可以選分享的餘料要算哪裡。" },
    supply_manual = { "手動刊登", "打開後可以自己發徵求或供應，公會的人看得到；聯絡只打開密語框，不自動交易。關掉後不分享也不顯示刊登，你的刊登留著，再打開就恢復。" },
    supply_post = { "＋刊登", "自己發一筆徵求（找東西）或供應（有多的）。" },
    supply_search = { "搜尋", "打物品名或職工名，只列出符合的。" },
    supply_kind = { "種類", "只看有人徵求的，或有貨的（放在哪裡用「存放地點」再選）；我的刊登分徵求和供應。" }, -- GF-063-B
    supply_place = { "存放地點", "東西放在哪裡：臨時黑箱（保管人身上）、公會倉庫（自己去領）或會友手上（會友有多的或刊登供應）。選了地點，種類會跟著變成有貨。" }, -- GF-063-B
    supply_scope = { "範圍", "只看你缺的、你可能有多的，或和你有關的。" },
    supply_holder = { "保管人", "存放地點選臨時黑箱時，旁邊會出現保管人：只看某一位保管人身上的，或只看在線的保管人。" }, -- GF-063-A, GF-063-B
    supply_group = { "收集組", "只看某一組收集規則（例如某個任務線）要的物品。關掉「自動集料」也能用；按鈕灰的時候是公會還沒有啟用的收集規則。" },
    supply_class = { "類別", "只看某些種類的物品，可以複選。" },
    supply_slot = { "部位", "只看這個部位的裝備，材料、藥水這類不是穿戴的東西會先不列。選回「全部」就都回來。" }, -- GF-040-A
    supply_stat = { "屬性", "只看有這個屬性的裝備，例如敏捷、耐力；和部位可以一起選。有些物品資料要等遊戲載入，過一下會自己補上。" }, -- GF-040-A
    supply_detail_contact = { "聯絡", "密語這一位；臨時黑箱那一列會先讓你選要找哪位保管人。" },
    supply_detail_ask = { "申領", "向臨時黑箱的保管人申請這個物品（和臨時黑箱頁的「申領」一樣），按鈕灰的時候滑鼠移上去會寫原因。送出後到「臨時黑箱」的「申領」看進度，還沒交付前可以按「取消」。" },
    supply_detail_note = { "備註", "你自己保管的臨時黑箱那一列才有：幫這個物品寫備註（例如收費、用途），會友在看板和細項看得到；可以儲存、清除或取消。" }, -- GF-063-A
    supply_list = { "物品清單", "每一列寫出誰徵求、放在哪裡（會友手上幾位、臨時黑箱幾個、公會倉庫幾個，一處一欄）、臨時黑箱有幾個可申領、交易條件；點一列會在工具箱右邊開「細項」小視窗，列出每一位和「聯絡」，你自己的刊登可以在那裡修改、續期或結束；臨時黑箱那一列下面會寫出保管人寫的備註、可申領幾個、誰保管。" },
    supply_detail = { "誰有誰要", "選到的物品有哪些職工徵求或供應、在不在線；你自己的刊登可以在這裡修改、續期或結束。" },
    -- 物資調度｜臨時黑箱
    bank_views = { "臨時黑箱分頁", "申領處理領取申請；保管人與分享設定管理誰保管；公會倉庫看遊戲的公會倉庫每一頁有沒有人看過。存貨在調貨看板（存放地點選臨時黑箱），公會銀行的存款在「公會銀行」頁。" }, -- GF-063-A
    bank_toboard = { "到調貨看板", "臨時黑箱的存貨、聯絡和申領都在調貨看板：按這顆打開調貨看板，存放地點已經選好臨時黑箱。" }, -- GF-063-A
    vault_list = { "公會倉庫的分頁", "有人在遊戲裡打開公會倉庫，這裡就會更新；物品列在調貨看板（存放地點選公會倉庫）。要拿東西自己去公會倉庫領，額度看階級。" },
    vault_switch = { "停止分享、恢復分享", "只有會長能按。停止後，會友那邊這一頁的物品會清掉；恢復後要有人再打開公會倉庫才會出現。" },
    bank_todo = { "要我處理的", "別人申領你保管的東西，在這裡同意或拒絕；已核准、還沒交付的可以按「退回」並寫原因，預留的數量會放回去。" },
    bank_mine = { "我的申領", "你送出的申領和目前的狀態；保管人按了已交付但你沒拿到，可以按「沒收到」請他再交付。按「已收到」以後就不能退了。" },
    bank_guide = { "現在卡在哪一步", "臨時黑箱要三步別人才看得到：會長指定保管人、保管人勾範圍、保管人按「同意分享」。這裡寫現在做到哪一步，輪到你做時旁邊有按鈕，分享中按「停止分享」就停。" },
    bank_status = { "我的身分", "你在臨時黑箱的身分（會長、保管人或一般職工）和能做的事。" },
    bank_keepers = { "保管人名單", "會長指定的保管人；臨時黑箱的存貨就是他們身上的公產。" },
    bank_appoint = { "＋保管人", "打名字後按「＋保管人」加入名單（只有會長能用）。" },
    bank_officers = { "審核幹部", "可以幫忙審核申領的人（只有會長能指定）。" },
    bank_scope = { "我的公產範圍", "勾選你背包和銀行裡哪幾格算公產，只有這些會分享出去。" },
    bank_share = { "同意分享", "打勾（按「確定」）後，你保管的公產存貨會分享給公會；取消打勾就停止。" },
    -- 物資調度｜公會銀行
    gb_money = { "目前存款", "公會銀行的存款（最近一次有人打開公會銀行時看到的）。" },
    gb_sums = { "近期合計", "最近 7 天、30 天的存入和支出合計。" },
    gb_filter = { "全部、存入、支出", "只看存入或只看支出的紀錄。" },
    gb_search = { "角色名", "打角色名，只看這個人的紀錄。" },
    gb_list = { "進出紀錄", "公會銀行的存入與支出，最新的在上面。兩次讀取中間沒人打開銀行的時段會標「可能有漏」。" },
    -- GF-018-E
    gb_month = { "月份", "選「近期紀錄」看最近的明細；選某個月看那個月的全部明細與合計。明細已清掉的月份只剩每月合計（每人每種收支幾次、共多少）。" },
    gb_export = { "匯出", "選 TSV 或 JSON 和範圍（本月、近三個月、全部明細、每月合計），按「開始匯出」後複製出來自己保存。資料存在這台電腦，明細最多留 " .. bankMax() .. "，再多時最舊的月份只留每月合計。" },
    gb_warn = { "清除提醒", "明細快滿 " .. bankMax() .. "時，這裡和業務通知會提醒哪個月的明細會先變成每月合計（每月最多一次）；要留明細請先匯出。" },

    -- GF-049-A
    gt_open = { "公會銀行分頁", "存款與紀錄看公會銀行的存款與進出；感謝名單看誰的公會捐款累積達到門檻。" }, -- GF-063-A (was the 感謝名單 button)
    gt_list = { "感謝名單", "只算存入公會銀行的金幣，依達成日期排，不寫實際金額。只認得名字，改名後會當成另一個人重新算。" },
    gt_me = { "不要列出我", "按了以後，會友的名單上也不會有你；同一個按鈕可以隨時改回。每個角色各按各的。" },
    gt_hide = { "隱藏、恢復", "只有會長看得到，用來拿掉算錯的一筆。會友那邊也會跟著不顯示，按「恢復」就會回來。" },

    -- 冒險業務｜業務大廳
    adv_new = { "＋冒險單", "開一張團，找人一起打地城或做任務。" },
    adv_worker = { "＋職工單", "登記你想參加什麼、什麼時候有空，讓開團的人找得到你。" },
    adv_calendar = { "業務排程", "用週曆或月曆看大家排了哪些時段。" },
    adv_lfg = { "尋求組隊", "打開遊戲內建的尋求組隊，找現在有人在組的隊伍。" },
    adv_tabs = { "進行中、已結束", "切換看還在進行的單，或已經結束的單。" },
    adv_rules = { "規則", "冒險單的規則：怎麼錄取、什麼時候算成行或過期。" },
    adv_search = { "搜尋", "打地城、任務或人名，只列出符合的單。" },
    adv_kind = { "種類", "只看冒險單或職工單等某一種。" },
    adv_zone = { "區域", "只看某些區域的單，可以複選。" },
    adv_room = { "只看有空位的", "只列出還缺人的單。" },
    adv_list = { "單子清單", "每一列是一張單；右邊是你可以做的事（報名、撤回、錄取等）。在自己開的招募中或已定案的單上按「邀請」，可以找公會成員進這張單；按右鍵還有「撤回邀請」。" },
    adv_invite = { "邀請", "只出現在你自己開、還在招募中或已定案的單上。按下去打開邀請視窗，從公會名冊挑人或打名字邀請。" },
    adv_clear = { "清除", "刪掉你自己已經結束的單和紀錄（會先問你）。" },
    adv_next = { "下一位", "邀請下一位等著入隊的人。" },
    -- 邀請到冒險單（自己的單按「邀請」，或按右鍵 → 邀請）
    inv_count = { "未回應的邀請", "還沒回答的邀請最多「剩餘座位＋5」個；滿了要先撤回幾個才能再邀。" },
    inv_recent = { "最近冒險夥伴", "之後的版本會在這裡列出最近一起冒險的公會成員，方便直接邀請。" },
    inv_name = { "打名字", "打會友的名字（名字 姓氏；只打名字也行，同名的會請你打完整）按「邀請」。冒險單只限公會成員，不是會友時「邀請」會變灰；按「密語」會在聊天框幫你打好一句邀請的話，你自己按 Enter 才會送出（按 ESC 就不送）。" },
    inv_roster = { "公會名冊", "每列一位會友，可以搜尋名字；有裝工具箱的只送冒險單邀請，不確定有沒有裝的另外幫你打好密語（自己按 Enter 送出）。已邀請的按「撤回」收回並通知對方，婉拒過的人再邀會先問你。" },
    -- 開單
    ticket_dest = { "活動", "選要去的地城或要做的任務。" },
    ticket_roles = { "職責", "這團要幾個坦克、治療、輸出；點這一列打開小面板改人數。" },
    ticket_slots = { "時段", "什麼時候出發；可以加好幾個時段讓大家挑。" },
    ticket_note = { "備註", "寫給報名的人看的一句話，例如集合地點。" },
    ticket_more = { "更多設定", "打開後可以改錄取方式和標籤。" },
    ticket_mode = { "錄取", "直接錄取：先報先上；團長同意：你一個一個決定。" },
    ticket_tags = { "標籤", "標出這團的性質，方便別人篩選。" },
    ticket_lfg = { "上架到尋求組隊", "同時登到遊戲內建的尋求組隊（只有「現在」出發的地城可以）。" },
    ticket_go = { "開單", "確認後把冒險單發給公會。" },
    -- 業務排程
    cal_week = { "換週", "看上一週、下一週；中間是現在看的日期。" },
    cal_legend = { "圖例", "格子裡的記號各代表什麼；滑鼠移上去看說明。" },
    cal_view = { "週、月", "切換週曆或月曆。" },
    cal_days = { "日期格", "每一格是一天，裡面是那天的單；點一天在下面列出明細。" },
    cal_list = { "當天明細", "點選那一天的所有單；點一列可以打開那張單。" },
    -- 選擇任務（冒險單、職工單的「任務」）
    qp_all = { "日誌全部", "勾起來＝任務日誌裡的任務全部都要。沒全勾時，後面寫「已選 7／38」＝總共選了幾個。" },
    qp_zones = { "地區", "任務日誌的地區，右邊數字是那裡有幾個任務；點地區名打開它的任務一個一個選。綠色的「已選 2／5」＝這個地區 5 個任務選了 2 個；冒險單只選了地區、沒選任務時寫「已選地區」。" },
    qp_whole = { "全選", "勾起來＝這個地區的任務全部都要。方框裡一條金色橫線＝只選了一部分；底下全部勾滿會自動打勾，取消其中一個就變回一部分。" },
    qp_back = { "區域", "回到地區清單；已經選的地區和任務不會清掉，點另一個地區才會換。" },
    qp_quests = { "任務", "點一下選或取消，選到的那列會亮起來。紫色圖示＝團隊／精英任務（通常要組隊），排在前面；驚嘆號＝有冒險單正在找這個任務（滑鼠移上去也看得到）。" },
    qp_pages = { "換頁", "任務多時分好幾頁，看上一頁、下一頁。" },
    qp_done = { "完成", "選好了，關掉這個小視窗；表單上的「任務」那一列會寫出選了什麼。" },

    -- 冒險指南｜睡袋指南
    sb_progress = { "進度", "你走到整條路線的哪裡。" },
    sb_mode = { "模式", "切換路線的寫法。" },
    sb_steps = { "上一步、下一步", "照著路線一步一步走；中間是現在第幾步。" },
    sb_reveal = { "顯示座標與走法", "把這一步的座標和走法直接寫出來。" },
    sb_map = { "看地圖", "在世界地圖上標出這一步要去的地方。" },
    sb_size = { "字的大小", "把下面說明文字調大或調小。" },
    sb_reset = { "重設進度", "從第一步重新開始（會先問你）。" },
    sb_hint = { "任務進度", "依任務日誌看你做到哪一步；按旁邊的按鈕直接跳過去。" },
    sb_body = { "這一步的走法", "詳細說明；有顏色的地名可以點，會在地圖上標出來。" },

    -- 業務通知（清單）
    notify_read = { "全部已讀", "把所有通知標成已讀，數字會歸零。" },
    notify_setup = { "設定", "打開職工檔案的「個人設定」，在「通知」那一區選哪些事要通知你、要不要在聊天框也說一聲。" }, -- GF-064-A
    notify_rows = { "通知", "每一則通知；點一下打開那張單，右邊是可以直接做的事。" },

    -- 事務設定｜同步與診斷
    set_state = { "同步狀態", "工具箱資料和網站同步得順不順利。" },

    set_body = { "詳細資料", "各項資料的狀況，遇到問題時給管理員看。最下面「跨公會（測試中）」那一段右邊的「跨公會」按鈕，打開跨公會的設定（也可以打 /gftk xg）。" },
    set_export = { "匯出", "把名冊資料匯出成表格（TSV）或 JSON 文字，可以貼到別處。" },
    set_refresh = { "更新", "重新整理這個視窗的內容。" },
    set_minimap = { "小地圖", "小地圖按鈕找不到時，按這裡放回原位。" },
    set_clear = { "清除結案", "刪掉你已經結束（成交或取消）的委託紀錄；進行中的委託不會動。按下去會先問你。" },
    set_test = { "測試", "打開測試模式，可以自己下單給自己試用；關掉時會刪掉測試單。" },
    set_report = { "問題回報", "工具箱有問題時按這裡：拿到回報處的連結（按 Ctrl+C 複製），再附這一頁和問題畫面的截圖。" },
    set_location = { "所在地區", "打勾，在線時讓公會看到你在哪個地區（不含座標），也用在職業服務；這台電腦所有角色共用。原本在同步與診斷的「分享位置」就是這個。" }, -- GF-064-A: now on 個人設定
    set_personal = { "外觀與分享位置", "你現在用的外觀和有沒有分享位置；要改按「個人設定」。" }, -- GF-064-A

    -- 0.16.54 跨公會（測試中）: every widget below shows only while the switch is on.
    orders_xg = { "跨公會篩選", "跨公會打開時才有：勾同公會、其他公會、沒有公會，列出那些人的委託；黑名單的人要勾「顯示黑名單」才列出。公會外的列在名字上面有來源小字，「轉述，未經本人確認」的單不能接，按「上線通知」等他本人上線。" },
    supply_xg = { "跨公會篩選", "跨公會打開時才有：勾同公會、其他公會、沒有公會，列出那些人的刊登（每位公會外的人最多 10 筆）；黑名單的人要勾「顯示黑名單」才列出。公會外的刊登會寫來源（其他公會、沒有公會、轉述）。" },
    adv_xg = { "跨公會篩選", "跨公會打開時才有：勾同公會、其他公會、沒有公會，列出那些人的單；黑名單的人要勾「顯示黑名單」才列出。公會外的單按「申請」報名、「撤回」取消，團長按「收」「候補」「不收」，結果只有那個人知道。" },
    form_xg = { "不限定（跨公會）", "跨公會打開時才有：選了，公會外裝了工具箱的人也看得到、也可以接這張委託。指定公會外的工匠或沒有公會時一定是不限定；他不在線時先存在你的電腦，看到他上線才送出，5 天沒送到自動作廢。" },
    ticket_xg = { "不限定（給公會外）", "跨公會打開時才有：勾了，不在公會、有裝工具箱的人也看得到這張單、可以申請，但看不到報名名單和紀錄。備註不能有網址、賣金、代練；沒有公會時一定是不限定。" },
    recipes_xscope = { "範圍", "跨公會打開時才有：只看公會、全部、只看外面（公會外的工匠）。外面的工匠後面寫「在線」「最後聽到」（多久前聽到）或「轉述」（別人轉的，不一定是最新的）。" },
    recipes_xall = { "發給所有會做的人", "按了是不指定工匠，公會和公會外會做的人都看得到這張單；要指定某位工匠，按他那一列右邊的「指定」。點公會外的工匠會向他本人要完整配方，他在線才拿得到。" },
    -- The 跨公會（測試中） window (事務設定 最下面「跨公會」, or /gftk xg)
    xg_on = { "跨公會（測試中）", "總開關，預設關；關著時和 0.16.53 一樣，不加入頻道，不送也不收公會外的資料。打開後委託、冒險單、調貨所、工匠配方和營火可以和公會外裝了工具箱的人往來，公會外的資料不上傳網站。" },
    xg_scope = { "新單給公會外", "勾了，以後新開的刊登、冒險單、委託預設是「不限定」（公會外也看得到），每張開的時候還能改。沒有公會時新開的單一律給所有人。" },
    xg_camp = { "營火也給公會外", "打開後，你放的營火位置（約 10 碼）、階級、營地物品和結束時間，公會外有裝工具箱的人也看得到，不會說誰坐在旁邊。關掉或營火熄了就撤回，沒收到撤回的人最多 14 分鐘後消失。" },
    xg_recipes = { "公開我的配方給公會外", "勾了，公會外有裝工具箱的人在工匠配方頁看得到你會做什麼，可以向你下單。關掉就不送，別人那邊的也會拿掉。" },
    xg_relay = { "收轉述", "勾了，也收別人替不在線的人轉來的資料；這些會標「轉述」，沒經過本人確認，轉述的委託不能接。" },
    xg_black = { "黑名單", "只放公會外的人，備註最多 40 字，只存在這台電腦；遊戲的忽略名單也算黑名單。黑名單的人的單預設不顯示，解除後 5 秒內可以按「復原」。" },
}

---------------------------------------------------------------------------
-- Getters
---------------------------------------------------------------------------

local function panel(id) return F.panel(id) end
local function withLabel(b) return { b, b and b.label } end
local function popup(name) return name and _G[name] end
-- Icon buttons with their names (a table of them).
local function roles(t)
    local out = {}
    for _, b in pairs(t or {}) do out[#out + 1] = withLabel(b) end
    return out
end

---------------------------------------------------------------------------
-- The main window: the same parts on every page (after the page's own)
---------------------------------------------------------------------------

H.register("frame", {
    { key = "nav", get = function() local w = _G[F.WINDOW_NAME]; return w and w.nav end },
    { key = "subtabs", get = function()
        local out = {}
        for _, b in ipairs(F.subTabButtons()) do if b:IsShown() then out[#out + 1] = b end end
        return out
    end },
    { key = "version", get = function() return F.infoButton() end },
    { key = "flow", get = function() return F.flowButton() end }, -- GF-UI-AB (nil on the other pages)
    { key = "bell", get = function() return ns.NotifyUI and ns.NotifyUI.button() end },
})

---------------------------------------------------------------------------
-- 職工檔案
---------------------------------------------------------------------------

H.register("character", {
    { key = "char_who", area = function() return panel("character"), 18, -36, 568, 106 end },
    { key = "char_recipes", get = function() return ns.Character.recipesButton end },
    { key = "char_services", get = function() return ns.Character.servicesButton end },
    { key = "char_prof", get = function() return ns.Character.profRows end },
    { key = "prof_main", get = function() local c = ns.ProfileUI.controls; return { c.mainLabel, roles(c.main) } end },
    { key = "prof_clear", get = function() return ns.ProfileUI.controls.unset end },
    { key = "prof_can", get = function() local c = ns.ProfileUI.controls; return { c.canLabel, roles(c.can) } end },
    { key = "prof_share_hint", get = function() local h = ns.ProfileUI.controls.shareHint; return h and { h.text, h.button } end }, -- GF-064-A
    { key = "prof_alts", get = function() local c = ns.ProfileUI.controls; return { c.altLabel, c.altText, c.altSet } end },
    { key = "prof_rec", get = function() local c = ns.ProfileUI.controls; return { c.recLabel, c.recText, c.recOpen } end }, -- GF-UI-AC
    { key = "prof_biz", get = function()
        local c = ns.ProfileUI.controls
        return { c.bizHead, c.rows, c.bizEmpty }
    end },
    { key = "prof_needs", get = function() local c = ns.ProfileUI.controls; return { c.needsHead, c.needsButton } end },
    { key = "prof_amulet", get = function() -- GF-061-A
        local c = ns.ProfileUI.controls
        return c.amuletLabel and { c.amuletLabel, c.amuletText, c.amuletMarks.y, c.amuletMarks.n, c.amuletShare }
    end },
})

---------------------------------------------------------------------------
-- 職工名冊
---------------------------------------------------------------------------

H.register("roster", {
    { key = "roster_update", get = function() return ns.UI.updateButton end },
    { key = "roster_search", get = function() return ns.UI.searchBox end },
    { key = "roster_skill", get = function() return ns.UI.skillChoice end },
    { key = "roster_class", get = function() return ns.UI.classChoice end },
    { key = "roster_more", get = function() return ns.UI.moreFilterButton end },
    { key = "roster_clear", get = function() return ns.UI.clearButton end },
    { key = "roster_census", get = function()
        local c = ns.UI.census
        return { roles(c.roles), withLabel(c.unknown) }
    end },
    { key = "roster_head", get = function() return ns.UI.header end },
    { key = "roster_list", get = function() return ns.UI.scrollFrame() end },
    { key = "roster_bar", get = function() return ns.UI.actionBar end },
    { key = "roster_invite", get = function() return ns.UI.inviteButton end },
    { key = "roster_info", get = function() return ns.UI.infoButton end },
    { key = "roster_levels", get = function() return ns.UI.levelStatsButton end }, -- GF-052-A
    { key = "roster_keyitems", get = function() return ns.UI.keyItemsButton end }, -- GF-065-A
})

-- GF-052-A: 等級統計 (LevelStats loads after this file: its window's name as written there).
H.POPUP["GreenFangToolkit_LevelStats"] = "levelstats"
H.register("levelstats", {
    { key = "ls_rows", get = function() return ns.LevelStats and ns.LevelStats.c.rows end },
})

-- GF-059-A: a guild without the website and no GF Sync here reads the plain
-- words (H.SWAP: key -> function giving the other key, or nil to keep it).
H.TEXT.set_state_plain = { "同步狀態", "工具箱資料和會友之間傳得順不順利。" }
H.SWAP = H.SWAP or {}
H.SWAP.set_state = function()
    if ns.Sync and ns.Sync.mentionSite and ns.Sync.mentionSite() then return nil end
    return "set_state_plain"
end

---------------------------------------------------------------------------
-- 委託業務
---------------------------------------------------------------------------

-- The shown rows' 付款 words and 推薦 / 已推薦 buttons (GF-006-I, GF-006-K),
-- with the 不推薦 / 已不推薦 beside them (0.16.54, GF-035-G: action "neg").
local function orderPayWords()
    local out = {}
    for _, r in ipairs(ns.OrdersUI.rowFrames()) do
        if r:IsShown() and r.pay and r.pay:IsShown() then out[#out + 1] = r.pay end
    end
    return out
end
local function orderRecButtons()
    local out = {}
    for _, r in ipairs(ns.OrdersUI.rowFrames()) do
        if r:IsShown() then
            for _, b in pairs(r.buttons or {}) do
                if b:IsShown() and (b.action == "recommend" or b.action == "neg") then out[#out + 1] = b end
            end
        end
    end
    return out
end

-- 0.16.54 (GF-035-E): the cross-guild filter bar and channel words, bottom left (nil while off).
local ORDERS_XG = { key = "orders_xg", get = function()
    local U = ns.OrdersUI
    return (U.xgBar and U.xgBar:IsShown()) and { U.xgBar, U.xgBar.boxes, U.xgHint } or nil
end }

H.register("orders", {
    { key = "orders_new", get = function() return ns.OrdersUI.orderButton end },
    { key = "orders_services", get = function() return ns.OrdersUI.servicesButton end },
    { key = "orders_prof", get = function()
        local out = { ns.OrdersUI.profField }
        for _, b in ipairs(ns.OrdersUI.profButtons()) do
            if b:IsShown() then out[#out + 1] = { b, b.label, b.feeButton, b.feeTex, b.feeText } end
        end
        return out
    end },
    -- GF-UI-AC: the list's frame stops left of the 付款 words and 推薦 buttons on
    -- its rows (a frame covering them would leave those two unframed: Help never
    -- lays a frame over another); with none shown, the whole list as before.
    { key = "orders_list", area = function()
        local sf = ns.OrdersUI.scrollFrame()
        local r = sf and H.rectOf(sf)
        if not r then return nil end
        local s = (sf.GetEffectiveScale and sf:GetEffectiveScale()) or 1
        local right = r.r
        for _, o in ipairs(orderPayWords()) do local p = H.rectOf(o); if p then right = math.min(right, p.l - 8 * s) end end
        for _, o in ipairs(orderRecButtons()) do local p = H.rectOf(o); if p then right = math.min(right, p.l - 8 * s) end end
        -- 0.16.54: and above the cross-guild filter bar (orders_xg) while it shows.
        local bottom = r.b
        local br = H.rectOfEntry(ORDERS_XG)
        if br then bottom = math.max(bottom, br.t + 8 * s) end
        if bottom >= r.t then return nil end
        return sf, 0, 0, (right - r.l) / s, (r.t - bottom) / s
    end },
    { key = "orders_pay", get = function() return orderPayWords() end },
    -- GF-UI-AC: the 推薦 / 已推薦 buttons on my 成交 rows (GF-006-K).
    { key = "orders_rec", get = function() return orderRecButtons() end },
    { key = "orders_others", get = function() return withLabel(ns.OrdersUI.othersCheck) end },
    { key = "orders_paste", get = function() return withLabel(ns.OrdersUI.pasteButton) end },
    { key = "orders_history", get = function() return withLabel(ns.OrdersUI.historyButton) end },
    ORDERS_XG,
})

H.register("recipes", {
    { key = "recipes_search", get = function() return ns.Recipes.searchBox end },
    { key = "recipes_skill", get = function() return ns.Recipes.skillChoice end },
    { key = "recipes_who", get = function() return ns.Recipes.whoChoice end },
    { key = "recipes_online", get = function() return withLabel(ns.Recipes.onlineCheck) end },
    { key = "recipes_active", get = function() return withLabel(ns.Recipes.activeCheck) end },
    { key = "recipes_fee", get = function() return ns.Recipes.feeChoice end },
    { key = "recipes_slot", get = function() return { ns.Recipes.slotLabel, ns.Recipes.slotChoice } end }, -- GF-040-A
    { key = "recipes_stat", get = function() return { ns.Recipes.statLabel, ns.Recipes.statChoice } end }, -- GF-040-A
    { key = "recipes_crafter", get = function() return ns.Recipes.crafterChoice end },
    { key = "recipes_favOnly", get = function() return withLabel(ns.Recipes.favCheck) end }, -- 0.16.55 (GF-036-A)
    { key = "recipes_favClear", get = function() local b = ns.Recipes.favClear; return b and b:IsShown() and b or nil end },
    -- GF-046-A: the rows under the header line, so 列出 and 來源 on that line
    -- (GF-035-H, GF-044-A) keep frames of their own.
    { key = "recipes_list", area = function()
        local y = ns.Recipes.ALL_Y - ns.BUTTON_H - 8
        return panel("recipes"), 20, y, ns.Recipes.ROW_WIDTH + 20, 654 + y
    end },
    { key = "recipes_detail", get = function() local d = ns.Recipes.detail; return d and { d.icon, d.name, d.matHead, d.mats, d.descHead, d.descScroll, d.hint } end },
    { key = "recipes_people", get = function() local d = ns.Recipes.detail; return d and { d.whoHead, d.crafters } end },
    { key = "recipes_order", get = function() local d = ns.Recipes.detail; return d and d.order end },
    -- 0.16.54 (GF-035-H): only while the cross-guild switch is on (hidden otherwise: no frame).
    { key = "recipes_xscope", get = function() return ns.Recipes.scopeChoice end },
    { key = "recipes_listAll", get = function() return { ns.Recipes.allLabel, ns.Recipes.allChoice } end }, -- GF-044-A
    { key = "recipes_xall", get = function() local d = ns.Recipes.detail; return d and d.xAll end },
})

H.POPUP[ns.OrdersUI.PROPOSE_NAME] = "proposal"
H.register("proposal", {
    { key = "prop_price", get = function() local f = popup(ns.OrdersUI.PROPOSE_NAME); return { f.oldPrice, f.price[1], f.newPrice } end },
    { key = "prop_mats", get = function() local f = popup(ns.OrdersUI.PROPOSE_NAME); return { f.head.need, f.head.old, f.head.new } end },
    { key = "prop_reason", get = function() local f = popup(ns.OrdersUI.PROPOSE_NAME); return { f.reason, f.reasonText } end },
    { key = "prop_buttons", get = function()
        local f = popup(ns.OrdersUI.PROPOSE_NAME)
        return { f.send, f.withdraw, f.agree, f.disagree }
    end },
    { key = "prop_talk", get = function() return popup(ns.OrdersUI.PROPOSE_NAME).talk end },
})

H.POPUP[ns.OrdersUI.POPUP_NAME] = "orderform"
H.register("orderform", {
    { key = "form_item", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return withLabel(f.item) end },
    { key = "form_qty", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return { f.minus, f.qty, f.plus } end },
    { key = "form_target", get = function()
        local f = popup(ns.OrdersUI.POPUP_NAME)
        return { withLabel(f.guild), withLabel(f.named) }
    end },
    { key = "form_mats", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return { f.matHead, f.matBox } end },
    { key = "form_matcost", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return { f.matsIcon, f.matsCost } end },
    { key = "form_suggest", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return { f.suggestIcon, f.suggest } end },
    { key = "form_price", get = function()
        local f = popup(ns.OrdersUI.POPUP_NAME)
        return { f.priceIcon, f.price[1], f.price[2], f.price[3] }
    end },
    { key = "form_market", get = function() local f = popup(ns.OrdersUI.POPUP_NAME); return { f.marketIcon, f.market } end },
    { key = "form_send", get = function() return popup(ns.OrdersUI.POPUP_NAME).send end },
    { key = "form_public", get = function() return withLabel(popup(ns.OrdersUI.POPUP_NAME).publicCheck) end },
    { key = "form_xg", get = function() return withLabel(popup(ns.OrdersUI.POPUP_NAME).anyone) end }, -- 0.16.54; GF-046-A: on 對象 (hidden while off)
})

---------------------------------------------------------------------------
-- 物資調度
---------------------------------------------------------------------------

H.register("supply", {
    { key = "supply_tabs", get = function() return ns.SupplyUI.tabs.buttons end },
    { key = "supply_auto", get = function() local c = ns.SupplyUI.autoBox; return { c.label, c.cells } end },
    { key = "supply_auto_help", get = function() return ns.SupplyUI.autoBox.help end },
    { key = "supply_post", get = function() return ns.SupplyUI.postButton end },
    { key = "supply_manual", get = function() local c = ns.SupplyUI.manualBox; return { c.label, c.cells } end },
    { key = "supply_search", get = function() return { ns.SupplyUI.searchLabel, ns.SupplyUI.searchBox } end },
    { key = "supply_kind", get = function() return { ns.SupplyUI.kindLabel, ns.SupplyUI.kindDrop } end },
    { key = "supply_scope", get = function() return { ns.SupplyUI.scopeLabel, ns.SupplyUI.scopeDrop } end },
    { key = "supply_place", get = function() return { ns.SupplyUI.placeLabel, ns.SupplyUI.placeDrop } end }, -- GF-063-B
    { key = "supply_holder", get = function() return { ns.SupplyUI.holderLabel, ns.SupplyUI.holderDrop } end }, -- GF-063-A
    { key = "supply_group", get = function() return { ns.SupplyUI.groupLabel, ns.SupplyUI.groupButton } end },
    { key = "supply_class", get = function() return { ns.SupplyUI.classLabel, ns.SupplyUI.classButton } end },
    { key = "supply_slot", get = function() return { ns.SupplyUI.slotLabel, ns.SupplyUI.slotChoice } end }, -- GF-040-A
    { key = "supply_stat", get = function() return { ns.SupplyUI.statLabel, ns.SupplyUI.statChoice } end }, -- GF-040-A
    { key = "supply_list", area = function()
        local U = ns.SupplyUI
        return panel(U.ID), U.LIST_X, U.HEAD_Y, U.listWidth(), U.HEAD_Y - U.TOP + U.ROWS * U.ROW_H
    end },
    -- GF-UI-V: no right column any more (supply_detail is the 細項 window's words, in supply_list).
    { key = "supply_xg", get = function() return ns.SupplyUI.xgBar end }, -- 0.16.54 GF-035-C (hidden while off)
})

-- GF-009-17: 調貨看板's 細項 window has its own 「說明」: 聯絡 and (on the others'
-- 臨時黑箱 line) 申領.
H.POPUP[ns.SupplyUI.DETAIL_NAME] = "supplydetail"
local function detailButtons(key)
    local out = {}
    for _, r in ipairs(ns.SupplyUI.detailRowList()) do
        if r:IsShown() and r[key] and r[key]:IsShown() then out[#out + 1] = r[key] end
    end
    return out
end
H.register("supplydetail", {
    { key = "supply_detail_contact", get = function() return detailButtons("contact") end },
    { key = "supply_detail_ask", get = function() return detailButtons("ask") end },
    { key = "supply_detail_note", get = function() return detailButtons("noteBtn") end }, -- GF-063-A
})

local function bankC() return ns.BankUI.controls end
H.register("bank", {
    { key = "bank_views", get = function() return bankC().views.buttons end },
    -- 公會倉庫 (GF-063-A: 庫存 is gone; its parts are on 調貨看板)
    { key = "vault_list", get = function() return ns.GuildStockUI.c.heads end },
    { key = "vault_switch", get = function() return ns.GuildStockUI.c.switches end },
    -- 申領
    { key = "bank_todo", area = function()
        local U = ns.BankUI
        return bankC().requestsView, U.X, U.REQ_Y.todoHead, U.STOCK_W, U.REQ_Y.todoHead - U.REQ_Y.todoRows + U.REQ_ROWS * U.REQ_ROW_H
    end },
    { key = "bank_toboard", get = function() local c = bankC(); return { c.boardHint, c.toBoard } end }, -- GF-063-A
    { key = "bank_mine", area = function()
        local U = ns.BankUI
        return bankC().requestsView, U.X, U.REQ_Y.mineHead, U.STOCK_W, U.REQ_Y.mineHead - U.REQ_Y.mineRows + U.REQ_ROWS * U.REQ_ROW_H
    end },
    -- 保管人與分享設定
    { key = "bank_guide", get = function() local c = bankC(); return { c.guide, c.guideButton } end }, -- GF-001-D17
    { key = "bank_status", get = function() local c = bankC(); return { c.status, c.role } end },
    { key = "bank_keepers", area = function()
        local U = ns.BankUI
        return bankC().setupView, U.X, U.Y.listHead, U.ROW_W, U.Y.listHead - U.Y.rows + U.ROWS * U.ROW_H
    end },
    { key = "bank_appoint", get = function() local c = bankC(); return { c.nameLabel, c.name, c.appoint } end },
    { key = "bank_officers", get = function() local c = bankC(); return { c.officerHead, c.officerAdd, c.officerRows } end },
    { key = "bank_scope", get = function() local c = bankC(); return { c.scopeHead, c.scopeLabel, c.scope } end },
    { key = "bank_share", get = function() return withLabel(bankC().share) end },
})

-- GF-063-A (D-038 補充①): 公會銀行 is a page of its own (GuildBankUI.PAGE_ID);
-- its words moved here from 臨時黑箱's list.
H.register("guildbank", {
    { key = "gt_open", get = function() return ns.GuildBankUI.pg.strip and ns.GuildBankUI.pg.strip.buttons end },
    -- 存款與紀錄 (GuildBankUI's view)
    { key = "gb_money", get = function() local c = ns.GuildBankUI.c; return { c.moneyLabel, c.money } end },
    { key = "gb_sums", get = function() local c = ns.GuildBankUI.c; return { c.sum7, c.sum30 } end },
    { key = "gb_filter", get = function() return ns.GuildBankUI.c.filters end },
    { key = "gb_search", get = function() local c = ns.GuildBankUI.c; return { c.searchLabel, c.search } end },
    { key = "gb_list", get = function() local c = ns.GuildBankUI.c; return { c.heads, c.rows } end },
    { key = "gb_month", get = function() local c = ns.GuildBankUI.c; return { c.monthLabel, c.monthDrop } end }, -- GF-018-E
    { key = "gb_export", get = function() return ns.GuildBankUI.c.export end },
    { key = "gt_list", get = function() local c = ns.GuildThanksUI.c; return { c.heads, c.rows } end },
    { key = "gt_me", get = function() return ns.GuildThanksUI.c.me end },
    { key = "gt_hide", get = function() return ns.GuildThanksUI.c.hides end },
    { key = "gb_warn", get = function() local c = ns.GuildBankUI.c; return (c.warn and c.warn:GetText() ~= "") and c.warn or nil end },
})

---------------------------------------------------------------------------
-- 冒險業務
---------------------------------------------------------------------------

H.register("adventure", {
    { key = "adv_new", get = function() return ns.AdventureUI.newButton end },
    { key = "adv_worker", get = function() return ns.AdventureUI.workerButton end },
    { key = "adv_calendar", get = function() return ns.AdventureUI.calendarButton end },
    { key = "adv_lfg", get = function() return ns.AdventureUI.lfgButton end },
    { key = "adv_tabs", get = function() return { ns.AdventureUI.activeTab, ns.AdventureUI.endedTab } end },
    { key = "adv_rules", get = function() return ns.AdventureUI.rulesButton end },
    { key = "adv_search", get = function() return { ns.AdventureUI.searchLabel, ns.AdventureUI.searchBox } end },
    { key = "adv_kind", get = function() return { ns.AdventureUI.kindLabel, ns.AdventureUI.kindDrop } end },
    { key = "adv_zone", get = function() return ns.AdventureUI.zoneButton end },
    { key = "adv_room", get = function() return withLabel(ns.AdventureUI.roomBox) end },
    { key = "adv_list", get = function() return ns.AdventureUI.scrollFrame() end },
    { key = "adv_invite", get = function() -- GF-021-B2: the first 邀請 shown in the list
        for _, r in ipairs(ns.AdventureUI.rowFrames() or {}) do if r.invite and r.invite:IsShown() then return r.invite end end
    end },
    { key = "adv_clear", get = function() return ns.AdventureUI.clearButton end },
    { key = "adv_next", get = function() return ns.AdventureUI.nextInvite end },
    -- 0.16.54 (GF-035-D): the cross-guild filter bar and channel words (nil while off).
    { key = "adv_xg", get = function()
        local U = ns.AdventureUI
        return (U.xgBar and U.xgBar:IsShown()) and { U.xgBar, U.xgHint } or nil
    end },
})

-- GF-021-B: 邀請到冒險單 (a frame of its own): its 「說明」 the first time it opens.
local function inv() return ns.AdventureUI.inviteFrame() end
H.register("advinvite", {
    { key = "inv_count", get = function() return inv().count end },
    { key = "inv_recent", get = function() local f = inv(); return { f.recentHead, f.recent } end },
    { key = "inv_name", get = function() local f = inv(); return { f.nameHead, f.name, f.nameGo, f.nameTell } end },
    { key = "inv_roster", get = function()
        local f = inv()
        local out = { f.rosterHead, f.search }
        for _, r in ipairs(f.rows) do if r:IsShown() then out[#out + 1] = r end end
        return out
    end },
})
if ns.AdventureUI and type(ns.AdventureUI.openInvite) == "function" then
    local openInvite = ns.AdventureUI.openInvite
    ns.AdventureUI.openInvite = function(...)
        local f = openInvite(...)
        if f and not f.gfHelpButton then H.attach(f, "advinvite") end
        return f
    end
end

H.POPUP[ns.AdventureUI.TICKET_NAME] = "ticket"
local function ticket() return popup(ns.AdventureUI.TICKET_NAME) end
H.register("ticket", {
    { key = "ticket_dest", get = function() local f = ticket(); return { f.destIcon, f.destName, f.dest, f.destQuest } end },
    { key = "ticket_roles", get = function()
        local out = {}
        for _, g in pairs(ticket().roleGroups) do out[#out + 1] = { g.icon, g.text } end
        out[#out + 1] = ticket().roleEdit -- GF-073-A
        return out
    end },
    { key = "ticket_slots", get = function() local f = ticket(); return { f.slotChips, f.addSlot } end },
    { key = "ticket_note", get = function() return ticket().note end },
    { key = "ticket_more", get = function() local f = ticket(); return { f.moreToggle, f.moreSummary } end },
    { key = "ticket_mode", get = function() local f = ticket(); return { withLabel(f.direct), withLabel(f.consent) } end },
    { key = "ticket_tags", get = function()
        local out = {}
        for _, b in ipairs(ticket().tagList) do out[#out + 1] = withLabel(b) end
        return out
    end },
    { key = "ticket_lfg", get = function() return withLabel(ticket().lfgCheck) end },
    { key = "ticket_go", get = function() return ticket().go end },
    { key = "ticket_xg", get = function() return withLabel(ticket().xgCheck) end }, -- 0.16.54 GF-035-D (hidden while off)
})

H.POPUP[ns.AdventureUI.CALENDAR_NAME] = "calendar"
local function cal() return popup(ns.AdventureUI.CALENDAR_NAME) end
H.register("calendar", {
    { key = "cal_week", get = function() local f = cal(); return { f.prev, f.weekLabel, f.next } end },
    { key = "cal_legend", get = function() return cal().legend end },
    { key = "cal_view", get = function() return cal().views.buttons end },
    { key = "cal_days", get = function() return cal().cells end },
    { key = "cal_list", get = function() local f = cal(); return { f.dayLabel, f.list } end },
})

-- GF-UI-U: 選擇任務 (a frame of its own, not a pop-up window): its 「說明」
-- left of the X the first time it opens.
local function qp() return ns.AdventureUI.questPickerFrame() end
local function shownOnly(list)
    local out = {}
    for _, x in ipairs(list or {}) do if x:IsShown() then out[#out + 1] = x end end
    return out
end
H.register("questpicker", {
    { key = "qp_all", get = function() return withLabel(qp().all) end },
    { key = "qp_zones", get = function() return shownOnly(qp().zoneRows) end },
    { key = "qp_whole", get = function()
        local out = {}
        for _, b in ipairs(shownOnly(qp().wholes)) do out[#out + 1] = withLabel(b) end
        return out
    end },
    { key = "qp_back", get = function() return qp().back end },
    { key = "qp_quests", get = function() return shownOnly(qp().rows) end },
    { key = "qp_pages", get = function() local f = qp(); return { f.prev, f.pageText, f.next } end },
    { key = "qp_done", get = function() return qp().done end },
})
if ns.AdventureUI and type(ns.AdventureUI.questPicker) == "function" then
    local openPicker = ns.AdventureUI.questPicker
    ns.AdventureUI.questPicker = function(...)
        local f = openPicker(...)
        if f and not f.gfHelpButton then H.attach(f, "questpicker") end
        return f
    end
end

---------------------------------------------------------------------------
-- 冒險指南
---------------------------------------------------------------------------

local SB = ns.SleepingBag
H.register(SB and SB.ID or "sleepingbag", {
    { key = "sb_progress", get = function() return SB.progressLine end },
    { key = "sb_mode", get = function() return SB.modeButton end },
    { key = "sb_steps", get = function() return { SB.backButton, SB.stepLabel, SB.nextButton } end },
    { key = "sb_reveal", get = function() return SB.revealButton end },
    { key = "sb_map", get = function() return SB.mapButton end },
    { key = "sb_size", get = function() return { SB.sizer.minus, SB.sizer.plus } end },
    { key = "sb_reset", get = function() return SB.resetButton end },
    { key = "sb_hint", get = function() return { SB.hintLine, SB.jumpButton } end },
    { key = "sb_body", get = function() return SB.scroll end },
})

-- GF-053-B: 龍火護符 (AttuneGuide loads after this file).
H.TEXT.ag_status = { "龍火護符任務", "你陣營的整條任務，一頁看完；有顏色的地名點一下打開那一區的地圖。標「未確認」的是攻略說法不一或還沒在遊戲裡核對的地方。" }
H.TEXT.ag_map = { "看目前這一步", "打開你現在要做的那一步所在地區的世界地圖（戰鬥中不能開）。" }
H.TEXT.ag_size = { "字的大小", "把下面的文字調大或調小，和睡袋指南用同一個大小。" }
H.TEXT.ag_body = { "步驟", "依你自己的任務紀錄自動標完成、進行中，後面的步驟做了的寫已過；讀不到就都不標。這一頁只給你自己看，不分享給任何人。" }
local function ag() return ns.AttuneGuide or {} end
H.register("attuneguide", {
    { key = "ag_status", get = function() return ag().statusLine end },
    { key = "ag_map", get = function() local b = ag().mapButton; return b and b:IsShown() and b or nil end },
    { key = "ag_size", get = function() local s = ag().sizer; return s and { s.minus, s.plus } end },
    { key = "ag_body", get = function() return ag().scroll end },
})

-- GF-007-E: 野外營地, 會友的營火 and its 剩餘時間 column.
local CU = ns.CampUI
H.TEXT.camp_friends = { "會友的營火", "有裝工具箱的會友自己放的營火（只是坐在火邊的不算），一列一個營火；名字或地圖太長被截掉時，滑鼠移上去看完整的。藍色的是公會外的人分享的（要打開跨公會和「營火也給公會外」才看得到），名字只在同隊時顯示。" }
H.TEXT.camp_time = { "剩餘時間", "放營火的會友估計還剩多久（營火以約 14 分鐘估計，寧可估短），每分鐘自己往下算；時間到了，或放營火的會友看到營火熄了，就消失。" }
H.TEXT.camp_mapsw = { "地圖上的營火", "勾起來，世界地圖上會標出會友的營火，標記下面的小字就是剩餘時間。" }
-- 0.16.56 (GF-038-A): 位面 on the camp page's top row.
H.TEXT.camp_layer = { "顯示位面", "打開後，看得到放營火的人（或同隊時遊戲說看得到）時，營火的時間後面加「同位面」；判斷不了就不寫。同隊時，遊戲說隊友在別的位面才寫「不同位面」，其他寫「位面不明」。" }
H.TEXT.camp_probe = { "位面探測", "兩位會友在 2 分鐘內各按一次，看你們在不在同一個位面；站近一點、互相點對方再按比較準。只送給公會，看不出來就寫「位面不明」。" }
H.register(ns.Camp and ns.Camp.ID or "camp", {
    { key = "camp_layer", get = function() local w = ns.Layer and ns.Layer.widgets; return w and w.switch and withLabel(w.switch) end },
    { key = "camp_probe", get = function() local w = ns.Layer and ns.Layer.widgets; local b = w and w.button; return b and b:IsShown() and { b, w.status } or nil end },
    { key = "camp_friends", get = function() local w = CU and CU.widgets; return w and { w.friendsHead, w.rows } end },
    { key = "camp_time", get = function() local w = CU and CU.widgets; return w and w.friendHeads and w.friendHeads.time end },
    { key = "camp_mapsw", get = function() local w = CU and CU.widgets; return w and w.map and { w.map, w.map.label } end },
})

-- 0.16.56 (GF-039-A): 職工名冊「所有人」 (only while 跨公會（測試中） is on).
H.TEXT.ev_card = { "我的名片", "決定別人在「所有人」看不看得到你，以及看得到哪些欄位（職業、等級、專業、想找什麼）；每個角色各自設定，預設不公開。「想找什麼」最多 40 字，有網址、賣金、代練等字樣存不進去。" }
H.TEXT.ev_list = { "所有人", "有裝工具箱、自己打開名片的人，只看得到他們自己選的資料，沒有位置，也看不到他的其他角色。「接單中」是他在委託頁設定的接單專業；按「配方」打開工匠配方頁看他會做什麼。" }
H.TEXT.ev_filter = { "篩選", "勾哪些就列出哪些人：同公會、其他公會、沒有公會、顯示黑名單；黑名單的人預設不顯示。" }
H.register(ns.Everyone and ns.Everyone.PAGE or "everyone", {
    { key = "ev_card", get = function() return ns.Everyone and ns.Everyone.cardButton end },
    { key = "ev_filter", get = function() return ns.Everyone and ns.Everyone.filterBar end },
})

---------------------------------------------------------------------------
-- 業務通知 (the list) and 事務設定 (同步與診斷)
---------------------------------------------------------------------------

H.register("notify", {
    { key = "notify_setup", get = function() return ns.NotifyUI.list().setup end },
    { key = "notify_read", get = function() return ns.NotifyUI.list().readAll end },
    { key = "notify_rows", get = function() local l = ns.NotifyUI.list(); return { l.rows, l.empty } end },
})

H.POPUP[ns.Diag.WINDOW_NAME] = "settings"
local function diag() return popup(ns.Diag.WINDOW_NAME) end
H.register("settings", {
    { key = "set_state", get = function() return diag().state end },
    { key = "set_personal", get = function() local h = ns.Diag.themeHint; return h and { h.text, h.button } end }, -- GF-064-A
    { key = "set_body", get = function() return diag().scroll end },
    { key = "set_export", get = function() return { diag().exportLabel, ns.Diag.exportTSVButton, ns.Diag.exportJSONButton } end },
    { key = "set_refresh", get = function() return ns.Diag.refreshButton end },
    { key = "set_minimap", get = function() return ns.Diag.minimapButton end },
    { key = "set_clear", get = function() return ns.Diag.clearButton end },
    { key = "set_test", get = function() return withLabel(ns.Diag.testCheck) end },
    { key = "set_report", get = function() return ns.Diag.reportButton end }, -- GF-UI-AA (nil: no link set)
    -- 0.16.54: the 「跨公會」 button sits in the scrolling text (set_body), so it has
    -- no frame of its own (Help never lays a frame over another); set_body says it.
})

---------------------------------------------------------------------------
-- 跨公會（測試中） (0.16.54, GF-035-A: CrossGuildUI.open, /gftk xg). CrossGuildUI
-- loads after this file: the window's name as written there (XGUI.WINDOW).
---------------------------------------------------------------------------

H.POPUP["GreenFangToolkit_CrossGuild"] = "crossguild"
local function xgPanel()
    local w = ns.CrossGuildUI and ns.CrossGuildUI.window()
    return w and w.panel
end
H.register("crossguild", {
    { key = "xg_on", get = function() local p = xgPanel(); return p and { withLabel(p.on), p.hint } end },
    { key = "xg_scope", get = function()
        local p = xgPanel()
        if not p then return nil end
        local out = { p.noGuild }
        for _, c in pairs(p.scope) do out[#out + 1] = withLabel(c) end
        return out
    end },
    { key = "xg_camp", get = function() local p = xgPanel(); return p and withLabel(p.camp) end },
    { key = "xg_recipes", get = function() local p = xgPanel(); return p and withLabel(p.recipes) end },
    { key = "xg_relay", get = function() local p = xgPanel(); return p and withLabel(p.relay) end },
    { key = "xg_black", get = function() local p = xgPanel(); return p and p.blackButton end },
})

---------------------------------------------------------------------------
-- GF-065-A: 重要道具 (KeyItemsUI loads after this file: its window's name as written there).
---------------------------------------------------------------------------

H.POPUP["GreenFangToolkit_KeyItems"] = "keyitems"
H.TEXT.ki_item = { "道具", "選要看哪一樣重要道具；現在只有龍火護符，以後加了別的會出現在這裡。" }
H.TEXT.ki_counts = { "人數", "有、沒有、還沒標各幾人（任務做完但身上沒有的算沒有），點一個只看那些人，再點一次看全部。預設只算最高等級，勾「全部等級」看每個人。" }
H.TEXT.ki_rank = { "誰可以標記別人", "目前誰可以幫別人標記；會長按右邊的鈕可以改，和名冊右鍵選單是同一個設定。" }
H.TEXT.ki_search = { "搜尋", "打名字只列出符合的人；勾「只看在線」只看現在在線的。" }
H.TEXT.ki_list = { "名單", "每個人的狀態和從哪裡知道（本人回報或某某標記）；有權限的人按「有」「沒有」「清除」一下就標好，不用確認。灰色的按鈕是你不能改的，滑鼠移上去和名單下面那行會寫原因。" }
H.TEXT.ki_undo = { "復原", "收回你這次登入最後一個標記，可以連按。分享自己的狀態到個人頁面設定。" }
local function ki() return ns.KeyItemsUI and ns.KeyItemsUI.c or {} end
H.register("keyitems", {
    { key = "ki_item", get = function() local c = ki(); return c.item and { c.itemLabel, c.item } end },
    { key = "ki_counts", get = function()
        local c = ki()
        if not c.counts then return nil end
        local out = { withLabel(c.allLevels), c.scope }
        for _, b in pairs(c.counts) do out[#out + 1] = b end
        return out
    end },
    { key = "ki_rank", get = function() local c = ki(); return c.rankText and { c.rankText, c.rank and c.rank:IsShown() and c.rank or nil } end },
    { key = "ki_search", get = function() local c = ki(); return c.search and { c.search, withLabel(c.online) } end },
    { key = "ki_list", get = function() local c = ki(); return c.rows and c.rows[1] and { c.rows, c.why } end },
    { key = "ki_undo", get = function() local c = ki(); return c.undo and { c.undo, c.hint } end },
})

---------------------------------------------------------------------------
-- GF-064-A (D-038 ③④): 職工檔案 → 個人設定 (SettingsUI). prof_share and
-- set_location moved here with their switches.
---------------------------------------------------------------------------

H.TEXT.my_amulet = { "龍火護符", "打勾，公會名冊才看得到你的龍火護符有或沒有（只在公會內）；取消就撤回。" }
H.TEXT.my_raid = { "團本意願", "打勾，公會看得到你想去的團本與時段；取消就撤回，大家看到「沒分享」。想去哪些、哪些時段在團本意願視窗填。" }
H.TEXT.my_rec = { "參加評價", "打勾才記成交紀錄、可以推薦與被推薦；不打勾就是「不參加評價」，你給過的推薦一起收回。" }
H.TEXT.my_theme = { "外觀", "工具箱的名稱和配色，只記這隻角色；「自動」依公會。配色要按「重新載入介面」才會全部換好。" }
H.TEXT.my_other = { "在其他頁設定的", "要一邊看內容一邊設的（團本時段、我的服務、調貨所、保管公產、感謝名單、跨公會），這裡只寫現在的狀態，按「去設定」打開那一頁。" }
H.TEXT.my_notify = { "通知", "選哪些事要通知你、要不要在聊天框也說一聲（小鈴鐺的「設定」也打開這裡）。這些開關所有角色共用，職工單配對的三項只記這隻角色。" }
ns.Themes.register(H.TEXT.my_other)

local function myRow(key)
    local SU = ns.SettingsUI
    local r = SU and SU.controls.share[key]
    return r and { withLabel(r.box), r.desc, r.scope }
end
H.register("mysettings", {
    { key = "prof_share", get = function() return myRow("prof") end },
    { key = "my_amulet", get = function() return myRow("amulet") end },
    { key = "my_raid", get = function() return myRow("raid") end },
    { key = "set_location", get = function() return myRow("where") end },
    { key = "my_rec", get = function() return myRow("rec") end },
    { key = "my_theme", get = function()
        local c = ns.SettingsUI and ns.SettingsUI.controls
        return c and c.themeButtons and { c.themeButtons, c.themeScope, c.reload, c.reloadNote }
    end },
    { key = "my_other", get = function()
        local c = ns.SettingsUI and ns.SettingsUI.controls
        if not c then return nil end
        local out = {}
        for _, r in ipairs(c.other) do out[#out + 1] = { r.name, r.state, r.go } end
        return out
    end },
    { key = "my_notify", get = function()
        local c = ns.SettingsUI and ns.SettingsUI.controls
        if not (c and c.notify) then return nil end
        local out = { c.notifyNote }
        for _, b in ipairs(c.notify) do out[#out + 1] = { b, b.text } end
        return out
    end },
})

---------------------------------------------------------------------------
-- GF-067-A (D-038 ③, GF-064-A §三): 自動集料, 手動刊登, 分享的餘料 (調貨所)
-- and 感謝名單 (不要列出我) are switches on 個人設定. Their entries move with
-- them (appended here: the lines above stay as they were); the old places
-- keep one line of state and 「個人設定」.
---------------------------------------------------------------------------

local function entryOf(page, key)
    for i, e in ipairs(H.pages[page] or {}) do if e.key == key then return e, i end end
    return nil
end
local function drop(page, key)
    local _, i = entryOf(page, key)
    if i then table.remove(H.pages[page], i) end
end
local function hintParts(h) return h and { h.text, h.button } end

H.TEXT.supply_personal = { "自動集料與手動刊登", "現在開或關；要改按「個人設定」，在「物資調度」那一區。這台電腦所有角色共用。" }
H.TEXT.supply_auto_help = { "集料項目", "列出自動集料會看哪些物品；分享的餘料要算哪裡在「個人設定」改。" }
H.TEXT.my_share_all = { "分享的餘料", "分享給公會的「可能多幾個」要算哪裡：全部＝行囊、材料袋、銀行、信箱（未收）；只算身上＝行囊和材料袋。缺幾個一律四處都算。" }
H.TEXT.my_thanks = { "感謝名單", "打勾，捐款累積達到門檻時公會的感謝名單列出你；取消前會先問一次。每個角色各自設定。" }
H.TEXT.gt_me = { "感謝名單", "你有沒有列在感謝名單上；要改按「個人設定」。每個角色各自設定。" }
H.TEXT.my_other = { "在其他頁設定的", "要一邊看內容一邊設的（團本時段、我的服務、保管公產、跨公會），這裡只寫現在的狀態，按「去設定」打開那一頁。" }
ns.Themes.register(H.TEXT.my_other)

drop("supply", "supply_auto")
drop("supply", "supply_manual")
H.register("supply", {
    { key = "supply_personal", get = function() return hintParts(ns.SupplyUI.personalHint) end },
})
do
    local e = entryOf("supply", "supply_auto_help")
    if e then e.get = function() return ns.SupplyUI.itemsButton end end
    e = entryOf("guildbank", "gt_me")
    if e then e.get = function() return hintParts(ns.GuildThanksUI.c.meHint) end end
end

local function supplyRow(key)
    local SU = ns.SettingsUI
    local r = SU and SU.controls.supply[key]
    return r and { r.name, r.pair, r.desc, SU.controls.supplyScope }
end
H.register("mysettings", {
    { key = "my_thanks", get = function() return myRow("thanks") end },
    { key = "supply_auto", get = function() return supplyRow("auto") end },
    { key = "supply_manual", get = function() return supplyRow("manual") end },
    { key = "my_share_all", get = function() return supplyRow("shareAll") end },
})
