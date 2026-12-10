## Problem

#560 第 3 輪 verify 判 FAIL（1 個 Blocking）。以次數結束的系列經 stand-in 讀取時，stand-in 的紀錄保留規則的次數，重建的系列從 stand-in 開始，規則會多給一個超過系列原本結束的時段。只依規則重建會留下這一場；先前的路徑（`main`）把它當多出來的時段移除。另有 8 列：dry run 的條件寫得與 `projectedSlots` 不符、「#560 量過的形狀」寫錯、四個標記測試沒有驗到 Example 說的、經 stand-in 不給 note 的理由、release gate 的公開回報規則、過時的註解與釘選、`main` 遺失的是哪一場。

## Root Cause

第 2 輪的判斷只看改過的場次開始在哪裡，沒有看系列怎麼結束；測試的假 store 直接給重建的時段，不從次數推算，所以看不到多出來的那一場。

## Proposed Solution

- 擷取（兩個分支）記下系列是否以次數結束；`claimsFirstSlotTwice` 對經 stand-in、以次數結束的紀錄為否，照 `main`。
- 經系列物件讀取的紀錄不受影響：重建的系列從原本的第一個時段開始，次數給的就是系列的時段。
- 經 stand-in 的刪除仍不給 note（它沒有預告 anchor）；理由改寫成「經 stand-in 的刪除不預告，undo 的回答會說」。
- dry run 的條件照 `projectedSlots` 寫；「#560 量過的形狀」改成實際量過的（每日、十場、有結束日）與從程式讀出的結論。
- 矩陣：每個系列都以次數結束，經 stand-in 的紀錄標記為以次數結束，例外從 420 格減為 360 格，逐格釘住。

## Non-Goals

- 只依規則重建時移除超過原本結束的時段（無法確定精確；照 `main`，記在 #662）。
- 經 stand-in、改過的場次開始於 stand-in 之前的紀錄（#662）。
- 舊 `/RID=` 落在視窗外、第一場已單獨刪除或修改的紀錄（#665）。
- 裝置量測。

## Success Criteria

- 以次數結束、經 stand-in 的形狀照 `main`，不留下超過原本結束的場次（修正前的 head 會留下）。
- 以結束日結束、經 stand-in 的形狀仍只依規則重建。
- 矩陣例外 360 格逐格釘住。

## Impact

- Affected specs: `undo-history-discard`（兩條 requirement）
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift`, `Sources/CheICalMCP/EventKit/DeleteUndo.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`
- Tests: `ZonedSeriesUndoOnMainTests`, `SeriesExceptionsRestorerTests`, `SeriesDeleteForecastTests`, `SeriesDeleteForecastHandlerTests`, `FloatingSeriesUndoMatrixTests`（`Helpers/FloatingSeriesUndoMatrix560Cells.swift`）, `SeriesExceptionsUndoHandlerTests`, `UndoForecastDocsTests`, `ManifestParityTests`
- Texts: `CHANGELOG.md`, `README.md`, `README_zh-TW.md`, `.claude/rules/mcp-binary-version-testing.md`
