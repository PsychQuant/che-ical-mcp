## 1. 規則以次數結束、經 stand-in（An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo；Stale and busy protection）

- [x] 1.1 先寫測試並看它在 `ee79a1a5` 失敗：`ZonedSeriesUndoOnMainTests.testACountReadThroughAStandInKeepsMainsPath` 加一個沒有結束的規則在次數規則旁邊的變體（標記 `spec-example: undo-history-discard / #560 a count read through a stand-in keeps main's path`）；`SeriesDeleteForecastTests.testTheOneWindowCaptureRecordsWhetherTheSeriesEndsByCount` 加同樣的擷取。驗證：修改前 6 種組合與擷取都紅；修改後綠。
- [x] 1.2 擷取記下 `anyRuleEndsByCount`（`SeriesExceptionsStoreSource.anyRuleEndsByCount`）；欄位改名。驗證：上面兩個測試。
- [x] 1.3 `claimsFirstSlotTwice` 的 `sameInstant` 那一半：`SeriesExceptionsRestorerTests.testTheFirstSlotIsClaimedTwiceOnlyAtTheFirstSlotAndInsideTheWindows`（改過的場次早於開始不到一秒）。驗證：拿掉它的 mutant 變紅。

## 2. 經 stand-in 只依規則重建的回答

- [x] 2.1 先寫 `StandInRulesAloneTextTests`（單筆與 batch，兩條路），看它紅；`Outcome.recreatedFromStandIn` 由 `SeriesExceptionsUndo.restore` 設定。標記 `… / the rules-alone answer names a stand-in`。驗證：測試綠；`ZonedSeriesUndoOnMainTests.testALaterMoveReadThroughAStandInIsRestoredFromTheRulesAlone` 檢查回答文字。

## 3. 經 stand-in 的實際刪除給 note

- [x] 3.1 `RulesAloneOnUndo.forecast(for:anchor:viaStandIn:)`；四個呼叫點與 `RulesAloneForecast.recorded`。驗證：`SeriesDeleteForecastTests.testADeleteThroughAStandInForecastsAFirstSlotClaimedTwiceFromTheRecord`（標記 `… / a delete through a stand-in forecasts a first slot claimed twice`）、`SeriesDeleteForecastWiringTests` 的釘選、`testTheDryRunCapturesNothingThroughAStandIn`。

## 4. 測試與矩陣

- [x] 4.1 `SeriesExceptionsRestorerTests.testAnEditedFirstOccurrenceThatIsNotAlsoKeptKeepsMainsPath` 檢查回答文字（標記 `… / #560 genuinely edited first occurrence`）。
- [x] 4.2 `FloatingSeriesUndoMatrixTests`：stand-in 格子第二次（以結束日）逐格釘住 60 格（`Helpers/FloatingSeriesUndoMatrix560StandInCells.swift`）；stand-in 回答對回 `main` 的比對、數目釘住；`carved560` 的註解。驗證：矩陣綠。

## 5. 文字

- [x] 5.1 README、README_zh-TW、CHANGELOG、`Server.swift`、`mcpb/manifest.json`、release gate。驗證：`UndoForecastDocsTests`、`ManifestParityTests`。

## 6. 檢查

- [x] 6.1 archive 之前：觸及的測試類別與矩陣綠；沒有刪除的測試函式。全套測試三個時區在 archive 之後、最後的 head 上跑。
- [x] 6.2 Mutants：任一規則的次數判斷；`sameInstant` 那一半；回答的 stand-in 子句。各有一個具名測試變紅。
