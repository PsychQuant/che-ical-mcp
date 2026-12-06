## 1. 紀錄的判斷與 restore（An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo）

- [x] 1.1 先寫測試並看它失敗：`SeriesExceptionsRestorerTests` 的純測試（kept `[s0, s2…]`、detached `[s0]` → `notApplied`，修改前的程式會移除 s1）與對照（kept 不含 s0 → 照 `main` 的 `firstOccurrenceKeptFromRule`）；`ZonedSeriesUndoOnMainTests` 的 store 層測試（每日 +24 小時、每週 +7 天，`Asia/Taipei`、`America/Los_Angeles`、`UTC`，capture → undo，每個場次都回來，`restoreAtBase` 的 `main` 少一個）。標記 `spec-example: undo-history-discard / #560 daily moved one day`、`spec-example: undo-history-discard / #560 genuinely edited first occurrence`。驗證：兩個測試類別在修改前紅、修改後綠。
- [x] 1.2 落實 requirement「An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo」的 #560 例外：`SeriesExceptions.claimsFirstSlotTwice(seriesStart:)` 與 `SeriesExceptionsRestorer.restore` 的 guard：判斷成立時回傳 `notApplied`，不移除、不寫一次性事件。判斷另要求那個改過的場次不早於系列的開始（`FloatingSeriesUndoMatrixTests` 量到：經後面的 stand-in 讀到的系列，改過的場次在開始之前、不在刪除範圍內，`main` 在錨點丟掉紀錄反而讓日曆照舊，90 格）。驗證：1.1 的測試轉綠；`FloatingSeriesUndoMatrixTests`、`WholeSeriesUndoChainOnMainTests`、`ZonedSeriesUndoOnMainTests` 在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 都通過。

## 2. 預告的第二個理由

- [x] 2.1 先寫測試並看它失敗：`SeriesDeleteForecastTests` 中，每週 +7 天、第二個場次改過的系列，`SeriesDeleteAnchor.forecast(for:)` 回 `firstSlotClaimedTwice`；真的改過第一個場次的系列與 #659 形狀不給這個理由；`RulesAloneForecast` 的批次實際列與 `preview` 的 dry run 列帶這個理由；兩個 note 由 `CheICalMCPServer.rulesAloneUndoNote` / `batchPreviewRulesAloneNote` 產生，用新句子、沒有數目。標記 `spec-example: undo-history-discard / the delete forecasts a first slot claimed twice`。驗證：修改前紅、修改後綠。
- [x] 2.2 `RulesAloneOnUndo.firstSlotClaimedTwice`、`forecast(for:)` 在第一個 guard 之後判斷、`Server.rulesAloneReason` 的新句子。驗證：2.1 的測試綠；`SeriesDeleteForecastWiringTests` 綠。

## 3. 批次 undo

- [x] 3.1 `UndoBatchRestoreTests`：批次中一個成員是 #560 的紀錄，批次 undo 的文字說那個系列只依規則重建，日曆上每個場次都在。驗證：該測試綠（批次走同一個 restore，修改前它會少一個場次）。

## 4. 與 `main` 的對照

- [x] 4.1 `ZonedSeriesUndoOnMainTests.testAZonedRecordIsCapturedAndRestoredAsOnMain`：#560 那一格（UTC、每日、移 24 小時、第二個場次）以座標列出，斷言 `main` 少一個場次、本版 `notApplied` 且每個場次都在；其餘每一格仍與 `main` 完全相同。`FloatingSeriesUndoMatrixTests.testEveryCellIsRestoredAsOnMain`：判斷成立、而且答案與 `main` 不同的格子（由測試自己從 `main` 的 capture 判斷，不經 production 的判斷）列出並釘住數目：420 格，全是 `main` 自己的檢查判為 rejected 的格子，依 RID 種類與路徑分列；每一格斷言 production 只依規則重建。驗證：兩個測試在三個時區綠。

## 5. 文字

- [x] 5.1 `Server.swift` 的 `delete_event`、`delete_events_batch`、`undo` 說明與預告說明，`mcpb/manifest.json` 同步；`CHANGELOG.md`、`README.md`、`README_zh-TW.md` 的整個系列 undo 與預告段落。驗證：`ManifestParityTests`、`UndoForecastDocsTests` 新增的 #560 釘選各出現剛好一次。
- [x] 5.2 `.claude/rules/mcp-binary-version-testing.md` 新增 #560 的 release gate 一節（尚未執行）。驗證：`UndoForecastDocsTests` 釘選該節標題與「尚未執行」各一次。

## 6. 檢查

- [x] 6.1 全套測試在主機時區、`TZ=UTC`、`TZ=America/Los_Angeles` 各跑一次並記下摘要行；確認沒有刪除的測試函式。
- [x] 6.2 Mutants：拿掉判斷的第二個條件，真的改過第一個場次的測試要紅；拿掉 restore 的 guard，store 層測試要紅。
