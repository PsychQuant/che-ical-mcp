## 1. stand-in 排除收窄（An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo；Stale and busy protection）

- [x] 1.1 先寫測試並看它在 `b86cac71` 失敗：`ZonedSeriesUndoOnMainTests.testALaterMoveReadThroughAStandInIsRestoredFromTheRulesAlone`（第一場已刪、第三場改過、往後移一個週期、經 stand-in；三個時區、每日與每週）。標記 `spec-example: undo-history-discard / #560 later move read through a stand-in`。驗證：修改前 6 種組合都 `stayedDeleted: 1`、少一個場次；修改後綠。
- [x] 1.2 落實 requirement「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」：`claimsFirstSlotTwice` 對經 stand-in 的紀錄只在改過的場次開始於系列開始之前（容許一秒）時為否。驗證：`SeriesExceptionsRestorerTests.testTheFirstSlotIsClaimedTwiceOnlyAtTheFirstSlotAndInsideTheWindows`（-3600、-1 秒為否，0、+1 秒為是）、`testARecordReadThroughAStandInKeepsMainsPath`、`ZonedSeriesUndoOnMainTests.testTheSameRecordReadThroughAStandInKeepsMainsPath`（標記 `… / #560 an edit before the start read through a stand-in keeps main's path`）。
- [x] 1.3 落實 requirement「Stale and busy protection」：#285 的「不符」Scenario 列出這一種。驗證：`spectra validate`。
- [x] 1.4 矩陣：例外判斷依改過場次的開始時間處理 stand-in；例外 420 格逐格列在 `Helpers/FloatingSeriesUndoMatrix560Cells.swift`（多出 60 格經 stand-in、沒有 note）。驗證：`FloatingSeriesUndoMatrixTests` 三個時區綠。

## 2. 預告與釘選

- [x] 2.1 note 寫出條件；`SeriesDeleteForecastHandlerTests.testTheFirstSlotClaimedTwiceReachesEverySurface` 在三個工具面逐字比對（標記 `… / the first-slot note has no count`）。驗證：測試綠。
- [x] 2.2 `SeriesDeleteForecastWiringTests.testTheUndoJudgesTheRecordWithTheRecreatedSeriesStart`；`SeriesDeleteForecastTests.testTheTwoWindowCaptureKeepsTheStandInRoute`；`SeriesDeleteForecastTests.testADryRunOfADailySeriesEndingOnItsLastDayGivesNoFirstSlotNote`；`ManifestParityTests` 的 dry run 限制。驗證：測試綠；mutant（拿掉兩個視窗分支的設定）變紅。
- [x] 2.3 Example 與標記：負面 Example 的三項寫明；歷史敘述移出 Example；拿掉指向不存在 Example 的標記。驗證：`spec-change.py links` 回 ok。

## 3. 文字

- [x] 3.1 README、README_zh-TW、CHANGELOG、`Server.swift`、`mcpb/manifest.json`、release gate（路徑依步驟、undo 前確認、只公開標題與回應文字、stand-in 一步）。驗證：`UndoForecastDocsTests`、`ManifestParityTests`。

## 4. 檢查

- [x] 4.1 全套測試依序在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles`；確認沒有刪除的測試函式。
- [x] 4.2 Mutants：拿掉 restore 的 guard；讓改過場次在開始之前的 stand-in 紀錄走新路徑；拿掉兩個視窗分支的設定。各有一個具名測試變紅。
