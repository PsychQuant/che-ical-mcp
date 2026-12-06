## 1. 測試先行（紅）

- [ ] 1.1 `FloatingFollowingUpdateDocsTests` 的 gate 測試釘住依規則分的時機句、iCloud 走第一條路與第二條路沒量過，並斷言兩種舊句都不在。spec-example: edited-occurrence-addressing / The release gate gives the order of the refusal。驗證：在修正前的 commit 上變紅（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）。
- [ ] 1.2 `EditedOccurrenceAddressTests` 的兩個鏡像與 `testTheNoZoneTextsStateTheDigitsAndWhatSpanThisRefuses`、`FloatingFollowingUpdateTests` 的全文改成新文字：條件是數字讀成兩個瞬間、三則拒絕只在回報為單獨修改過時、不重述路、沒有「use Calendar for those」、不寫 `move_events_batch` 與日期。spec-example: edited-occurrence-addressing / Delete in a series with no time zone；spec-example: edited-occurrence-addressing / Update in a series with no time zone（requirement「Span future refusals say what the identifier takes」）。驗證：在舊常數上變紅。
- [ ] 1.3 `ManifestParityTests`、`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests` 的 pin 換成新文字（每個 pin 一次），CHANGELOG 標題、F1、#550 訊息、過去式；`EditedOccurrenceAddressWiringTests` 再擋住把 digits 插進字串。驗證：在舊文件上變紅；手動把 `\(digits)` 插進一則訊息時 wiring 測試變紅。

## 2. 改文字（綠）

- [ ] 2.1 常數、`floatingFollowingUpdateReason`、常數上方的註解。驗證：1.2 綠。
- [ ] 2.2 `Server.swift` 兩則說明、README 中英文、CHANGELOG（含 `### Changed` 後的空行）、gate 第 8 格與 #550 那一節。驗證：1.1、1.3 綠。

## 3. 檢查

- [ ] 3.1 改到的測試類別、`ManifestParityTests`、`ArchivedChangesDocsTests`、完整 `swift test`；沒有刪掉的測試函式。
- [ ] 3.2 封存（metadata 沒有地址，補回被丟掉的 `@trace`），links 與 archived 檢查。
