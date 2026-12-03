## 1. 測試先行（紅）

- [ ] 1.1 三句疑難排解：各在自己的段落點名 Grant 按鈕一次，舊句「the access request adds it」不在三個檔案。驗證：舊文字上變紅。
- [ ] 1.2 互動路徑第二行的新文字（`SetupOpeningLinesTests`），且不再說 for this binary。驗證：舊文字上變紅。
- [ ] 1.3 `openingLines`、`requestBoth`、`SetupOpeningLinesTests`、`ArchivedChangesDocsTests` 的註解：舊句不在、新句各一次。驗證：舊註解上變紅。
- [ ] 1.4 兩個 `entityRow` 呼叫：標籤、狀態與 entity 各一次。驗證：對調 entity、對調標籤各一個 mutant 變紅。

## 2. 改文字（綠）

- [ ] 2.1 三句疑難排解。
- [ ] 2.2 互動路徑第二行與 `mcpb/README.md` 第 3 步。
- [ ] 2.3 四個註解。
- [ ] 2.4 CHANGELOG `[Unreleased]` 與 plugin 的 changelog。

## 3. 檢查

- [ ] 3.1 三個時區的 suite、移除測試檢查、mutant 表。
- [ ] 3.2 封存 change，PR、CI。
