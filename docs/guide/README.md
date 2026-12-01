# 使用說明（公會網站的來源）

公會網站的工具箱頁面直接讀這個資料夾（`main` 分支）：

- `install.md`：下載頁的安裝步驟與注意事項。
- `guide.md`：圖文說明，九節，每節標題後的 `{#錨點}` 是網頁用的錨點（`install`、`profile`、`roster`、`orders`、`supply`、`adventure`、`guide`、`notify`、`report`）。
- `images/`：遊戲截圖，檔名 `<錨點>-<序號>.png`，寬 1600～1920px、單張 5MB 以內（少數是 `.webp`，以 `guide.md` 的引用為準）。`guide.md` 引用但還沒放進來的圖，網頁請先不顯示。

改這裡的文字或圖片並合併到 `main` 後，網站會在快取過期後自動更新。
