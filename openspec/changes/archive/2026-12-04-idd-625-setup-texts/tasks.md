## 1. 測試先行（紅）

- [x] 1.1 三句疑難排解：各在自己的段落點名 Grant 按鈕一次，舊句「the access request adds it」不在三個檔案。驗證：舊文字上變紅。
- [x] 1.2 互動路徑第二行的新文字（`SetupOpeningLinesTests`），且不再說 for this binary。驗證：舊文字上變紅。
- [x] 1.3 `openingLines`、`requestBoth`、`SetupOpeningLinesTests`、`ArchivedChangesDocsTests` 的註解：舊句不在、新句各一次。`requestBoth` 註解說的「唯一的呼叫者傳 `true`、請求的 closure 不會被呼叫」另以兩個測試釘住：`Sources/` 裡只有一個呼叫且傳 `true`；任何狀態下非互動的 `evaluateEntity` 都不呼叫 request。驗證：舊註解上變紅；呼叫改傳變數、非互動改成請求，各自變紅。
- [x] 1.4 兩個 `entityRow` 呼叫：標籤、狀態與 entity 各一次。驗證：對調 entity、對調標籤各一個 mutant 變紅。

## 2. 改文字（綠）

- [x] 2.1 三句疑難排解。
- [x] 2.2 互動路徑第二行與 `mcpb/README.md` 第 3 步。
- [x] 2.3 四個註解；`TCCDriftDetectorBannerTests` 一句斷言訊息（request → report）。`README.md` #143 那段的「to trigger the dialog」一句也改成按 Grant 才有對話框。
- [x] 2.4 CHANGELOG `[Unreleased]` 與 plugin 的 changelog。

## 3. 檢查

- [x] 3.1 三個時區的 suite、移除測試檢查、mutant 表。
- [x] 3.2 封存 change，PR、CI。（PR 與 CI 在封存之後，記在 Implementation Complete。）
