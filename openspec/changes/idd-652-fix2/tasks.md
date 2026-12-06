## 1. 測試先行（紅）

- [ ] 1.1 `FloatingFollowingUpdateDocsTests.testTheReleaseGateSectionGivesTheOrderOfTheRefusal` 從 heading 取出 #550 那一節，正面句在文件與那一節各一次，舊句在兩處都不在。spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）。驗證：在修正前的 commit 上變紅。
- [ ] 1.2 常數鏡像、`FloatingFollowingUpdateTests`、`ManifestParityTests` 與 docs pin 換成新的解釋子句、offset 0 句與不重述的理由（requirement「Span future refusals say what the identifier takes」；spec-example: edited-occurrence-addressing / Delete in a series with no time zone；spec-example: edited-occurrence-addressing / Update in a series with no time zone）；CHANGELOG pin 只釘標題，另檢查空行。驗證：在舊文字上變紅。
- [ ] 1.3 `EditedOccurrenceAddressWiringTests`：插值掃描與它的自我測試。驗證：手動插入 `\( digits)`、`\(String(describing: digits))` 各一次變紅，還原後綠。

## 2. 改文字（綠）

- [ ] 2.1 常數、`floatingFollowingUpdateReason`、`Server.swift`、README 中英文、CHANGELOG、gate 第 8 格與 #550 那一節。驗證：1.1、1.2 綠。

## 3. 檢查

- [ ] 3.1 改到的測試類別、`ManifestParityTests`、`ArchivedChangesDocsTests`、完整 `swift test`；沒有刪掉的測試函式。
- [ ] 3.2 封存（metadata 沒有地址，補回被丟掉的 `@trace`），links 與 archived 檢查。
