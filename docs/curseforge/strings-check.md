# 上架前寫死字串複查（GF-058-A，origin/main 63be9c3，0.16.67）

對照 `collab/INVENTORY-2026-12b.md` §4.2 的 14 處（當時是 a62849b，0.16.46＋A2）。只列清單，**沒有改任何 Lua**，交總控另排。

指令：在 `addon/GreenFangToolkit/` 對 `*.lua *.toc` grep `綠皮|獠牙|greenandfang|green-and-fang|discord|GF Sync|公會網站|網站`，排除註解，再逐處看誰看得到。

## 1. INVENTORY 的 14 處

| # | 原位置 | 現況 | 狀態 |
| --- | --- | --- | --- |
| 1 | toc `## Notes` | `公會工具箱｜公會名冊、製作委託、調貨所、臨時倉庫、睡袋路線`（PR #94） | 已修 |
| 2 | toc `## Author` | `GreenAndFangAdventure`（GitHub 組織名，PR #94） | 已修（見 §3 題目） |
| 3 | toc `## X-Website` | 指向 GitHub repo（PR #94） | 已修 |
| 4 | `Init.lua:170` `/綠皮` | 仍對所有人註冊；說明只印目前主題的別名 | 未修（影響小） |
| 5 | `Diag.lua:284` `SITE_NOTE` | 文字還在，但段落 `site = true`，沒連網站的公會不顯示（`Diag.lua:392`） | 已修 |
| 6 | `Diag.lua` 「關於網站」「GF Sync 偵測」 | 同上，只給同步名單內的公會；第一段標題改「網站同步」 | 已修 |
| 7 | `Framework.lua:474–490` GF Sync 說明 | 偵測文字只在上面那段出現；版本號顏色說明對沒連網站的公會改用 `nosite`（「這個公會沒有連網站…」） | 已修 |
| 8 | `Sync.lua` 分享位置訊息 | `Sync.lua:791` 依公會改成「公會內」或「公會內與網站」 | 已修 |
| 9 | `OrdersUI.lua` 「匯入碼」按鈕 | 沒連網站的公會不顯示（`OrdersUI.lua:1161` 起） | 已修 |
| 10 | `Framework.lua:90` `supply` | 預設值改成「調貨所」 | 已修 |
| 11 | `SupplyUI.lua` `title` | `SupplyUI.lua:3310` 改成「調貨所」 | 已修 |
| 12 | `RecipeLink.lua:46/48` | 改成「調貨所」 | 已修 |
| 13 | `Sync.lua` `NOTICE` 開頭 | 改成中性「工具箱」，`Sync.notice()` 換成主題名；沒連網站的公會拿掉「上傳到公會網站」半句 | 已修 |
| 14 | `Core.lua:27` `ns.PREFIX` | 「爐邊的綠皮箱」（總名，D-026 補充） | 已修（本來就不算寫死） |

合計：**已修 13、未修 1（#4）**。

## 2. 這次新找到、所有公會都看得到的

| # | 位置 | 內容 | 誰看得到 | 建議 |
| --- | --- | --- | --- | --- |
| N1 | `Sync.lua:769` `Sync.statusText()` | 「待上傳 N 筆…｜GF Sync 會在你下線後讀取。」前面雖然加了「這個公會沒有連網站，不會上傳」，後半還是講 GF Sync | 同步與診斷第一段，所有公會 | 沒連網站的公會只回 `otherGuildNote()`，不接後半 |
| N2 | `Events.lua:675` `Events.diagText()` | 「待上傳 N 筆…｜尚未接 GF Sync：只存在這台電腦」 | 同步與診斷「背景事件紀錄（本機）」，所有公會 | 沒連網站的公會拿掉「待上傳」「GF Sync」，只寫「存在這台電腦」 |
| N3 | `GuildBank.lua:1417` `STORE_TEXT.none` | 「這台電腦沒有 GF Sync，可用…匯出自己保存」 | 同步與診斷公會銀行段，所有公會 | 改成「公會銀行收支存在這台電腦…可用『匯出』自己保存」，不提 GF Sync |
| N4 | `HelpText.lua:225` `set_state` | 「工具箱資料和網站同步得順不順利」 | 同步與診斷頁按「說明」時，所有公會 | 中性：「同步狀態」說明不提網站，或只給同步公會 |
| N5 | `HelpText.lua:73` `orders_paste` | 「貼上網站產生的匯入碼」 | 只在按鈕顯示時（同步公會） | 不用改 |
| N6 | `Notify.lua:57` | 「有人指定我做的委託（含網站下單）」 | 業務通知設定，所有公會 | 「（含網站下單）」只給同步公會，或拿掉 |
| N7 | `UI.lua:2438`、`:2511` 匯出 | 「JSON（供網站匯入）」「網站匯入時按 part 合併」 | 名冊匯出，所有公會 | 改「JSON（給程式讀）」，影響小 |

假陽性：`CrossGuild.lua:524` 的 `discord` 是跨公會擋網址的字詞清單；`BankStock.lua:1310`、`Framework.lua:805` 是註解。

## 3. 刻意的設定（不算寫死，上架前確認即可）

- `Config.lua`：同步名單、舊資料公會、主題公會名單寫了兩個公會名（D-026），CurseForge 版程式碼裡看得到。
- `Config.lua` `report`：Discord 回報連結，只在綠皮主題出現；中性、爐石主題 `report = nil`，沒有「問題回報」按鈕（INVENTORY 〔缺 46〕仍在：中性主題沒有回報處）。
- `Themes.lua`：綠皮、爐石主題名稱。
- `Init.lua` `/爐石`：同 #4。

## 4. repo 裡其他看得到的地方（不在插件裡）

| 檔案 | 內容 | 狀態 |
| --- | --- | --- |
| `README.md` | 公會名、不實的 CurseForge 搜尋句 | **本 PR 已改** |
| `CHANGELOG.md:1` | 標題「綠皮冒險工具箱 更新記錄」；內文有 5 行寫到公會名或 Discord | 未改。**打包時這整份會當成 CurseForge 的更新記錄上傳**（`.pkgmeta` `manual-changelog`），約 221 KB、全中文 |
| `.github/workflows/release.yml` | 頭註解與 GitHub Release 標題「綠皮冒險工具箱 $tag」 | 未改（只在 GitHub Release 頁看得到） |
| `docs/guide/` | 「綠皮冒險工具箱 功能介紹」、本公會 Discord 連結 | 公會網站專用，不改（不打包） |
| `docs/guide/images/` | 全部是綠皮主題、含公會名與會友名 | 見 `description.md` §5 |

## 5. 建議總控另排的小修（一條線）

1. N1～N3、N6（同步與診斷、業務通知的 GF Sync／網站字樣，只給同步公會）。
2. #4：`/綠皮` 只在綠皮主題註冊，或保留（owner 決定；註冊時還不知道公會，要改成主題載入後再註冊）。
3. CHANGELOG 給 CurseForge 的部分：每次只上傳這一版的段落（`build_release.py` 會產生這一版的 `RELEASE_NOTES.md`，但它在打包之後才跑；要改成打包前先產生這一版段落，再讓 `.pkgmeta` 的 `manual-changelog` 指向它），並把標題改成「爐邊的綠皮箱 更新記錄」。CurseForge 規則要英文在前，更新記錄是否也要英文要 owner 決定。
4. release.yml 的 Release 標題改成「爐邊的綠皮箱」。
