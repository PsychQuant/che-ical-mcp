## 1. 測試先行（紅）

- [x] 1.1 新的兩行逐字、片語各一次，不含 Requesting、This triggers。驗證：舊兩行上變紅。
- [x] 1.2 `mcpb/README.md` 第 3 步不含非互動的開頭行，`main.swift` 不含任何一條開頭行。驗證：把非互動行放進去時變紅。
- [x] 1.3 canonical spec 與 release gate 不再引用舊行，新的 scenario、句子與 gate 第 6 步各一次；`ArchivedChangesDocsTests` 加上這個 change 與它取代的 requirement。驗證：舊 spec、舊 gate 上變紅。
- [x] 1.4 CHANGELOG 的 #625 條目不再說留給維護者。驗證：舊句上變紅。

## 2. 改（綠）

- [x] 2.1 `SetupRunner.openingLines(nonInteractive: true)` 與註解。
- [x] 2.2 spec delta（兩個 requirement），封存後 canonical spec 同步。
- [x] 2.3 release gate、CHANGELOG。

## 3. 檢查

- [x] 3.1 三個時區的 suite、移除與改名的測試、mutant 表。
- [x] 3.2 封存 change，推到 PR #650、CI。
