## Problem

#560 第 4 輪 verify 判 FAIL（0 個 Blocking、7 列）。以次數結束的判斷讀的是彙總的 `SeriesEnd.isCount`，旁邊另有沒有結束的規則時讀成沒有結束，經 stand-in 的紀錄仍會只依規則重建、留下超過結束的場次。經 stand-in 只依規則重建時，回答說「單獨刪除的場次會回來」，但 stand-in 之前的場次不會回來。以次數結束的 Scenario 承諾了 `main` 的路徑不保證的事，且「多一個時段」只在 stand-in 之前只有一場時成立。標記的測試沒有驗到回答的文字，矩陣不再走 stand-in 只依規則重建的那條路。release gate 各步沒有隔開、沒有清理步驟。幾段文字（manifest、batch 說明、dry run 的截止日條件）不精確。經 stand-in 的實際刪除其實能從紀錄判斷 #560 的理由。

## Root Cause

第 3 輪用系列整體的結束方式代替「有沒有規則以次數結束」；回答的文字沒有區分重建的起點；文字與測試沿用第 3 輪以前的假設。

## Proposed Solution

- 擷取記下「有沒有任何一條規則以次數結束」（`anyRuleEndsByCount`，新的 store 讀取），經 stand-in 的紀錄只要有就照 `main`。
- 經 stand-in 只依規則重建時（`Outcome.recreatedFromStandIn`），單筆與 batch 的回答說系列從第一個剩下的場次重建、在它之前的場次維持刪除；經系列物件的文字不變。
- 經 stand-in 的實際刪除（`delete_event`、實際的 `delete_events_batch`）從紀錄判斷 #560 的理由（`RulesAloneOnUndo.forecast(for:anchor:viaStandIn:)`）；dry run 經 stand-in 不擷取，所以不給。
- 以次數結束的 Scenario 只說紀錄照原本的路徑；「多一個時段」改成「與 stand-in 之前的場次一樣多的時段」。
- 矩陣對 stand-in 格子再跑一次（當作以結束日結束），逐格釘住它改出的 60 格；stand-in 回答與 `main` 比對時把那一句對回 `main` 的，數目釘住。
- 文字：manifest、batch 說明（次數預告與 #560 理由分開）、dry run 截止日條件、release gate（每步一個日曆、前後讀回、`discard_id`、清理步驟）。

## Non-Goals

- dry run 經 stand-in 的擷取（需要新的列舉規則）。
- 經 stand-in、以次數結束或改過的場次在 stand-in 之前的紀錄只依規則重建（#662）。
- 舊 `/RID=` 落在視窗外、第一場已單獨刪除或修改的紀錄（#665）。
- 擷取失敗時「沒有檢查例外」那句話（`seriesRulesRestoreNote`）經 stand-in 的情形。
- 裝置量測。

## Success Criteria

- 次數規則旁有沒有結束的規則、經 stand-in 的紀錄照 `main`（修正前的 head 只依規則重建）。
- 經 stand-in 只依規則重建時，回答說 stand-in 之前的場次維持刪除；經系列物件的回答逐字不變。
- 經 stand-in 的實際刪除給 #560 的 note；dry run 不給。
- 矩陣：系列物件改出 360 格、stand-in（以結束日）改出 60 格，都逐格釘住。

## Impact

- Affected specs: `undo-history-discard`（兩條 requirement）
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift`, `Sources/CheICalMCP/EventKit/DeleteUndo.swift`, `Sources/CheICalMCP/EventKit/UndoEventOutcome.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`
- Tests: `ZonedSeriesUndoOnMainTests`, `SeriesExceptionsRestorerTests`, `SeriesDeleteForecastTests`, `SeriesDeleteForecastWiringTests`, `StandInRulesAloneTextTests`, `FloatingSeriesUndoMatrixTests`（`Helpers/FloatingSeriesUndoMatrix560StandInCells.swift`）, `AccessGateOrderDispatchTests`, `Helpers/FakeSeriesExceptionsStore.swift`, `UndoForecastDocsTests`, `ManifestParityTests`
- Texts: `CHANGELOG.md`, `README.md`, `README_zh-TW.md`, `.claude/rules/mcp-binary-version-testing.md`
