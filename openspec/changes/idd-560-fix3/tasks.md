## 1. 以次數結束、經 stand-in（An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo；Stale and busy protection）

- [x] 1.1 先寫測試並看它在 `51fa5db3` 失敗：`ZonedSeriesUndoOnMainTests.testACountReadThroughAStandInKeepsMainsPath`（以次數結束、第一場已刪、第三場改過、往後移一個週期、經 stand-in；三個時區、每日與每週；重建的系列由次數給出六個時段，含超過原本結束的那一個）。標記 `spec-example: undo-history-discard / #560 a count read through a stand-in keeps main's path`。驗證：修改前 6 種組合都只依規則重建、留下超過原本結束的場次；修改後綠。
- [x] 1.2 落實 requirement「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」：擷取的兩個分支記下系列是否以次數結束（`SeriesExceptions.seriesEndsByCount`）；`claimsFirstSlotTwice` 對經 stand-in、以次數結束的紀錄為否。驗證：`SeriesExceptionsRestorerTests.testAStandInRecordKeepsMainsPathForAnEditBeforeTheStandInOrACount`、`SeriesDeleteForecastTests.testTheTwoWindowCaptureKeepsTheStandInRoute`、`SeriesDeleteForecastTests.testTheOneWindowCaptureRecordsWhetherTheSeriesEndsByCount`。
- [x] 1.3 經 stand-in、以結束日結束的形狀仍只依規則重建：`ZonedSeriesUndoOnMainTests.testALaterMoveReadThroughAStandInIsRestoredFromTheRulesAlone`（標記 `… / #560 later move read through a stand-in`）改為以結束日結束。驗證：測試綠。
- [x] 1.4 落實 requirement「Stale and busy protection」：#285 的「不符」Scenario 加上「系列不以次數結束」。驗證：`spectra validate`。
- [x] 1.5 矩陣：每個系列都以次數結束，經 stand-in 的紀錄標記為以次數結束；例外 360 格逐格列在 `Helpers/FloatingSeriesUndoMatrix560Cells.swift`。驗證：`FloatingSeriesUndoMatrixTests` 綠。

## 2. 標記測試與釘選

- [x] 2.1 標記的每週測試以日曆日建立各時區 06:00 的時段（`ZonedSeriesUndoOnMainTests`，標記 `… / #560 moved one period later`、`… / #560 edited occurrence moved before the first slot`）；`main` 的結果依時段檢查、不看標題。驗證：測試綠。
- [x] 2.2 `SeriesExceptionsRestorerTests.testAPlainAndAnEditedOccurrenceAtTheFirstSlotRestoreFromTheRulesAlone` 兩種開始時間都檢查整個結果（標記 `… / #560 restorer record at the first slot`）；`SeriesDeleteForecastHandlerTests.testTheDryRunAbstainsAfterAChangedIdentifierWithoutAnExternalSeriesKey` 把後面的列與一般預覽比對（標記 `… / the dry run skips later forecasts after an unidentified earlier row`）。驗證：測試綠。
- [x] 2.3 `SeriesExceptionsUndoHandlerTests.testTheProductionBranchesRunOnTheManagersOwnStore` 釘住 `captureSeriesExceptionsForDelete` 不讀 override。驗證：測試綠。

## 3. 文字

- [x] 3.1 README、README_zh-TW、CHANGELOG、`Server.swift`、`mcpb/manifest.json`：以次數結束的 stand-in、經 stand-in 不預告、dry run 的條件照 `projectedSlots`、量過的形狀、`main` 遺失的是哪一場；release gate 加第 4 步（以次數結束、經 stand-in）與公開回報規則。驗證：`UndoForecastDocsTests`、`ManifestParityTests`。

## 4. 檢查

- [x] 4.1 archive 之前：觸及的測試類別與 `FloatingSeriesUndoMatrixTests` 綠；確認沒有刪除的測試函式（改名一個，列在 commit 訊息）。全套測試依序在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 在 archive 之後跑（canonical spec 的釘選要 archive 後才成立），結果記在 Implementation Complete。
- [x] 4.2 Mutants：拿掉 `!seriesEndsByCount`；兩個擷取分支各拿掉一行設定。各有一個具名測試變紅。
