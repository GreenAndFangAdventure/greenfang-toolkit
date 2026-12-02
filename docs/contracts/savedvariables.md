# 契約：AddOn ↔ GF Sync（SavedVariables）

- 版本：`schemaVersion = 2`
  - 2026-11-17 claude：初版
  - **2026-11-20 claude-addon：v2 擴充（D-014）**。新 kind `member.share`、`recipe.names`；共通欄位 `capturedAtServer`；`character.self.recipes`；頂層 `share`；outbox 上限；通則 §2a。依 claude-sync 審查（`claude-sync_D-014-contract-review.md`）修正後定稿
  - **2026-11-20 claude-addon：D-015**。工具箱沒有開關了：`sync.enabled` 固定為 `true`、`sync.shareLocation` 不再使用；`withdrawn` 只剩 `recipes`（放棄專業）
  - **2026-11-20 claude-addon：GF-001-D14（AddOn 0.10.0，claude-pm 指派）**。第 4 段上線：開始寫 `member.share`、`recipe.names`、`capturedAtServer`、`character.self.recipes`，不再寫 `member.report`。outbox 上限改成依名冊人數（§2f）。`member.share` 的寫入時機和配方 ID 的分批（§member.share）。GFTKS 的目錄分桶（§遊戲內互傳）。格式（欄位、形狀）沒有改
  - **2026-11-23 claude-pm：GF-006-B（AddOn 0.11.0，製作與訂單）**。`character.self` 和 `member.share` 的 payload 多一個選填欄位 `crafting`（§crafting）；GF Sync 的 `member.share` 白名單要加上它（§3 第 8 點）。其餘格式不變。依據：規格 `GF-006_crafting-orders_v1.0.md`（內部 repo）R-4.x～R-9.3
  - **2026-11-23 claude-pm：GF-002-B（AddOn 0.12.0，冒險單與職工單）**。`character.self` 和 `member.share` 的 payload 多一個選填欄位 `adventure`（§adventure）；GF Sync 的白名單要加上它。`crafting` 補一句：結案結果每次從所有半份重新計算。依據：規格 `GF-002_adventure-tickets_v1.0.md`（內部 repo）
  - **2026-12-02 claude-pm（GF-018）：v1.7 草案（`guild.bankMoney`；待 GearBot 與 claude-sync 確認，未定稿）**。對應 upload-api v1.7 草案。`schemaVersion` 仍是 2。改了這些：
    - 新 kind `guild.bankMoney`：公會銀行金幣收支，只有上傳電腦寫（§guild.bankMoney）
    - `roster.snapshot.members[].guildRankIndex`（§roster.snapshot）
    - §2b kind 列表、§2f outbox 上限、§3 第 1、5 點、新的 §3 第 12 點、§4、附註

    待確認的問題見 upload-api §9.10。
    **2026-12-02 依 GearBot 審閱修正（PR #62）**：
    - §guild.bankMoney：定期重送（`round`，寫進 entry `id`）；版本規則與 upload-api §9.3 一致（寫出的內容改變才升版，未到門檻照舊輸出原值）；觀測加 `digest`、同一 `obsID` 內容不變；`merged` 觀測只當診斷證據；`actorGUID` 不是身分證明；`revisedAt` 必填
    - 移除回執上線前的過渡刪除；佇列滿改記溢位紀錄 `overflow`
    - §3 第 12 點：白名單加 `round`、`overflow`；回執帶作用域與 `held`
- 依據：D-003（兩者解耦，只透過 SavedVariables 交換資料）、D-008、D-009、D-011、D-014、D-015
- 負責方：AddOn 負責寫，GF Sync 只讀。要改這份契約，必須先在 `collab/QUESTIONS.md` 提出，並同時通知 AddOn 和 GF Sync 兩邊的負責人

## 1. 名稱（發布後不可改）

| 項目 | 值 | 狀態 |
| --- | --- | --- |
| 遊戲內顯示名稱 | TOC `## Title: 綠皮冒險工具箱`（其他語系也顯示同一個名稱） | 已採納（D-005） |
| 作者／公會 | TOC `## Author: 綠皮與獠牙冒險事務所` | 已採納（D-005） |
| AddOn 資料夾（技術名稱，玩家看不到） | `GreenFangToolkit`（只用英數字，避免中文路徑在 CurseForge、解壓縮、Windows 編碼上出問題） | 已採納（D-005） |
| 帳號層級 SavedVariables | `GreenFangToolkitDB` → 檔案 `WTF/Account/<帳號>/SavedVariables/GreenFangToolkit.lua` | 已採納（D-005） |
| 斜線指令 | `/gftk`、`/綠皮`（0.9.0 起；`/gf` 拿掉，因為 GuildForge 也用） | 已採納（D-005、D-014） |
| 舊資料遷移 | 第一次載入時若偵測到 `GFGuildRosterDB`，把設定與最後一份快照搬進新表；舊表保持原樣，不刪除 | GF-000 |

GF Sync 會掃描 `<WoW>/_forever_/WTF/Account/*/SavedVariables/GreenFangToolkit.lua`。有多個帳號資料夾時，每個檔案各自處理。

## 2. 結構

```lua
GreenFangToolkitDB = {
  schema = "gf.toolkit",
  schemaVersion = 2,
  addonVersion = "0.10.0",
  settings = { ... },            -- 介面設定，GF Sync 忽略
  sync = {
    enabled = true,              -- 0.9.1 起固定為 true（D-015：裝了工具箱就會同步，沒有開關）；舊存檔的 false 在載入時改回 true
    noticeShown = true,          -- 第一次說明顯示過了沒
    noticeVersion = 4,           -- 說明的版本；說明加了新內容時會再顯示一次（2 = 提到所在地，0.7.0；3 = 提到分享給公會成員，0.8.0；4 = D-015 的新說明，0.9.1）
    -- shareLocation：0.9.1 起不再使用（D-015：所在地一律分享）；舊存檔的值在載入時清除。GF Sync 本來就不讀
    outbox = { <entry>, ... },   -- 待上傳的資料，上限見 §2f
  },
  peers = { ["測試乙-測試伺服器"] = { ... } },  -- 0.8.0 起：公會成員的資料，給名冊畫面用；GF Sync 忽略
  share = { ... },               -- 0.9.0 起：遊戲內分享的記錄（GFTKS 協定，docs/research/share-design-d014.md）；GF Sync 忽略
}
```

### 2a. 通則（每一種 kind 都適用）

1. **每一筆 entry 都要有共通欄位**：`id`、`kind`、`capturedAt`（數字）、`game`、`uploader`、`payload`。0.9.0 起再加 `capturedAtServer`。沒有共通欄位的 entry，GF Sync 當成格式錯誤丟掉。
2. **entry 的內容改變時，一定要換新的 `id`。** GF Sync 用 `id` 判斷「已經回覆過」，同一個 `id` 不會再送。合併、改寫、重寫都算改變，`recipe.names` 合併時也一樣。
3. **空的表格不要寫那個鍵。** Lua 的空表格轉 JSON 時會變成 `[]`，不是 `{}`。例如沒有配方就不寫 `recipes`，沒有撤回就不寫 `withdrawn`。
4. 以 skillLineID、配方 ID 為鍵的表格，一律用**字串**鍵（`["171"]`），不用數字鍵。
5. 每個欄位都可能缺少；缺少代表「沒有提供」，不代表「空的」。

### 2b. entry 共通欄位

```lua
{
  id = "Player-1234-ABCDEF01:1763370000:character.self",  -- 掃描者GUID:capturedAt:kind，全域唯一
  kind = "character.self" | "roster.snapshot" | "member.report" | "member.share" | "recipe.names"
       | "guild.bankMoney",          -- v1.7 草案：只有上傳電腦會寫（§guild.bankMoney）
  capturedAt = 1763370000,        -- Unix 秒，遊戲客戶端的 time()
  capturedAtServer = 1763370004,  -- 0.9.0 起：GetServerTime()。網站比新舊、檢查「未來」時優先用這個；沒有時退回 capturedAt
  game = { world = "forever", interface = 16001, realm = "...", locale = "zhTW" },
  uploader = { guid = "...", name = "...", fullName = "名字 姓氏", realm = "...", faction = "Horde", guild = "...", guildRank = "..." },
  payload = { ... },
}
```

### kind = `character.self`（可信度較高：角色本人回報）

每次登入、升級、專業變動時寫一筆。同一個角色在 outbox 裡只保留最新一筆。

```lua
payload = {
  level = 32, class = "德魯伊", classToken = "DRUID", race = "牛頭人", raceID = 6,
  professions = { { name = "製皮", skillLineID = 165, rank = 151, max = 225 }, ... },
  location = { zone = "雷霆崖", subZone = "長者高地" },   -- 0.7.0 起，見下方
  recipes = {                                              -- 0.9.x 第 4 段起；沒開過專業視窗的專業不會出現；全部沒有就不寫
    ["171"] = { recordedAt = 1763369000, hash = "3fz9q", ids = { 2329, 2330, 3170 } },  -- ids 由小到大
  },
}
```

- `uploader.fullName`（0.10.0 起，GF-001-D24）：角色全名「名字 姓氏」，跟遊戲內公會名冊顯示的一樣（中間是一般空白 U+0020），例如 `"測試甲 長姓氏"`。網站的名冊（Blizzard API）存的是全名，`uploader.name`（`UnitName`，只有名字）對不上。只用 GUID 在公會名冊裡找，**絕不猜**；名冊還沒載入、找不到就**不寫這個欄位**。登入的 `character.self` 會先等名冊（最多約 30 秒），讓第一筆就帶全名。`uploader.name` 不變
- `member.share` 的 `payload.subject.fullName`（0.10.0，GF-001-D24）：名冊上這位成員的全名（去掉「-伺服器」）。網站先用 `guid`，沒有才用 `fullName`
- `game.realm`、`uploader.realm`（0.9.7 起，GF-001-D23）：**一定不是空字串**。遊戲給不出伺服器名稱時（2026-11-21 起 `GetRealmName()` 會回傳空字串），AddOn 用這個角色上次記住的名稱（`settings.realms`，GF Sync 不讀），還是不知道就**不寫**這一筆。0.9.5、0.9.6 留下的空伺服器項目，知道名稱後會補上
- `professions`（0.9.7 起）：遊戲列出了專業、但名稱讀不到時，不寫成 `{}`（那會變成「沒有專業」）：沿用上一筆的專業，沒有上一筆就**整個欄位不寫**。網站和 GF Sync 看到沒有這個欄位，要保留原本的專業資料。`{}` 只代表真的沒有專業
- `recipes[*].recordedAt`：開專業視窗、讀到清單時的 `GetServerTime()`。`hash` 是 AddOn 對這份清單算的雜湊，用來判斷「內容一樣」。

**`location`（0.7.0 起，D-009）**

- 只會出現在 `character.self`、`member.report`、`member.share`（形狀不同，見各節）。`roster.snapshot` 永遠沒有這個欄位。
- `character.self` 的 `location` 代表**角色本人**寫入那一刻的位置，通常是登出時。
- `zone`：`GetZoneText()` 的結果（取不到時改用 `C_Map`），一定是非空字串。
- `subZone`：`GetSubZoneText()` 的結果；空字串或和 `zone` 相同時**省略**。
- 整個 `location` 可能不存在：客戶端取不到位置。0.9.1 起沒有「不分享所在地」的開關（D-015）。
- 欄位名稱刻意用 `location`，不叫 `zone`：GF Sync 對其他地方「移除 zone 和 online」的保護不變（§3 第 6 點）。
- 不會有在線狀態。

### kind = `roster.snapshot`（可信度較低：某位成員看到的整份公會名冊）

規則同 v0.3.1：名冊數量必須完整才寫入。同一個公會在 outbox 裡只保留最新一份。

```lua
payload = {
  total = 115,
  members = { { name = "Name-Realm", guid = "...", level = 30, classToken = "...",
                race = "...", raceID = 6, guildRank = "...", guildRankIndex = 3,   -- guildRankIndex：v1.7 草案
                professions = { "採礦", "鍛造" }, professionSource = "guild" } },
}
```

**不包含 `zone` 和 `online`**（D-003）。AddOn 遊戲內的名冊畫面仍可顯示這兩項，只是不會寫進 outbox。

- **`guildRankIndex`（v1.7 草案，待確認：Q5a、Q5b）**：
  - 遊戲 `GetGuildRosterInfo` 的階級序號，選填，整數 0..9，0＝會長。讀不到就不寫（不寫 0）。
  - `guildRank` 照舊是階級名稱。
  - 網站只把 **owner 指定裝置**上傳的名冊階級用來判斷誰是幹部（upload-api §9.8）。其他裝置的名冊照舊只補缺漏。
  - GF Sync 對名冊成員只移除 `zone`、`online`、`location`（§3 第 6 點），這個欄位照傳，不用改 GF Sync。

### kind = `member.report`（0.8.0 起，D-011；0.9.x 第 4 段起由 `member.share` 取代）

收到公會成員**本人**在遊戲內分享的資料時寫一筆，由**收到的人**的 GF Sync 上傳。**AddOn 0.10.0（第 4 段）起不再寫這種 kind**；舊存檔裡的會留在 outbox，直到被上限擠掉。GF Sync 和網站繼續接受舊的。

- `uploader`：收到的那個角色，規則和 `character.self` 一樣，必須在目標公會。
- `id`：`<uploader GUID>:<capturedAt>:member.report:<subject GUID 或名字>`，`capturedAt` 是收到並寫入的時間。
- 同一個 `subject` 在 outbox 只保留最新的一筆。
- `subject` 一定是遊戲伺服器在 `CHAT_MSG_ADDON` 標示的發送者本人，而且在收到者看到的公會名冊裡。

```lua
payload = {
  subject = { name = "測試乙-測試伺服器", realm = "測試伺服器", guid = "Player-0000-0000000B",
              fullName = "測試乙 姓氏" }, -- guid、fullName 來自收到者的名冊，可能沒有（0.9.8 起有 fullName；0.10.0 不再寫 member.report）
  reportedAt = 1763373590,   -- 發送者觀察到這些資料的時間（Unix 秒）
  level = 61, classToken = "WARRIOR",
  professions = { { name = "採礦", skillLineID = 186, rank = 300, max = 300 }, ... }, -- 包括烹飪、釣魚、急救
  location = { zone = "奧格瑪", subZone = "力量谷" },  -- 發送者有送所在地時才有（0.9.1 起一律送，D-015）
}
```

- `reportedAt` 比收到的時間晚超過 10 分鐘的訊息，AddOn 會丟掉。

### kind = `member.share`（0.9.x 第 4 段起，D-014；轉傳的資料）

一位成員（subject）在 outbox 只有一筆，內容是 AddOn 所知道的這位成員**每個欄位的最新值**。每個欄位各自帶「原作者觀察到這個值的伺服器時間」，網站依欄位比新舊。

```lua
{
  id = "<uploader GUID>:<capturedAt>:member.share:<subject GUID>",
  kind = "member.share",
  capturedAt = ..., capturedAtServer = ...,
  game = {...}, uploader = {...},           -- uploader 規則同 character.self，必須在目標公會
  payload = {
    subject = { guid = "Player-0000-0000000B", name = "測試乙-測試伺服器", realm = "測試伺服器",
                fullName = "測試乙" }, -- 0.10.0 起（GF-001-D24），名冊上的全名
    level      = { value = 61, recordedAt = 1763373590, via = "author" },
    classToken = { value = "WARRIOR", recordedAt = 1763373590, via = "author" },
    professions = { recordedAt = 1763373590, via = "relay",
                    value = { { skillLineID = 186, name = "採礦", rank = 300, max = 300 }, ... } },
    location   = { recordedAt = 1763373000, via = "relay", value = { zone = "奧格瑪", subZone = "力量谷" } },
    recipes    = { ["164"] = { recordedAt = 1763300000, via = "relay", hash = "3fz9q", ids = { 2660, 2661 } },
                   ["171"] = { recordedAt = 1763390000, via = "relay", hash = "1k2ab" } },  -- 沒有 ids：只確認時間
    withdrawn  = { recipes = { ["202"] = 1763385000 } },   -- 只有放棄專業（D-015）
  },
}
```

- **欄位的形狀**：`level`、`classToken`、`professions`、`location` 都是 `{ value, recordedAt, via }`；`recipes[<skillLineID>]` 是 `{ recordedAt, via, hash, ids? }`；`withdrawn` 是數字或數字表。除此之外不會有別的鍵。
- `via`：`"author"`（上傳者直接從原作者收到）或 `"relay"`（經過其他成員轉傳）。只是參考，不影響新舊規則。
- `subject`：只有 `guid`、`name`、`realm`；`name` 必填。
- `professions.value[*]`：只有 `skillLineID`、`name`、`rank`、`max`。`name` 是**上傳者**的客戶端翻譯的，網站以 `skillLineID` 為準。
- **`location`**：`{ value = { zone, subZone }, recordedAt, via }`，`zone`、`subZone` 的規則同 `character.self`。D-015 起所在地一律分享和轉傳，沒有開關。
- **`recipes`**：
  - 那個專業的清單內容（`hash`）和這位上傳者上一次寫進 outbox 的不一樣時，才帶 `ids`。
  - 只有時間往後推時，只寫 `recordedAt`、`via`、`hash`，**不帶 `ids`**，以免每次重送約 4 KB。
- **`withdrawn`**（墓碑）：只有 `recipes[<skillLineID>]`，代表原作者在這個時間放棄了那個專業，是為了資料正確。D-015 拿掉了隱私用的撤回（關閉同步、關閉分享所在地），所以不會有 `all`、`location`。沒有撤回就不寫 `withdrawn`。
- **什麼時候寫**：只在登出（含 `/reload`）時寫，戰鬥中不寫。只寫目標公會名冊上的成員，不寫上傳者自己。
- **什麼時候重寫**（避免每次登出都重送）：只有這位成員**任何一個欄位的內容（雜湊）改變**，或**某個欄位的時間比上一次寫入時往後推超過 6 小時**，才重寫這一筆。另外每 6 小時最多一次，把「時間有往後推、內容沒變」的成員也重寫（這部分不帶 `ids`）。什麼都沒變的成員，outbox 裡原本那筆保留不動。重寫時換新的 `id`（§2a 第 2 點），舊的那筆移除。
- **配方 ID 分批**（GF-001-D14，大公會）：
  - 一次登出最多帶 **50,000 個**配方 ID（約 1 MB），記錄時間最新的清單優先。超過的清單這次只寫 `recordedAt`、`via`、`hash`（**不帶 `ids`，而且 `hash` 和網站記下的可能不一樣**），下次登出再帶。網站照 upload-api §3 第 6 點：沒有 `ids`、`hash` 不一樣就略過，等帶 `ids` 的那一筆。
  - 帶過 `ids` 的項目，到下一個 session 的登出時改寫成不帶 `ids`（新的 `id`，內容只少了 `ids`），讓 outbox 不會留著每一份清單。
  - 同一份清單（同一個 `hash`）每 30 天再帶一次 `ids`，以防有一次沒上傳到。
- 上傳者自己不會有 `member.share`，用 `character.self`。

### kind = `recipe.names`（0.9.x 第 4 段起，D-014）

配方 ID 對名稱的表。網站沒有遊戲裡的 `C_Spell`，需要它才能顯示配方名稱。

```lua
{
  id = "<uploader GUID>:<capturedAt>:recipe.names",
  kind = "recipe.names",
  capturedAt = ..., capturedAtServer = ...,
  game = {...}, uploader = {...},           -- 共通欄位全部要有（§2a 第 1 點）
  payload = { locale = "zhTW", names = { ["2660"] = "粗製磨刀石", ["2661"] = "..." } },
}
```

- 只放這台電腦還沒放過的 ID，一筆最多 500 個；outbox 裡只保留一筆。只在登出時寫。
- 合併時新的名稱優先，剩下的位置放上一筆還在 outbox 的名稱；超過 500 個時，舊的名稱可能被擠掉（已經放過，不會再放）。
- 客戶端還不知道名稱的 ID 不放（之後再放）。一次登出最多讀 60 份配方清單找新名稱。
- 有新名稱要併入時，`capturedAt` 和 `id` 都換新（§2a 第 2 點）。
- `names` 是空的就不寫這一筆。

### kind = `guild.bankMoney`（v1.7 草案，GF-018 第一期：公會銀行金幣收支；GearBot 2026-12-02 審閱後修正，待再確認，未定稿）

遊戲的公會銀行金幣紀錄（`GetGuildBankMoneyTransaction`）只給種類、名字、金額，和「幾年幾月幾天幾小時前」：
- 沒有精確時間、沒有編號，也沒有 GUID
- 只留最近幾十行

工具箱把每一行換算成「大約時間 ± 誤差」，在**上傳電腦**上給一個穩定的事件 ID，經 GF Sync 上傳。網站怎麼收、怎麼去重、誰能看，見 upload-api §9。

（遊戲內的長期保存與匯出不需要 GF Sync，所有電腦都有；那些存在 `guildBank` 子表、不上傳，見附註。）

**誰會寫**：只有「上傳電腦」寫這個 kind。上傳電腦的條件：
- 工具箱在這次登入讀得到 GF Sync 寫的 `GreenFangToolkit_Inbox`（`WebOrders.gfSyncSignal()` 是 `inbox` 或 `folder`）
- 角色在目標公會（和其他 kind 一樣）
- 不是測試版
- 不在戰鬥中

其他電腦不建立上傳佇列、不寫這個 kind。

**資料從哪來**（第一期）：
- 上傳電腦自己打開公會銀行讀到的紀錄
- 會友在遊戲內分享來的 `GB` 記錄（GFTKS 群組，格式不變）

工具箱把兩者合併成同一份紀錄，每一行就是一個事件。

**寫入時機**：登出時（§4）。內容是佇列裡**所有還沒確認的事件**（`held` 的也算未確認）。

**分批**：
- 一個 entry 最多 500 個事件，而且估計的 JSON 不超過 600,000 bytes（每個事件以最長可能的值估）。
- 超過就分成多個 entry：`payload.part = 1..parts`，最多 6 個（3,000 個事件＝佇列上限）。
- 事件依 `firstSeenAt`、再依 `eventID` 排序後切。
- outbox 裡這個 kind 只保留**這次登出寫的那一組**：舊的全部移除再寫新的。未確認的事件還在佇列，下次登出會再帶，所以不會丟。

**定期重送**（回執遺失或過期時能自己修好；upload-api §2b、§2c）：
- `payload.round` 是重送輪次（整數，從 0 起）。
- 佇列裡最舊的未確認事件，若它目前的版本第一次寫進 outbox 已超過 **7 天**還沒有確認回執，`round + 1`。之後每 7 天最多再 +1。
- `round` 寫在 entry `id` 裡，所以內容沒變也會換 `id`，GF Sync 的「已回覆」紀錄擋不住，會再送一次。
- 網站對已處理過的事件重回完整逐事件結果（upload-api §2b），GF Sync 再把結果寫進回執（upload-api §2c）。

**entry `id`**：`<上傳者 GUID>:guild.bankMoney:r<round>:<part>/<parts>:<內容雜湊>`
- 內容雜湊：`payload` 依固定順序序列化後，算兩段 24 位元雜湊，用 base36 寫。
- 內容與 `round` 都一樣，`id` 就一樣，GF Sync 回覆過就不再送。
- 內容有任何改變（多一個事件、任一事件升版、觀測或區段變了）或 `round` 改變，`id` 就變（§2a 第 2 點）。
- 長度在 256 字元以內。

```lua
{
  id = "Player-0000-0000000A:guild.bankMoney:r0:1/2:k3x9q0m2a",
  kind = "guild.bankMoney",
  capturedAt = 1764660000, capturedAtServer = 1764660004,
  game = {...}, uploader = {...},          -- 同 §2b
  payload = {
    schemaVersion = 1,
    round = 0,
    part = 1, parts = 2,
    events = { <事件>, ... },              -- 1..500
    observations = { <觀測>, ... },        -- 只放這個 part 的事件提到的，1..1,000 個，obsID 不重複
    coverage = { <涵蓋區段>, ... },        -- 每個 part 都帶完整的一份，最多 50 段
    overflow = { <溢位紀錄>, ... },        -- 每個 part 都帶完整的一份，最多 50 段；沒有就不寫
  },
}
```

**事件**（一行遊戲紀錄；選填欄位缺少就是「沒提供」）：

| 欄位 | 型別 | 必填 | 範圍／格式 | 說明 |
|---|---|---|---|---|
| `eventID` | 字串 | 是 | `^m[0-9a-z]{2,10}$` | 上傳電腦第一次把這行加進合併紀錄時給的 ID，之後不變 |
| `revision` | 整數 | 是 | 1..1,000,000 | 寫出的內容改變就 +1（見「版本」） |
| `status` | 字串 | 是 | `active`、`revoked` | |
| `revokedReason` | 字串 | `revoked` 時必填 | `duplicate` | 只在 `revoked` 時出現 |
| `dupOf` | 字串 | 否 | 同 `eventID` 格式，不等於自己 | `duplicate` 時被保留的那一筆 |
| `kind` | 字串 | 是 | `deposit`、`depositSummary`、`withdraw`、`repair`、`withdrawForTab`、`buyTab`、`buyRename`、`refundRename`、`other` | 遊戲紀錄的種類；收支方向見 upload-api §9.4 |
| `rawKind` | 字串 | 否 | 1..32 個可列印 ASCII | 只在 `kind = other` 時：遊戲給的原字串 |
| `amount` | 整數 | 是 | 0..9,007,199,254,740,991（非負安全整數），單位銅 | |
| `actorName` | 字串 | 是 | 0..48 bytes UTF-8；不得含控制字元（U+0000–U+001F、U+007F–U+009F）與 `\|` | 遊戲紀錄裡的名字。`depositSummary` 一定是 `""` |
| `actorGUID` | 字串 | 否 | `Player-<數字>-<十六進位>` | **讀取當時**用那時的公會名冊、以名字配出來的：名冊完整而且只找到一人時才帶，不猜。**不是事件發生當時的身分證明**（upload-api §9.7）。`depositSummary` 不帶 |
| `at` | 整數 | 是 | Unix 秒（伺服器時間），≥ 1,577,836,800 | 大約時間：真實時間在 `at ± atError` 之間 |
| `atError` | 整數 | 是 | 60..34,560,000 | 誤差半寬（秒）。剛讀到時至少 1,800（遊戲只到小時），合併後可能縮小 |
| `firstSeenAt` | 整數 | 是 | Unix 秒 | 第一次被看到；所有版本都一樣 |
| `lastSeenAt` | 整數 | 是 | Unix 秒，≥ `firstSeenAt` | 最近一次被看到（網站取所有收到的最大值） |
| `obs` | 陣列 | 是 | 1..4 個不重複的觀測 ID | 看過這一行的觀測，最多 4 個：最早的 1 個加最近的 3 個。網站把所有版本、所有重送的 `obs` 取聯集 |
| `revisedAt` | 整數 | `revision ≥ 2` 時必填；`revision = 1` 時不可有 | Unix 秒 | 這一版產生的時間 |

- **`actorName` 是這個 kind 的例外**（owner 2026-12-02 決定）：遊戲紀錄只給名字、沒有 GUID，所以這個 kind 一定帶原始名字。網站怎麼綁定角色見 upload-api §9.7。其他新增的上傳仍照「不帶名字」的原則。

**觀測**（`observations`；「同一批」的證據，upload-api §9.5）：一次觀測是一份「同時存在的紀錄清單」。

| 欄位 | 型別 | 必填 | 範圍 | 說明 |
|---|---|---|---|---|
| `obsID` | 字串 | 是 | `^o[0-9a-z]{2,10}$` | `by`、`at`、`src`、`n`、`digest` 的雜湊。**同一個 `obsID` 的內容永遠不變**（upload-api §9.3） |
| `src` | 字串 | 是 | `read`、`merged` | `read`：上傳電腦自己開銀行，一次讀完的清單。`merged`：一位會友分享的 `GB` 記錄（他電腦裡合併後最新的 20 行） |
| `by` | 字串 | 是 | 作者 id（GUID 去掉 `Player-`） | 觀測者 |
| `at` | 整數 | 是 | Unix 秒 | `read`：讀的時間；`merged`：那筆記錄的作者時間 |
| `n` | 整數 | 是 | 0..200 | 那份清單的行數 |
| `digest` | 字串 | 是 | `^[0-9a-z]{2,10}$` | 清單內容的雜湊：每行的種類、名字、金額、`t`、`p`，依清單順序串起來算兩段 24 位元雜湊 |

- **共同出現**：兩個不同的 `eventID` 列在同一個 `obsID` 底下，代表它們同時出現在同一份清單。
  - **`read`**：一次讀到的每一行都是不同的行，所以這是「兩行」的**直接證據**。
  - **`merged`**：第一期**只是診斷證據**，不取得「永遠不是重複」的效力（upload-api §9.5 第 3 點）。工具箱的合併在兩次讀到的估計區間不重疊時，可能把同一行留成兩行，所以不能保證。
- 觀測只說「誰在什麼時候看到這些行同時存在」，**不說**那段期間的紀錄是完整的。完整與否看 `coverage` 與 `overflow`。

**涵蓋區段**（`coverage`）：

| 欄位 | 型別 | 必填 | 說明 |
|---|---|---|---|
| `from`、`to` | 整數 | 是 | Unix 秒，`from < to` |
| `src` | 字串 | 是 | 第一期只有 `read` |
| `reads` | 整數 | 是 | 組成這段的讀取次數 |
| `merged` | 布林 | 否 | `true`：為了守住 50 段的上限，把舊的空隙填起來了（有損） |

- 一次 `read`（遊戲有回答，而且 `n ≥ 1`）產生一段 `[最舊那行的 at + atError, 讀的時間]`。清單照時間排，所以最舊那行之後的紀錄一定都在這次清單裡。
- 重疊或相接的段合併成一段。
- `n = 0`、遊戲沒回答、只有會友分享（`merged` 觀測）：**不產生涵蓋區段**。
- 「連續」**只表示上傳電腦自己讀到的日誌是連續的**，不表示公會真的沒有別的收支。兩段之間的空隙、`merged = true` 的段、以及溢位紀錄的時段，都要當成「可能有漏」。
- 最多 50 段。超過時把最舊的兩段之間的空隙填起來，並標 `merged = true`。

**溢位紀錄**（`overflow`；佇列滿時沒排進上傳的行）：

| 欄位 | 型別 | 必填 | 說明 |
|---|---|---|---|
| `from`、`to` | 整數 | 是 | 沒排進佇列的那些行的時間範圍（`at − atError` 的最小值到 `at + atError` 的最大值） |
| `count` | 整數 | 是 | 行數 |

- 那些行**還在工具箱自己的紀錄裡**（近期或封存，見附註），不是只在遊戲的日誌裡。佇列空出位子後，工具箱給它們事件 ID 排進佇列，並把對應的溢位紀錄縮小或拿掉。
- 這些行如果在補排前就超過工具箱自己的保存期限被清掉，溢位紀錄就**永久保留**，網站照「可能有漏」顯示。

**工具箱的行為**（讓網站知道 ID 與版本怎麼來）：

- **事件 ID**：
  - 在上傳電腦的合併「新增一行」時給：流水號 +1，`eventID = "m"` 加上「上傳者作者 id、公會、`firstSeenAt`、流水號、這行的種類／名字／金額」的兩段雜湊。
  - 帶 `firstSeenAt`，所以存檔被刪、流水號從 1 重來，也不會撞到舊 ID。
  - 同一行之後被配對到，沿用原 ID。
- **版本**（和 upload-api §9.3 一致）：
  - **寫出的內容值**（事件表裡 `obs`、`lastSeenAt` 以外的欄位）一改變就 `revision + 1`，並寫 `revisedAt`。
  - 工具箱內部持續縮小時間誤差，但**只在**以下情況才把新值寫出（升版）：
    - 新的 `atError` ≤ 目前已寫出版本的一半
    - `at` 移動超過 1 小時
    - 後來才對到 `actorGUID`
    - 撤銷
  - 還沒到門檻時，照舊輸出目前版本的 `at`、`atError`。所以**同一個版本永遠送出同樣的內容**。
- **證據**：
  - `obs` 與 `lastSeenAt` 改變不升版，下次 entry 帶新的值。
  - 網站取聯集與最大值，所以工具箱只留最多 4 個 `obs` 也不會讓網站的證據變少。
  - 每個 `obsID` 一經產生，內容不再改。
- **修剪**：
  - 上傳電腦不修剪還沒確認的行。
  - 已確認的行修掉後留一份精簡索引（180 天、最多 10,000 行），晚到的同一行沿用舊 ID。
- **撤銷重複**：同種類、同名字、同金額、區間重疊，而且**從來沒有共同 `read` 觀測**的兩個 ID，視為同一行。撤銷 `firstSeenAt` 較晚的那個（`revokedReason = duplicate`、`dupOf`）並升版。有共同 `read` 觀測的永遠不合併。
- **佇列**：
  - 每個公會最多 3,000 個未確認事件，2,400 個時在同步與診斷頁和業務通知告警。
  - **滿了不收新事件，也不刪任何未確認事件**。沒排進去的行寫進 `overflow`（見上），並在同步與診斷顯示「n 行因上傳佇列已滿暫未排入」。
- **回執**：讀 `GreenFangToolkit_Receipts`（upload-api §2c），只處理作用域是自己公會鍵的行。只確認回執列出的**確切版本**，舊版回執不能確認新版。
  - `a`、`d`：確認。
  - `h`（待解析）：**不確認**，照常定期重送。
  - `x`＋`test_data`：清掉。
  - 其他 `x`：留在佇列、不再放進一般 outbox，在同步與診斷顯示原因。
- **沒有回執的時候**（GF Sync 還沒實作回執、或回執一直沒來）：事件**一律留在佇列**，靠定期重送；佇列滿了照上面的溢位處理。**沒有任何會刪除未確認事件的過渡規則**。

**存放位置**（GF Sync 不讀，見附註）：

```lua
GreenFangToolkitDB.guildBank = {
  v = 1,
  guilds = { [<公會鍵>] = { money, moneyAt, logRead, log = { { k, t, p, a, n, id }, ... } } },
                         -- GF-017 既有；v1.7 草案多 id：上傳電腦給的事件 ID（其他電腦沒有）
                         -- 遊戲內長期保存（封存、每月合計，GF-018 1a）也在這個公會表底下，不上傳
  upload = {             -- v1.7 草案，只有上傳電腦有
    v = 1,
    guilds = { [<公會鍵>] = {
      seq = 0, round = 0, roundAt = 0,
      events = { [<eventID>] = { <事件欄位>, q = { rev, sentRev, sentAt, tries, ackRev, held } } },
      obs = { [<obsID>] = { src, by, at, n, digest } },
      coverage = { { from, to, src, reads, merged }, ... },
      overflow = { { from, to, count }, ... },
      known = "<精簡索引>",
      receipts = { at, n },
      stats = { overflow, rejected, revoked, conflicts, held },
    } },
  },
}
```

**沒有 GF Sync 的電腦**：
- `guildBank.upload` 不建立。
- 已經建立過的（例如 GF Sync 被移除）保留不刪，只是不再收新事件、不寫 outbox。
- 同步與診斷顯示「這台電腦沒有 GF Sync：公會銀行收支只存在這台電腦並和會友互傳，不會上傳到網站」。

### 欄位 `crafting`（0.11.0 起，GF-006-B；`character.self` 和 `member.share` 共用）

製作服務（接單中、工匠報價）和訂單。每張訂單由客人、工匠各寫自己的那一半（`w`、`j`），網站依訂單 `id` 合併。`character.self` 放**上傳者自己**寫的那幾份；`member.share` 放 **subject** 寫的那幾份（轉傳來的）。

```lua
crafting = {
  services = {                          -- 工匠的製作服務；沒有就不寫
    recordedAt = 1763373590,            -- 原作者最後修改的伺服器時間
    value = {
      ["164"] = { active = true, fee = 10000, recipes = { ["2660"] = 500, ["2661"] = 0 } },
      ["171"] = { active = false },     -- 沒填預設工錢：不寫 fee
    },
  },
  orders = {                            -- 以訂單 id 為鍵；只放進行中、或結案 7 天內的單
    ["g3k9.mabc12"] = {
      w = { recordedAt = 1763373590,    -- 客人那一半（只有客人本人寫）
            src = "g", ver = 1, created = 1763370000,
            customer = "Player-0000-0000000A", crafter = "*", lock = "Player-0000-0000000B",
            recipe = 2660, item = 2862, qty = 5,
            mats = { ["2835"] = 5 },     -- 客人出的材料：物品 ID → 數量
            fee = 500, feeQuoted = 500, quote = 120,
            cst = "open", got = 2,
            close = "deal", closedBy = "customer", closeHow = "trade", closedAt = 1763373590 },
      j = { recordedAt = 1763373000,    -- 工匠那一半（只有工匠本人寫）
            jst = "delivered", gave = 5,
            acceptedAt = 1763371000, deliveredAt = 1763372500, deliveredHow = "mail",
            close = "deal", closedBy = "crafter", closeHow = "timeout", closedAt = 1763373000 },
    },
  },
}
```

- **`services.value[<skillLineID>]`**：`active`（布林，接單中）、`fee`（銅幣，專業預設工錢）、`recipes[<配方 ID>]`（銅幣，個別配方工錢）。**沒填的工錢不寫那個鍵**；`0` 代表免費（規格 R-4.4）。網站要把「沒有鍵」和 `0` 分開顯示。
- **訂單 `id`**：遊戲建立的是 `g` 開頭，網站 `w` 開頭，Discord `d` 開頭，只有 `[0-9a-z.]`，64 字元以內。`src` 只有 `"g"`、`"w"`、`"d"`，和 `id` 的開頭一致。
- **`recordedAt`**：每一半各自帶的是**原作者那份記錄的最後修改時間**。同一位作者的所有訂單放在同一份記錄裡，所以改了其中一張，他其他訂單的 `recordedAt` 也會跟著往後推，但內容不變。網站照「比較新就採用」處理即可，結果不受影響。
- **`w`（客人）**：
  - `customer`：客人 GUID；`crafter`：指定工匠 GUID，公會單是 `"*"`；`lock`：公會單最後給誰（還沒有人接就不寫）。
  - `recipe`、`item`：配方 ID、成品物品 ID（附魔這類沒有成品時不寫 `item`）；`qty`：成品數量（≥ 1）。
  - `mats`：客人出的材料（物品 ID 字串鍵 → 數量）。沒有就不寫。
  - `fee`：客人實際寫的工錢（銅幣，可以是 0）；`feeQuoted`：下單時工匠的報價，**工匠沒填就不寫**，`0` 是免費；`quote`：下單時材料的自動估價（銅幣，算不出就不寫）。
  - `cst`：`"open"`、`"review"`（交付判斷不確定，客人那邊是待驗收，規格 R-7.1）、`"deal"`、`"cancel"`、`"returned"`（退回製作中）；`got`：已收到的數量。
  - `lockedAt`：公會單寫定給誰的伺服器時間（還沒寫定就不寫）。
  - `returnedAt`：客人最後一次按「退回」的伺服器時間（沒退回過就不寫）。
  - `note`：第二版才有，目前不寫。`ext`（網站參考號）只存在網站上，**AddOn 不寫也不上傳**。
- **`j`（工匠）**：`jst`：`"accept"`、`"decline"`、`"drop"`（退單）、`"delivered"`；`gave`：已交付的數量；`acceptedAt`：接單的伺服器時間（公會單「最早接的人拿到」要用，規格 R-5.3）；`deliveredAt`：最後一次交付的伺服器時間（14 天工匠結案、太久沒動的提醒要用，R-6.5、R-6.9）；`deliveredHow`：`"trade"`、`"mail"`、`"manual"`（工匠按 📨）。`statusAt`：`jst` 最後一次改變的伺服器時間（接、不接、退單、交付都算）。
- **結案欄位**（寫在結案的那一方）：`close`：`"deal"`／`"cancel"`；`closedBy`：`"customer"`／`"crafter"`／`"web"`；`closeHow`：`"trade"`／`"mail"`／`"manual"`／`"timeout"`（待驗收 14 天後工匠結案，規格 R-6.5）；`closedAt`：伺服器時間。
- **`j` 的作者**：`j` 裡沒有作者欄位，作者就是所在那一筆的 `uploader`（`character.self`）或 `subject`（`member.share`）的 GUID。公會單可能有好幾位工匠各寫一份 `j`，所以**每張單、每位工匠各一份 `j`**（以「訂單 `id`＋作者 GUID」區分）。沒搶到公會單的工匠的 `j` 照樣可以上傳，網站依下面的規則判斷誰是接單者。
- **決勝規則**（遊戲和網站要算出同樣的結果）：
  - 公會單的接單者：有 `w.lock` 時以它為準；沒有時，在 `jst` 是 `"accept"` 或 `"delivered"`、有 `acceptedAt`、而且 `statusAt` 之後沒有退單的工匠裡，取 `acceptedAt` 最早的；**時間相同時取 GUID 字串（逐位元組比較）較小的**。
  - `lock` 的工匠退單（`jst = "drop"` 且 `statusAt ≥ lockedAt`）：這張公會單回到「等接單」，不會自動轉給別人。
  - 兩份結案（`w` 和 `j` 都有 `close`）：`closedAt` 早的為準；**相同時以客人的（`w`）為準**。「結案後不能再改」是指**不能重開**：結案之後收到非結案的資料，不能把單改回進行中。比較晚收到、但 `closedAt` 比較早的有效結案，要改正結果，所以網站每次都從所有的半份重新算。
  - 工匠 14 天結案（`closeHow = "timeout"`）只在 `j.closedAt − j.deliveredAt ≥ 14 天`，而且 `w.returnedAt` 不晚於 `j.deliveredAt` 時成立；否則網站當作沒有結案。
  - 同一半、同一位作者的兩份 `recordedAt` 相同但內容不同（同一秒寫兩次，很少見）：網站把兩份轉成鍵排序過的 JSON 字串，取**逐位元組比較較大**的那份。AddOn 不會依賴這條規則。
- **誰可以寫哪一半**：`w` 只能由 `w.customer` 本人寫，`j` 只能由這張單的工匠（`crafter`，公會單是 `lock` 或接單的人）本人寫。`character.self` 的 `w`／`j` 必須屬於 `uploader`；`member.share` 的必須屬於 `subject`。不屬於的那一半，網站略過（只略過那一半，不讓整筆失敗）。
- **不放的東西**：角色名字、帳號、信箱、備註以外的文字、價格資料（`prices` 一律不上傳，規格 R-9.2）。
- **上限**：每位作者最多 100 張單；`services.value` 最多 12 個專業，每個專業最多 500 個配方報價。超過時：訂單先丟 `closedAt` 最舊的結案單，還超過再丟 `created` 最舊的進行中單；專業和配方報價保留 ID 最小的（每次結果一樣）。
- **不合格的資料**：只丟掉不合格的那一項。訂單的 `w` 或 `j` 只有一半不合格時，**只丟那一半**，另一半照留；一張單兩半都不合格才整張丟掉。
- **什麼時候寫**：和所在的 kind 一樣，只在登出時寫。`crafting` 內容沒變時不因為它重寫 `member.share`（沿用 §member.share「什麼時候重寫」）。
- `character.self` 原本的欄位不受影響。網站不認得 `crafting` 時忽略即可。

### 欄位 `adventure`（0.12.0 起，GF-002-B；`character.self` 和 `member.share` 共用）

冒險單（團長開的團）、職工單（玩家登記想去哪裡）和職工的動作。每個人只寫自己的那一份：團長寫 `tickets`（含自己的決定），職工寫 `worker` 和 `actions`。`character.self` 放上傳者自己寫的；`member.share` 放 subject 寫的（轉傳來的）。網站依冒險單 `id` 合併團長那份和各職工的 `actions`。

```lua
adventure = {
  tickets = {                              -- 團長自己的冒險單；以 id 為鍵；沒有就不寫
    recordedAt = 1763373590,
    value = {
      ["a3k9.mabc12"] = {
        src = "g", ver = 1, created = 1763370000,
        dungeon = "sfk",                     -- 地城代碼（下表）；沒有地城就不寫
        quests = { 1013, 1014 },             -- quest ID，最多 5 個；沒有就不寫
        time = { mode = "now" },             -- 或 { mode = "today" | "future", from = 1763380800, to = 1763388000 }
        slots = { tank = 1, healer = 1, dps = 3 },   -- 地城；任務單改成 size = 4
        tags = { "quest", "repeat" },        -- quest 解任務、repeat 連刷、slow 慢慢打、fast 速刷、voice 語音
        note = "最多 40 字的一行文字",          -- 選填，見下面的規則
        admit = "direct" | "consent",
        status = "open" | "departed" | "done" | "cancel",
        statusAt = 1763373590,
        decisions = {                         -- 團長對每位職工的決定：鍵是職工 GUID
          ["Player-0000-0000000B"] = { d = "approve" | "kick" | "invite", at = 1763372000 },
        },
      },
    },
  },
  worker = {                                -- 我的職工單（一個角色一張）；沒有就不寫
    recordedAt = 1763373590,
    value = { dungeons = { "sfk", "rfk" }, quests = { 1013 }, allQuests = false,
              main = "healer", alt = "dps",
              times = { { mode = "now" } },   -- 最多 3 段，形狀同 tickets 的 time
              expires = 1763456390 },
  },
  actions = {                               -- 我對冒險單的動作：鍵是冒險單 id
    recordedAt = 1763373590,
    value = {
      ["a3k9.mabc12"] = { a = "apply" | "withdraw" | "accept" | "refuse",
                          at = 1763372000, firstAt = 1763371000, role = "healer" },
    },
  },
}
```

- **id**：冒險單 `id` 以 `a` 開頭（遊戲），網站之後用 `x`、Discord 用 `y` 開頭；只有 `[0-9a-z.]`、64 字元以內。`src` 是 `"g"`（之後才有 `"w"`、`"d"`）。
- **地城代碼**：`rfc` 怒焰裂谷、`wc` 哀嚎洞穴、`dm` 死亡礦坑、`sfk` 影牙城堡、`bfd` 黑暗深淵、`stk` 監獄、`gnr` 諾姆瑞根、`rfk` 剃刀沼澤、`smg`／`sml`／`sma`／`smc` 血色修道院（墓地／圖書館／武器庫／大教堂）、`rfd` 剃刀高地、`ul` 奧達曼、`zf` 祖爾法拉克、`mar` 瑪拉頓、`st` 阿塔哈卡神廟、`brd` 黑石深淵、`lbrs` 黑石塔下層、`ubrs` 黑石塔上層、`dme`／`dmw`／`dmn` 厄運之槌（東／西／北）、`strat` 斯坦索姆、`scholo` 通靈學院。網站不認得的代碼照樣存，顯示代碼本身。
- **時間**：全部是伺服器時間的 Unix 秒。`time.mode = "now"` 沒有 `from`、`to`。
- **職責**：`"tank"`、`"healer"`、`"dps"`。
- **狀態**：`"full"`（已滿）不寫，由網站依錄取人數算出。`statusAt` 是 `status` 最後一次改變的時間。
- **`note`**（規格 R-4.4、R-10.2）：**這是唯一的自由文字欄位**。最多 40 個字元（UTF-8 字元，不是位元組）；AddOn 寫入前、GF Sync 上傳前都拿掉控制字元和換行，超過就截斷。網站一律當純文字顯示（轉義，不能當成 HTML、Markdown 或連結），只給公會成員看。
- **`decisions`**：`approve`（「團長同意」的單同意錄取）、`kick`（踢掉）、`invite`（邀請）。同一位職工只留最後一個決定。
- **`actions`**：`apply`（申請並確認時間）、`withdraw`（撤回）、`accept`／`refuse`（回應邀請）。`firstAt` 是這次申請一開始的時間（候補排序要用）；`role` 是申請時的職責。
- **合併與狀態**：網站從團長的 `tickets` 和所有職工的 `actions`、`decisions` 重新算出錄取、候補、遞補（規格 R-4.5、R-6.3～R-6.6）：同一張冒險單的所有事件依（時間、GUID 逐位元組、事件種類）排序後依序套用，結果和收到的順序無關。
- **歸屬**：`tickets` 的作者（團長）就是那一筆的 uploader 或 subject；`worker`、`actions` 也一樣。不屬於的略過。
- **不放的東西**：名字、帳號、信箱；`note` 以外的任何文字。
- **上限**：每位作者 20 張冒險單、1 張職工單、50 個動作；每張冒險單 40 個決定。超過時先丟結束最久的。
- **上傳的範圍**：進行中的、或結束 1 天內的。只在登出時寫。
- 網站不認得 `adventure` 時忽略即可，整筆照常接受。

### 2f. outbox 上限

- **0.10.0 起依名冊人數**：`member.share` 最多 `min(1200, max(150, 名冊人數))` 筆（每位成員一筆；1,200 是 GF Sync 每個檔案收的上限），總共再加 50 筆給其他 kind。
  - 115 人：`member.share` 150、總共 200（和 0.9 的數字一樣）
  - 1,000 人：`member.share` 1,000、總共 1,050
- 超過時：`member.report` 最舊的先刪，然後是最舊的 `member.share`，然後才是其他 kind 最舊的。`member.share` 超過自己的上限時，只刪最舊的 `member.share`。
- **`guild.bankMoney`（v1.7 草案）**：
  - 最多 6 筆，算在「其他 kind 的 50 筆」裡。
  - 每次登出整組換掉，所以被上限刪掉的舊 entry 不會丟資料：事件還在佇列，下次登出會再帶。
- **給 GF Sync**：一台電腦第一次登出最多可能有一千多筆 `member.share`（1,000 人的公會），之後每次登出只有變動的成員換新 `id`。GF Sync 照 `id` 去重，只送新的。
- **檔案大小**（GF Sync 解析上限 32 MB、2,000,000 個 Lua 值）：AddOn 的分享資料把配方清單存成字串（一份清單是一個值），outbox 的配方 ID 每次登出最多 50,000 個，帶過的下個 session 拿掉。1,000 人離線量測的最高點約 8.2 MB、47 萬個值（每個表格、鍵、值都算），見 `docs/research/share-performance.md`。

### 遊戲內互傳訊息（不經過 GF Sync，記錄在這裡方便其他版本相容）

**`GFTK`（0.8.0 起，D-011）**

- API：`C_ChatInfo.RegisterAddonMessagePrefix("GFTK")`、`C_ChatInfo.SendAddonMessage("GFTK", msg, "GUILD")`、事件 `CHAT_MSG_ADDON`。只用 GUILD 頻道。
- 每則訊息最多 255 bytes：`"<版本>~<msgID>~<第幾段>~<共幾段>~<內容>"`。目前版本是 `1`；版本不認得就整則忽略。最多 8 段，60 秒內沒收齊就丟掉。切段時不會切斷 UTF-8 字元。
- 內容（各段依序接起來）是 `;` 分隔的 `key=value`：
  - `L` 等級，`C` classToken，`T` capturedAt
  - `P` 專業：`<skillLineID>,<rank>,<max>,<name>`，多個用 `/` 分隔
  - `Z` zone，`S` subZone：發送者取得到所在地時才有（0.9.1 起一律送，D-015）
- 值裡的 `% ; = , / ~ |` 和控制字元用 `%XX` 轉碼。不認得的 key 忽略。
- 出現 `N`、`U`、`G`、`R`、`W` 這幾個可能用來指名別人的 key，整則丟掉。
- 送出時機：登入後公會名冊載入時、技能點或等級變動時。同一個角色 5 分鐘最多送一次。0.9.0 起照樣送，讓 0.8.x 看得到；收到的會轉成 `GFTKS` 的記錄。

**`GFTKS`（0.9.0 起，D-014）**

- 自動分享和轉傳：等級、職業、專業技能點、所在地、配方。每一筆帶原作者 GUID 和原作者的伺服器時間，只保留最新的。
- 格式和流程見 `docs/research/share-design-d014.md`（I／Q／C／A／G／V／B／D／X）。
- 0.9.1 起沒有開關（D-015）：裝了工具箱就會分享和轉傳。撤回（`X`）只用在放棄專業（`R<skillLineID>`）。
- 0.9.2 起（GF-001-D12）：回答別人請求的資料用 WHISPER 送給要的人（對方的請求帶 `w2` 時），送之前在 GUILD 送一則認領 `K`；舊版照舊走 GUILD。見 `docs/research/whisper-replies.md`。
- 0.10.0 起（GF-001-D14）：
  - 目錄分桶：作者依 id 的雜湊分成 64 桶。`Q` 在總摘要後面多一個欄位 `b<64 × 3 個字元的桶摘要>`（整則仍在 250 bytes 以內）；0.10.0 只回不一樣的桶，`C` 在段數後面多一個欄位 `k<桶編號，每個 2 個 36 進位字元>`。舊版的 `Q` 沒有這個欄位，照舊回完整目錄；舊版收到新的 `Q` 只讀前三個欄位，照舊運作。
  - 記錄上限 `max(2000, 名冊人數 × 10)`，滿了先忘掉不在名冊上、最久沒聽到的作者。
  - 補資料：在線的人先、最近有變的先；每次登入最多 `max(60, 名冊 × 0.6)` 位的索引、`max(120, 名冊 × 2)` 筆資料，每 10 秒送 2 則 `A`、6 則 `G`。

## 3. GF Sync 的義務

1. **只讀，不寫**：絕不修改 SavedVariables，也絕不碰 `Interface/AddOns/`。
   - **例外（v1.7 草案寫明；D-018、D-020）**：`Interface/AddOns/` 底下只能寫 `GreenFangToolkit_Inbox/` 這一個資料夾，而且只能寫下列固定檔名：
     - `GreenFangToolkit_Inbox.toc`
     - `Inbox.lua`（網站訂單，網站簽章；D-018）
     - `Receipts.lua`（上傳回執，GF Sync 依上傳回應寫，不經網站簽章；upload-api §2c。**owner 2026-12-02 已同意，D-020，修訂 D-018**）
   - 還沒生效：`Digest.lua`（公會摘要，`guild-digest` 草案）**待決，需 owner 修訂 D-018**。
   - 其他檔案與資料夾一律不碰。
2. **安全解析**：只解析 Lua 的表格字面值（字串、數字、布林、巢狀表），絕不執行 Lua 程式。
3. **觸發時機**：檔案修改時間變更後，等 5 秒確認不再變動才讀。遊戲只在登出、`/reload`、斷線時寫檔。
4. **`sync.enabled ~= true` 時**整個檔案都不上傳（這條不改）。0.9.x 起 AddOn 一定寫 `true`：每次載入都寫 `true`（舊存檔的 `false` 在升級時改成 `true`，依 D-015，裝了工具箱就代表同意），登出前再寫一次。這個欄位保留是為了相容舊版 AddOn 和舊版 GF Sync。
5. **版本相容**：目前只有 `schemaVersion = 2`。`GreenFangToolkitDB` 沒有 v1 版本，舊的 `GFGuildRosterDB`（v0.3.1）沒有 outbox，GF Sync 不讀它。之後推出 v3 時，GF Sync 要能同時讀 v2 與 v3。其他版本值一律略過，並在 GF Sync 視窗顯示「請更新 GF Sync」。未知欄位與未知 kind 一律忽略（**不記成已回覆**，更新 GF Sync 之後仍然會送）。
   - **v1.7 草案補充**：「忽略」就是**不送**。
   - GF Sync 認得的 kind：`character.self`、`roster.snapshot`、`member.report`、`member.share`、`recipe.names`，以及新版 GF Sync 起的 `guild.bankMoney`（第 12 點）。
   - 契約已有、但 GF Sync 還沒加入的 kind（例如 `adventure.event`），在 GF Sync 加入前也是不送。
6. **雙重保險**：上傳前，GF Sync 會再移除 entry 本身、payload 與 `payload.members[*]` 裡的 `zone`、`online`、`location`。例外：
   - `character.self`、`member.report` 的 `payload.location`：以 `{ zone, subZone }` 重建後保留（D-009、D-011）。
   - `member.share`：見第 8 點的白名單。
   - `roster.snapshot` 裡出現 `location` 一律移除；`online` 在任何地方都移除。
7. **本機去重**：已上傳的 `id` 記在 `%APPDATA%\GFSync\state.json`。伺服器端也會以 `id` 去重，所以重送是安全的。網站回 `rejected` 而且 `reason = "unknown_kind"` 時，**不記成已回覆**，24 小時後再試（upload-api §2）。
8. **`member.share` 用白名單重建 payload**（0.9.x 第 4 段起）。只保留：
   - `subject`：`name`（必填）、`realm`、`guid`，每個 64 字元以內；不合格整筆丟掉。
   - `level`、`classToken`、`professions`、`location`：每個只留 `value`、`recordedAt`（數字）、`via`。
     - `professions.value[*]` 只留 `skillLineID`、`name`、`rank`、`max`。
     - `location.value` 只留 `zone`、`subZone`（字串、60 字元以內）；`zone` 不合格就整個 `location` 不送。
   - `recipes[<skillLineID>]`：只留 `recordedAt`、`via`、`hash`、`ids`（數字陣列）。
   - `withdrawn`：只留 `recipes`（`<skillLineID>` → 數字）。其他鍵（例如舊草稿的 `all`、`location`）丟掉。
   - `via` 只接受 `"author"`、`"relay"`，其他值就拿掉這個鍵。
   - **`adventure`（GF-002-B）**：只留 §adventure 列出的鍵和型別。字串只接受 GUID、`[0-9a-z.]` 的 id、地城代碼（小寫英數字，16 字元以內）和列出的列舉值；`note` 是唯一的文字，拿掉控制字元和換行、最多 40 個字元。數字是非負整數。不合格的那張冒險單、那個動作、那個決定只丟那一項。
   - **`crafting`（GF-006-B）**：只留 §crafting 列出的鍵和型別；字串只接受 GUID、`"*"` 和列出的列舉值，數字必須是非負整數；不合格的訂單或專業只丟掉那一項。`crafting` 裡不能有任何其他字串（名字、備註等）。
   - 其他鍵一律丟掉。
9. **`capturedAtServer`**：不是數字就拿掉這個欄位，不要讓整筆失敗。
10. `character.self.recipes` 和 `recipe.names` 沒有隱私欄位，原樣傳；頂層的 `zone`、`online` 仍然移除。
11. **`character.self.crafting`**（GF-006-B）：GF Sync 0.1.0 起 `character.self` 的 payload 就是原樣傳（只移除隱私欄位），所以不用改也會送出。新版 GF Sync 要用和第 8 點相同的規則檢查 `crafting`。
12. **`guild.bankMoney` 用白名單重建 payload**（v1.7 草案，GF-018；Q9：仍待 GF Sync 實作）：
    - **只保留列出的**：
      - payload 的 `schemaVersion`、`round`、`part`、`parts`、`events`、`observations`、`coverage`、`overflow`
      - 事件、觀測、涵蓋區段、溢位紀錄也只留 §guild.bankMoney 表裡列的欄位
    - **字串**：只接受列出的格式與列舉值。`actorName` 是唯一的自由文字，規則和工具箱、網站相同：不得含控制字元（U+0000–U+001F、U+007F–U+009F）與 `|`，最多 48 bytes。不合格的事件丟掉，**不修改內容**，以免同一版本送出不同內容。
    - **數字**：必須是非負整數，`amount` 不超過 2^53−1。
    - **不合格時**：
      - 只丟那一個事件、觀測、區段或溢位紀錄，並在 GF Sync 記錄裡計數
      - `events` 丟到 0 個：整個 entry 不送，記成已處理並記錄
      - 一個 entry 超過 500 個事件：整筆不送並記錄
    - 同一組的各個 part 不必在同一次請求送。網站以事件為單位處理。
    - **回執**：上傳回應的逐事件結果（含 `held`），依 upload-api §2c 帶作用域寫進 `Receipts.lua`（owner 2026-12-02 已同意，D-020，修訂 D-018）。
      - 只有 `index`、沒有 `eventID` 的結果（`invalid_key`）不寫，只記在 GF Sync 記錄裡。
      - entry 本身照現行規則記成已回覆；`archived_unparsed` 也記成已回覆，靠工具箱的定期重送換 `id` 再送。
      - 網站回 `device_not_allowed`、`unparsed_quota` 時不記成已回覆，24 小時後再試。

## 4. AddOn 的義務

- 不跳視窗。第一次載入時在聊天框顯示一行說明（告知，D-015）：「綠皮冒險工具箱會分享你的等級、職業、專業、配方和所在地給公會內有裝工具箱的人，並可能由他們上傳到公會網站。」已經看過舊版說明的玩家，升級後會再看到一次新版說明（`noticeVersion`）。給玩家看的文字不要求輸入指令；確切文字以 `Sync.NOTICE` 為準。
- **沒有開關**（D-015）：裝了工具箱就代表同意分享、轉傳和上傳。不想分享的成員不要安裝工具箱。GF Sync 本身可以暫停或解除安裝。
- 同步狀態（待上傳筆數等）在「同步與診斷」視窗看得到（D-014 第 6 點），不能只靠指令。
- 分享和轉傳不能影響遊戲：維持頻率限制，戰鬥中和副本裡不送，訊息分散送出。
- 上傳只在登出時寫入（D-011 第 1 點）。0.8.2 起沒有「同步到網站」按鈕（D-012）。
- 戰鬥中不掃描、不寫入。
- outbox 有大小上限（§2f），避免 SavedVariables 一直變大、拖慢載入。
- 遵守 §2a 的通則：共通欄位、內容改變就換 `id`、空表格不寫鍵、字串鍵。
- **`guild.bankMoney`（v1.7 草案）**：
  - 只在上傳電腦寫（§guild.bankMoney）。
  - 佇列滿了不收新事件，不丟還沒確認的事件。
  - 待上傳、已確認、被拒、溢位的數量在「同步與診斷」看得到。
  - 第一次載入的說明（`Sync.NOTICE`）要加一句告知：公會銀行收支會上傳並長期保存（upload-api §9.7），並升 `noticeVersion`。

## 附註：GF Sync 不讀的本機資料（0.16.6）

- `GreenFangToolkitDB.supply.listings[<guid>].list[<id>]` 新增兩個選填欄位：`terms`（"negotiable"、"free"、"price"、"swap"；沒有＝未標示）和 `price`（每個的價格，單位銅，整數 1～2,147,483,647，只有 `terms = "price"` 時才有）。GF Sync 不讀 `supply`。
- 公會內分享用 GFTKS 群組 `M`（交易條件）與 `T`（天賦），都不上傳。
- `GreenFangToolkitDB.guildBank`（GF-017 公會銀行金幣；v1.7 草案起多了 `upload` 佇列）：GF Sync 不讀。上傳的內容只透過 outbox 的 `guild.bankMoney`。GFTKS 群組 `GB` 仍然不上傳。
