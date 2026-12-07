## 1. 測試先行（紅）

- [x] 1.1 `testTheReleaseGateSectionGivesTheOrderOfTheRefusal` 的正面句換成新的 #550 段落（點名步驟、第二條路上的拒絕），舊句不在。spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）。驗證：在舊文字上變紅。
- [x] 1.2 常數鏡像、`ManifestParityTests` 與 docs pin 換成新的解釋子句；CHANGELOG #549 條目的兩種讀法寫法與 `testTheChangelogEntryOf549StatesTheTwoReadings`；gate 第 8 格與 #549 gate 最後一句的 pin（requirement「Span future refusals say what the identifier takes」；requirement「A span future delete through an occurrence whose recurrence ID reads two ways is refused」；spec-example: edited-occurrence-addressing / Delete in a series with no time zone；spec-example: edited-occurrence-addressing / Update in a series with no time zone）。驗證：在舊文字上變紅。
- [x] 1.3 `testTheSearchReadsNoSlotAndListsNoSeries` 改在 `SourceScan.codeOnly` 上數 `digits`，等於 3。驗證：commit 後手動插入 `\( digits)`、`\(String(describing: digits))`、raw string 的 `\#(digits)`、`\(")" + String(digits))` 各一次都變紅，逐一還原。

## 2. 改文字（綠）

- [x] 2.1 常數、`DetachedOccurrenceSpan` 註解、`Server.swift`、README 中英文、CHANGELOG（#652 與 #549 條目、#550 條目括號）、gate 第 8 格、#549 最後一句與 #550 那一節。驗證：1.1、1.2 綠。

## 3. 檢查

- [x] 3.1 改到的測試類別、`ManifestParityTests`、`ArchivedChangesDocsTests`、完整 `swift test`；main 上的測試沒有被刪。
- [x] 3.2 封存（metadata 沒有地址，補回被丟掉的 trace 區塊），links 與 archived 檢查。
