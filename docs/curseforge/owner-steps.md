# CurseForge 上架步驟（GF-058-A）

分兩段：**A 是只有 owner 能做的**（帳號、條款、金鑰），**B 是之後總控做的**（改設定、開自動上傳）。名字都對照過 `.github/workflows/release.yml` 和打包工具 BigWigs packager 的說明（2026-12-28）。

## A. owner 要做的

### A1. 登入、建立專案

1. 用你自己的帳號登入 CurseForge 的作者後台（authors.curseforge.com）。沒有帳號就自己註冊。**註冊、同意條款都由你自己按**，AI 不代按。
2. 建立新專案（Create Project），遊戲選 **World of Warcraft**，類型選 **Addons**。
3. 照 `docs/curseforge/description.md` 填：
   - 名稱：`Hearthside GreenBox`
   - 摘要（Summary）：§2 的那一句
   - 說明（Description）：編輯器切到 Markdown，貼 §3 整段
   - 主分類 Guild，其他分類照 §4 能勾就勾
   - 授權：MIT
   - 圖示：400×400 的 PNG（§6）
4. 送出。CurseForge 會人工審核，通常要幾天。審核有意見時會寫信或在後台留言，把內容貼給總控就好。

### A2. 記下專案編號

審核通過（或建立好）後，打開專案頁，右邊「About Project」那一格有 **Project ID**（一串數字）。把這串數字告訴總控。**專案編號不是祕密**，可以直接貼在對話裡。

### A3. 產生上傳金鑰，自己貼進 GitHub

這把金鑰可以用你的名義上傳檔案，**不要給任何人，也不要貼在對話裡，包括 AI**。

1. 在 CurseForge 作者後台的帳號設定找到 **API Tokens**，產生一把新的（名稱隨意，例如 `github-release`）。畫面上會出現一串字，複製起來。
2. 打開 GitHub 的 `GreenAndFangAdventure/greenfang-toolkit` → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**。
3. Name 填 **`CF_API_TOKEN`**（大小寫、底線都要一樣），Secret 貼上剛才複製的那串字，按 **Add secret**。
4. 跟總控說「金鑰放好了」就好，不用說內容。

### A4. 決定第一個正式版

CurseForge App 只會列出有**正式版（Release）**檔案的專案；只有 Beta 的話 App 裡搜不到。我們現在每版都是 `-beta1`（測試版）。要請你決定**哪一版當第一個正式版**（見交件題目）。

## B. 之後總控要做的（owner 說可以之後）

1. **toc 加專案編號**：`addon/GreenFangToolkit/GreenFangToolkit.toc` 加一行 `## X-Curse-Project-ID: <A2 的數字>`。這會動到 toc，要照測試鎖規則跑五種模式。
2. **上傳由總控手動執行**（GF-059-A）：推標記只產生 GitHub 草稿；總控核對、發布之後，經 owner 同意才執行

   ```
   gh workflow run curseforge.yml -f tag=<標記> -f dry_run=true
   gh workflow run curseforge.yml -f tag=<標記>
   ```

   先跑 dry_run 只檢查，再正式上傳。缺 secret `CF_API_TOKEN` 或 toc `X-Curse-Project-ID` 會直接失敗。
3. **版本類型**：打包工具看標記名稱決定 CurseForge 的類型：含 `alpha` → Alpha、含 `beta` → Beta、其他（例如 `v0.17.0`）→ Release。第一個正式版要打不帶 `-beta` 的標記。
4. **遊戲版本**：toc 的 `## Interface: 16001` 會讓打包工具自動標成 Forever，不用另設。

### 上傳時間點

已改成「發布後才上傳」（GF-059-A，`.github/workflows/curseforge.yml`），推標記不會自動上 CurseForge。

## C. 能不能退回

| 步驟 | 能不能撤銷 | 怎麼做 |
| --- | --- | --- |
| A1 建立專案 | 可以 | 審核前後都能在後台改文字、圖示；不要的話可以刪專案或設成不公開 |
| A3 金鑰 | 可以 | CurseForge API Tokens 頁刪掉那把金鑰就立刻失效；GitHub 那邊刪掉 `CF_API_TOKEN` |
| B1 toc 編號 | 可以 | 刪掉那行，下一版生效 |
| B2 手動上傳 | 可以 | 不執行 curseforge.yml 就不上傳；已上傳的見下一列 |
| 已上傳的檔案 | 部分 | CurseForge 後台可以把該檔案封存（Archive）或刪除；已經下載的玩家那份收不回，只能發下一版蓋過 |
