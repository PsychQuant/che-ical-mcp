## Problem

#560 第 1 輪 verify 判 FAIL（4 個 Blocking）。第一輪的判斷式多了一個條件「改過的場次不早於系列的開始」，用來代表「經 stand-in 讀到的紀錄」，但紀錄與 restore 都不知道走的是哪條路，這個條件在每條路上都生效：經系列物件、第二場改成比第一場早再整串移動一個週期時，undo 仍照 `main` 少掉場次、給兩句不實的話，刪除也沒有 note。另外，規格、程式註解與 README 把這個條件說成「改過的場次不在刪除範圍內、日曆照舊」，這只在 stand-in 的一種模型下成立（#662）；兩個 spec-example 標記放在沒有演練整個 Example 的測試上。

## Root Cause

用開始時間間接代表路徑。路徑本身（`viaStandIn`）只在刪除當下知道，沒有記在紀錄上。

## Proposed Solution

- `SeriesExceptions.readThroughStandIn`：在擷取時依刪除自己的解析結果設定（單一刪除、兩種批次刪除、從第一場起的 span `future` 刪除），經 `SeriesExceptionsUndo.capture(of:in:now:readThroughStandIn:)`。
- `claimsFirstSlotTwice` 對經 stand-in 的紀錄一律為否；拿掉開始時間的條件。restore 與預告都讀同一個紀錄。
- 規格、文字、release gate 依第 1 輪的 14 列更正；`FloatingSeriesUndoMatrixTests` 改用 production 的 `SeriesDeleteAnchor.forecast`，例外逐格列出。

## Non-Goals

- 經 stand-in 讀到的紀錄（#662）：照 `main` 的路徑。第一輪放行的 60 格經 stand-in 的格子回到 `main` 的路徑。
- 舊 `/RID=` 落在視窗外、第一場已單獨刪除的形狀（#665）。
- 裝置量測。

## Success Criteria

- 經系列物件、改過的第二場比第一場早的形狀，undo 只依規則重建、每個場次都在（修正前的 head 會少一個）。
- 經 stand-in 的同形狀紀錄照 `main`。
- 矩陣例外逐格釘住，每格都與一個不經判斷式的 rules-alone run 的 projection 與文字相同。

## Impact

- Affected specs: `undo-history-discard`（同一條 requirement）
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/EventKitManager+SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/EventKitManager.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`
- Tests: `SeriesExceptionsRestorerTests`, `ZonedSeriesUndoOnMainTests`, `FloatingSeriesUndoMatrixTests`（新增 `Helpers/FloatingSeriesUndoMatrix560Cells.swift`）, `SeriesDeleteForecastTests`, `SeriesDeleteForecastHandlerTests`, `SeriesDeleteForecastWiringTests`, `DeleteUndoTests`, `UndoForecastDocsTests`, `ManifestParityTests`
- Texts: `CHANGELOG.md`, `README.md`, `README_zh-TW.md`, `.claude/rules/mcp-binary-version-testing.md`
