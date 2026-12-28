# CurseForge 專案頁內容（GF-058-A 草稿）

這份是 CurseForge 專案頁要貼的內容。owner 建立專案時，照下面各段複製貼上。**§3 的「Description」整段（英文在前、繁中在後）貼進 CurseForge 的說明欄**，編輯器選 Markdown。

查證來源與日期見 §7。CurseForge 規則：名稱要英文；說明和摘要可以有其他語言，但英文要放在前面；外部下載連結不准放；個人網站、社群連結要放在說明最下面、大小適中。

## 1. 名稱

- **Project name**：`Hearthside GreenBox`（D-026 補充，owner 2026-12-05）
- 遊戲裡的插件清單名稱（toc `## Title`）仍是「爐邊的綠皮箱」，兩者不衝突。

## 2. 短摘要（Summary）

CurseForge 官方沒有寫字數上限（說明頁只寫「一句話」）；搜尋結果卡片會截斷長句，所以抓 100 字元以內。

建議（91 字元）：

```
A guild toolbox for WoW Forever: roster, crafting orders, item board, group plans and more.
```

備案（更短，65 字元）：

```
Guild roster, crafting orders and group planning for WoW Forever.
```

## 3. 說明（Description，貼這整段）

從下一行的 `---` 之後開始複製，到 §4 標題前為止。

---

## Hearthside GreenBox

A guild toolbox for **World of Warcraft: Forever**. Any guild can use it, and some parts work without a guild. Nothing else needs to be installed and nothing needs to be set up.

> **Language:** the in-game interface is **Traditional Chinese (zhTW) only** for now.

### In your guild

Members who have the addon share data with each other automatically inside the game.

- **Guild roster**: level, class, role, professions, zone and online status. Search, filter and export.
- **Crafting orders**: see who in the guild can craft what and place an order. Each order keeps track of who accepted it, what was delivered and what was paid. You still craft, trade and pay yourselves in the game; the addon only helps you find each other and keeps the record.
- **Item board**: post what you need or what you can give away. You get a reminder when your bags hold something another member is looking for.
- **Guild storage**: one character keeps items for the guild and members can request them. Guild bank income and spending are logged.
- **Adventures**: plan dungeon runs, quests and raids ahead of time. Members sign up and pick time slots; a weekly and monthly calendar shows what is planned.
- **Notifications**: when someone accepts your order, signs up for your group or requests an item you keep.

### Without a guild

- **Sleeping bag guide**: a step-by-step route for the sleeping bag quest line, for Horde and Alliance, with map markers.
- **Campsite**: how long your campfire buff lasts, and the camp items of each profession.
- **Your profile**: your role, professions and talents.

### Across guilds (beta, off by default)

If you turn it on, crafting orders, group plans and the item board also work with players in other guilds who turned it on too.

### Looks

The window style follows your guild automatically. You can also pick one in the settings.

### Privacy

- The addon does not connect to the internet. It only writes its own saved variables (`GreenFangToolkitDB`).
- With the addon installed, your level, class, professions, recipes and zone are shared with **guild members who also have the addon**. Zone sharing can be turned off in the settings; turning it off withdraws your shared zone.
- Sharing with other guilds is off unless you turn it on.
- A few guilds run their own website with a separate uploader on an officer's computer. This is optional and only for guilds that set it up; for every other guild nothing is uploaded.

### How to open

Click the minimap button, or type `/gftk`.

### Source code

Source code (MIT): https://github.com/GreenAndFangAdventure/greenfang-toolkit

---

## 爐邊的綠皮箱

給 **魔獸世界：永恆服** 用的公會工具箱。任何公會都能裝，沒有公會也能用一部分。不用另外裝別的東西，也不用做任何設定。

> **語言**：遊戲內介面目前只有**繁體中文**。

### 在公會裡

公會裡有裝工具箱的人，會在遊戲中自動互相分享資料。

- **公會名冊**：等級、職業、職責、專業、所在地、在線狀態，可以搜尋、篩選、匯出。
- **製作委託**：查公會裡誰會做什麼，直接下單；誰接了、交了什麼、付了多少都記下來。製作、交易、付錢仍是你們自己在遊戲裡做，工具箱只幫你找人、記下這張單走到哪一步。
- **調貨所**：刊登自己要徵求或供應的東西；背包裡有別人正在找的東西時會提醒你。
- **臨時倉庫**：公會用一個角色保管物資，會友可以申領；公會銀行的收支也會記下來。
- **冒險業務**：事先約時間打地城、做任務、排團本；大家報名、選時段，用週曆、月曆看排程。
- **業務通知**：有人接你的單、報名你的團、申領你保管的東西時通知你。

### 沒有公會也能用

- **睡袋指南**：睡袋任務一步一步帶路，部落、聯盟各一條路線，可以在地圖上標出來。
- **野外營地**：營火增益剩多久、各專業的營地物品。
- **個人檔案**：自己的職責、專業、天賦。

### 跨公會（測試中，預設關閉）

自己打開後，委託、冒險單、調貨所也能和公會外同樣打開這個功能的人互通。

### 外觀

視窗風格依公會自動切換，也可以在設定裡自己選。

### 隱私

- 工具箱本身不連網路，只寫自己的存檔（`GreenFangToolkitDB`）。
- 裝了工具箱，就會和**同公會也裝了工具箱的人**分享你的等級、職業、專業、配方和所在地。所在地可以在設定裡關掉，關掉後會撤回已分享的位置。
- 跨公會不打開就不會和公會外的人交換資料。
- 少數公會有自己的網站，由幹部在電腦上另外執行上傳程式。這是選用的，只對設定好的公會開啟；其他公會不會上傳任何東西。

### 怎麼打開

按小地圖按鈕，或輸入 `/gftk`。

### 原始碼

原始碼（MIT）：https://github.com/GreenAndFangAdventure/greenfang-toolkit

---

## 4. 分類

WoW 的 CurseForge 只有「分類」，沒有自由標籤。

- **主分類（Main category）**：Guild
- **其他分類**（依重要性；能勾幾個以建立專案時畫面為準）：
  1. Professions（製作委託、配方）
  2. Camping（野外營地）
  3. Quests & Leveling（睡袋指南、冒險單）
  4. Bags & Inventory（調貨所、臨時倉庫）
  5. Data Export（名冊、公會銀行匯出）
- **遊戲版本（Game version / Flavor）**：Forever。CurseForge 的 WoW 版本篩選有「Forever」；打包工具（BigWigs packager）看 toc 的 `## Interface: 16001` 自動標成 Forever，不用手選。
- **授權（License）**：MIT（repo 的 `LICENSE`）。

## 5. 截圖清單

現有 `docs/guide/images/` 共 19 張，**全部是 0.16.35 的綠皮主題**：標題列都是「綠皮冒險工具箱」，分頁還是舊名稱（職工名冊、臨時黑箱、綠皮調貨所）。CurseForge 是給所有公會看的，**建議全部用中性主題重拍**（事務設定→外觀→中性；標題會是「爐邊的綠皮箱」），而且要用現在的版本。

CurseForge 沒有規定一般插件一定要放圖，但官方建議放遊戲內截圖。下表「建議上架」的 6 張就夠。

| 檔案 | 畫面 | 本公會名字 | 會友角色名 | 建議 |
| --- | --- | --- | --- | --- |
| install-01.png | 插件清單 | 有（滑鼠說明「綠皮與獠牙冒險事務所」） | 有（角色選單） | 不上架；同時露出其他插件 |
| install-02.png | 主視窗＋名冊 | 有（標題列） | 有（12 人） | **上架，重拍＋名字打碼** |
| install-03.webp | 名冊號碼說明 | 有（標題列） | 有（12 人） | 不上架（webp，CurseForge 有已知問題） |
| profile-01.png | 個人檔案 | 有（「公會：」那行與階級名） | 有（本人） | **上架，重拍**（用不在本公會的角色，或打碼公會名） |
| roster-01.png | 名冊 | 有（標題列） | 有（12 人） | 和 install-02 擇一 |
| roster-02.png | 名冊＋滑鼠說明 | 有（階級名） | 有 | 不上架 |
| roster-03.png | 名冊專業篩選 | 有（標題列） | 有 | 不上架 |
| orders-01.png | 工匠配方 | 標題「綠皮冒險工具箱」 | 有（1 人，整欄） | **上架，重拍＋打碼** |
| orders-02.png | 下單視窗 | 標題被擋住 | 有（1 人） | 可上架，重拍＋打碼 |
| orders-03.png | 製作委託列表 | 標題「綠皮冒險工具箱」 | 有（2 人） | 不上架 |
| supply-01.png | 調貨看板 | 有（「綠皮調貨所」分頁、標題） | 沒有 | **上架，重拍** |
| supply-02.webp | 刊登視窗 | 有（分頁、標題） | 沒有 | 不上架（webp） |
| supply-03.png | 臨時黑箱庫存 | 有（分頁、標題） | 有（保管人） | 不上架 |
| supply-04.png | 申領視窗 | 有（分頁） | 有（保管人） | 不上架 |
| adventure-01.png | 業務大廳（空的） | 標題「綠皮冒險工具箱」 | 沒有 | 空畫面，建議改拍有冒險單的 |
| adventure-02.png | 開冒險單＋選任務 | 標題 | 沒有 | **上架，重拍** |
| guide-01.png | 睡袋指南（部落） | 標題 | 沒有 | **上架，重拍** |
| guide-02.png | 野外營地 | 標題 | 沒有 | 可上架，重拍 |
| notify-01.png | 業務通知（空的） | 標題 | 沒有 | 不上架 |

打碼說明：名冊、委託會列出別人的角色名，換哪個公會拍都會有。`docs/guide/images/ASSETS-LICENSE.md` 寫的「名字不遮」是給公會網站用的決定；CurseForge 是公開給所有人，建議打碼或用自己的分身組一個小公會拍。這是要 owner 決定的事（見交件題目）。

拍攝規格：寬 1600～1920px、PNG（不要 webp）。

## 6. 圖示（專案 Logo）規格

- **400×400 像素、1:1、PNG**。官方兩篇說明一篇寫「必須 400×400」、一篇寫「至少 400×400，大的會縮小」，做 400×400 最保險。
- **不要 webp**（官方寫上傳 webp 有已知問題）。
- 要**原創**：不能是單一純色方塊，不能用別的專案的圖示，不能用遊戲 Logo 這類通用圖，不能有版權圖或不雅內容。
- 檔案大小官方沒寫。
- 插件內的圖示（toc `IconTexture`）仍照本專案「只用遊戲內建圖」的規則，不換。專案 Logo 只放在 CurseForge 頁面，不打包進 zip。
- LOG #755 提到 owner 準備了新 logo，但 repo 和 `curseforge/` 資料夾裡都沒有這張圖；要請 owner 確認那張圖是不是 400×400 PNG、是不是原創（例如 AI 生成時沒有拿遊戲官方圖當底）。

## 7. 查證來源（2026-12-28 查）

- CurseForge 說明「Creating and submitting a project」（2024-09-24 更新）：名稱、說明要英文；至少要有一個 Release 檔才會出現在 CurseForge App。
- CurseForge「Moderation Policies」（2026-10-22 更新）：說明與摘要可以有其他語言，但英文要在前；不准外部下載連結；個人網站、贊助連結放說明最下面；圖示 400×400、避免 webp；摘要最好不超過一句。
- CurseForge「Project Submission Guide and Tips」（2024-12-23 更新）：圖示至少 400×400、1:1、PNG，要原創；摘要是一句話；建議放遊戲內截圖。
- CurseForge 部落格「How to create the best project page」（2024-10-27）：社群連結放說明最下面或頁首徽章。
- CurseForge WoW 插件列表：分類有 Guild、Camping、Professions 等；版本篩選有 Forever。
- BigWigs packager README：上傳金鑰的環境變數是 `CF_API_TOKEN`（在 authors.curseforge.com 的 API Tokens 頁產生）；專案編號寫在 toc `## X-Curse-Project-ID:`；`## Interface` 含 16001 會標成 Forever。
- 查不到的：摘要的確切字數上限、Logo 檔案大小上限、能勾幾個其他分類、插件搭配外部程式有沒有特別規定。
