## Problem

#560 第 2 輪 verify 判 FAIL（1 個 Blocking）。第一輪修正把經 stand-in 讀到的紀錄一律排除，理由是「經 stand-in 的刪除會移除什麼沒有量過」（#662）。但矩陣裡有 60 格：第一場已單獨刪除、第三場改過、整串往後移一個週期，經 stand-in 讀取。改過的場次開始於 stand-in 之後、stand-in 之前沒有任何場次，#662 的問題在這裡不存在，卻照 `main` 遺失場次、給不實的數目。其餘 8 列：預告的文字把預告與 undo 的一致當成事實、Example 與標記不一致、release gate 看不到內部日期與路徑且沒先確認 undo 的對象、dry run 的條件不完整、兩條釘選缺漏。

## Root Cause

排除條件比理由寬：理由只涉及 stand-in 之前的場次，條件卻涵蓋所有經 stand-in 的紀錄。

## Proposed Solution

- `claimsFirstSlotTwice`：經 stand-in 讀到的紀錄，只有在那個改過的場次開始於系列開始之前（容許一秒）時才排除；其餘照判斷。
- 文字：note 寫出它的條件（重建的系列從記錄的開始時間開始）；經 stand-in 的刪除沒有預告 anchor、不給 note；dry run 的所有條件。
- 釘選：undo 以重建系列的開始時間判斷；兩個視窗的擷取分支保留路徑；`manifest` 的 dry run 限制。
- #285 的「不符」Scenario 加上這一種。
- 矩陣例外多出那 60 格，逐格列出。

## Non-Goals

- 經 stand-in、改過的場次開始於 stand-in 之前的紀錄（#662）。
- 舊 `/RID=` 落在視窗外、第一場已單獨刪除或修改的紀錄（#665）。
- 裝置量測。

## Success Criteria

- 第一場已刪、第三場改過、往後移一個週期、經 stand-in 的形狀，undo 只依規則重建（修正前的 head 會少一個）。
- 經 stand-in、改過的場次在開始之前的紀錄照 `main`。
- 矩陣例外 420 格逐格釘住，90 格較早移動的 stand-in 格子仍照 `main`。

## Impact

- Affected specs: `undo-history-discard`（兩條 requirement）
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/DeleteUndo.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`
- Tests: `ZonedSeriesUndoOnMainTests`, `SeriesExceptionsRestorerTests`, `SeriesDeleteForecastTests`, `SeriesDeleteForecastHandlerTests`, `SeriesDeleteForecastWiringTests`, `FloatingSeriesUndoMatrixTests`（`Helpers/FloatingSeriesUndoMatrix560Cells.swift`）, `UndoForecastDocsTests`, `ManifestParityTests`
- Texts: `CHANGELOG.md`, `README.md`, `README_zh-TW.md`, `.claude/rules/mcp-binary-version-testing.md`
