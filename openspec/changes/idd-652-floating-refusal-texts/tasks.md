## 1. 測試先行（紅）

- [ ] 1.1 `EditedOccurrenceAddressTests` 裡 `floatingRefused`、`floatingUpdateRefused` 的鏡像改成新文字（寫出讀得到的 `/RID=` 數字與沒有數字時不拒絕；span `this` 在單一場次上拒絕的三項）。spec-example: edited-occurrence-addressing / Delete in a series with no time zone；spec-example: edited-occurrence-addressing / Update in a series with no time zone。驗證：`swift test --filter EditedOccurrenceAddressTests` 在舊常數上變紅。
- [ ] 1.2 `FloatingFollowingUpdateTests` 釘住的 `floatingFollowingUpdateReason` 全文改成新的括號（重複規則或 `clear_recurrence`、拒絕改成全天（#564）、換成別的日曆的 `calendar_name` 另有一則拒絕），且不寫帶日期的呼叫。驗證：在舊常數上變紅。
- [ ] 1.3 `ManifestParityTests` 的 `update_event`、`delete_event` 說明 pin 改成新條件與新括號；`FloatingFollowingUpdateDocsTests`、`FloatingFollowingDeleteDocsTests` 的 README、CHANGELOG、gate pin 改成新文字，新增 F1（zh「計時」）、F2（沒有數字時不拒絕）、F3（依路徑的順序）的 pin，舊句不在。每個 pin 在文件中只出現一次。驗證：在舊文件上變紅。

## 2. 改文字（綠）

- [ ] 2.1 `EditedOccurrenceAddress.floatingUpdateRefused`、`floatingRefused`（requirement「Span future refusals say what the identifier takes」）與 `DetachedOccurrenceSpan.floatingFollowingUpdateReason`（requirement「A span future update through an occurrence whose recurrence ID reads two ways is refused」）改成新文字；不改任何條件與順序。驗證：1.1、1.2 轉綠，`FloatingFollowingUpdateWiringTests`、`FloatingFollowingDeleteTests` 不變。
- [ ] 2.2 `Server.swift` 的 `update_event`、`delete_event` 說明照新條件與新括號改。驗證：`ManifestParityTests` 綠。
- [ ] 2.3 `README.md`、`README_zh-TW.md` 的 #550、#549 段落，CHANGELOG `[Unreleased]` 的 #550 條目與一條 #652 條目，release gate 第 8 格與 #550 那一節。驗證：1.3 的 docs 測試綠。

## 3. 檢查

- [ ] 3.1 `swift build --build-tests`、改到的測試類別、完整 `swift test`；列出被刪掉的測試函式（預期沒有）。
- [ ] 3.2 spectra verify 與封存 change；canonical spec 只有這兩條 requirement 改了。
