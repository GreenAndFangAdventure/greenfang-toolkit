# 爐邊的綠皮箱（Hearthside GreenBox）

給 **World of Warcraft: Forever**（永恆服，Interface 16001）用的公會工具箱。任何公會都能裝，沒有公會也能用一部分。插件資料夾名稱是 `GreenFangToolkit`。

> English: a guild toolbox for World of Warcraft: Forever. Any guild can use it; some parts work without a guild. The in-game interface is Traditional Chinese only. The English description is in [docs/curseforge/description.md](docs/curseforge/description.md).

## 有哪些功能

在公會裡（公會裡有裝工具箱的人，會在遊戲中自動互相分享）：

- **公會名冊**：等級、職業、職責、專業、所在地、在線狀態，可以搜尋、篩選、匯出
- **製作委託**：查公會裡誰會做什麼，直接下單；接單、交付、付款一路記下來
- **調貨所**：公會內的徵求、供應刊登；背包裡有別人正在找的東西時提醒你
- **臨時倉庫**：公會用一個角色保管物資，會友可以申領；另有公會銀行收支紀錄
- **冒險業務**：約時間揪團打地城、做任務、排團本，報名和排程在同一處
- **業務通知**：有人接你的單、報名你的團、申領你保管的東西時通知你

沒有公會也能用：

- **睡袋指南**：「舒適的睡袋」任務一步一步帶路，部落、聯盟各一條路線
- **野外營地**：營火增益剩多久、各專業的營地物品
- **個人檔案**：自己的職責、專業、天賦

**跨公會（測試中，預設關閉）**：自己打開後，委託、冒險單、調貨所等可以和公會外也打開這個功能的人互通。

外觀依公會自動切換，也可以在設定裡自己選。

## 選用加值：GF Sync 與公會網站

一般玩家**不需要**安裝任何其他東西，工具箱本身就是完整的。

少數公會有自己的網站，由幹部在電腦上另外執行上傳程式 GF Sync，把名冊等資料放到公會網站。這是選用的加值功能，只對設定好的公會開啟；其他公會的工具箱不會上傳任何東西，診斷頁會寫「這個公會沒有連網站」。

## 安裝

任選一種：

- **CurseForge**（上架後）：在 CurseForge App 搜尋「Hearthside GreenBox」，遊戲版本選 Forever。用 App 安裝的會自動更新。
- **手動**：從 [Releases](https://github.com/GreenAndFangAdventure/greenfang-toolkit/releases) 下載 `GreenFangToolkit-<版本>.zip`，解壓後把 `GreenFangToolkit` 資料夾放到 `World of Warcraft\_forever_\Interface\AddOns\`。更新時先關遊戲，刪掉舊的 `GreenFangToolkit` 資料夾再放新的；設定和紀錄不在這個資料夾裡，不會不見。

在遊戲裡按小地圖按鈕，或輸入 `/gftk` 打開。不需要任何設定。

## 隱私

- 工具箱本身**不連網路**，只寫自己的存檔（`GreenFangToolkitDB`）。
- 裝了工具箱，就會和**同公會也裝了工具箱的人**分享你的等級、職業、專業、配方和所在地。所在地可以在設定裡關掉，關掉後會撤回已分享的位置。第一次載入時，聊天框會有一行說明。
- 跨公會預設關閉；自己打開後，才會和公會外的人交換委託、冒險單、調貨所等資料。
- 只有在有連網站的公會裡，資料才可能經由該公會執行 GF Sync 的人上傳到公會網站；其他公會不會上傳。
- 不想分享的話，請不要安裝。

更新記錄見 [CHANGELOG.md](CHANGELOG.md)。

## 開發

```
python -m pip install lupa
python tests/addon/run_lupa.py
```

- 測試在 Lua 5.1（lupa）裡跑，搭配 `tests/addon/mock.lua` 模擬遊戲 API。要在遊戲裡手動確認的項目在 `tests/addon/MANUAL.md`
- 資料格式：`docs/contracts/savedvariables.md`（SavedVariables）、`docs/contracts/upload-api.md`（網站上傳 API）、`docs/contracts/addon-manifest.md`（版本 manifest）
- 發布流程：
  1. 改 TOC 的 `## Version:`，在 `CHANGELOG.md` 加這一版的說明
  2. 推 tag `v<版本>`，`.github/workflows/release.yml` 會跑測試和檢查，然後打包、建立 GitHub Release 草稿（CurseForge 設定好之後也會上傳到 CurseForge，見 `docs/curseforge/owner-steps.md`）
  3. 確認後發布草稿
- 本機試建：`python scripts/build_release.py --out dist`
- 發布前的外洩掃描：`python scripts/release_checks.py scan`

## 特別感謝

[一顆講話的爐石](https://www.youtube.com/@the-talking-hearthstone)、爐石群組夥伴與所有綠皮同仁。

## 授權

MIT，見 [LICENSE](LICENSE)。外掛只引用遊戲內建的圖示和材質，沒有附帶任何圖檔或字型。
