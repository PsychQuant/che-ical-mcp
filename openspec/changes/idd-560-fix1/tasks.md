## 1. 路徑記在紀錄上（An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo）

- [x] 1.1 先寫測試並看它在第一輪的 head 失敗：`ZonedSeriesUndoOnMainTests.testAnEditedOccurrenceMovedBeforeTheFirstSlotIsRestoredFromTheRulesAloneThroughTheSeriesObject`（第二場改成比第一場早一小時，整串往後移一個週期，經系列物件；三個時區、每日與每週）。標記 `spec-example: undo-history-discard / #560 edited occurrence moved before the first slot`。驗證：修改前 6 種組合都只剩五個場次、回答「1 occurrence(s) … stayed deleted」；修改後綠。
- [x] 1.2 落實 requirement「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」的修正：`SeriesExceptions.readThroughStandIn`、`SeriesExceptionsUndo.capture(… readThroughStandIn:)`、四個刪除擷取處傳入 `viaStandIn`、`claimsFirstSlotTwice` 拿掉開始時間條件並對 stand-in 紀錄為否。驗證：`SeriesDeleteForecastWiringTests.testEveryWholeSeriesDeleteRecordsWhetherItWasReadThroughAStandIn`、`DeleteUndoTests` 的擷取處 pin。
- [x] 1.3 經 stand-in 的紀錄照 `main`：`SeriesExceptionsRestorerTests.testARecordReadThroughAStandInKeepsMainsPath`、`ZonedSeriesUndoOnMainTests.testTheSameRecordReadThroughAStandInKeepsMainsPath`，標記 `… / #560 a record read through a stand-in keeps main's path`。驗證：兩個測試綠；mutant（讓 stand-in 紀錄走新路徑）時變紅。
- [x] 1.4 restorer 純測試用真正的形狀（改過的場次開始於第二個時段），標記 `… / #560 restorer record at the first slot`；另一個測試釘住 restore 以重建系列的開始判斷（`testTheRestoreJudgesTheRecordWithTheRecreatedSeriesStart`）。驗證：測試綠。
- [x] 1.5 帶其他例外的紀錄：`ZonedSeriesUndoOnMainTests.testARecordWithOtherExceptionsComesBackFromTheRulesAloneWithoutThem`，標記 `… / #560 record with other exceptions`。驗證：測試綠。

## 2. 預告

- [x] 2.1 Example 拆開並各自標記：`the delete forecasts a first slot claimed twice`、`the dry run forecasts a first slot claimed twice`、`no first-slot forecast for an edited first occurrence, a later slot or a stand-in`（新增 stand-in 的否定案例）、`the first-slot note has no count`（`SeriesDeleteForecastTests` 與 handler 測試）。驗證：`spec-change.py links` 回 ok。

## 3. 矩陣

- [x] 3.1 `FloatingSeriesUndoMatrixTests`：production 擷取帶路徑與 forecast anchor；例外判斷不經 production 判斷式、排除 stand-in；例外逐格列在 `Helpers/FloatingSeriesUndoMatrix560Cells.swift`（360 格）；每格與「多一個不在規則上的保留時段」的 rules-alone run 比 projection 與文字；production 的預告經 `SeriesDeleteAnchor.forecast`。驗證：該測試三個時區綠。

## 4. 文字

- [ ] 4.1 `Server.swift` 的句子與說明、`mcpb/manifest.json`、`CHANGELOG.md`、兩份 README：說判斷式偵測的是什麼、舊 `/RID=` 是有條件的例子、每週沒有量過、經 stand-in 的紀錄照 `main`（#662）、取捨、預告與 undo 的一致有前提、#665。驗證：`UndoForecastDocsTests` 新 pin 各出現一次、`ManifestParityTests` 綠。
- [ ] 4.2 release gate：記錄工具實際輸出的欄位、移動的 end date 明確、結果不同時不歸因單一原因、#509 寫成未在此形狀試過。驗證：`UndoForecastDocsTests` pin。

## 5. 檢查

- [ ] 5.1 全套測試依序在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 跑；確認沒有刪除的測試函式。
- [ ] 5.2 Mutants：拿掉 restore 的 guard，store 層測試變紅；讓 stand-in 紀錄走新路徑，stand-in 測試或矩陣變紅。
