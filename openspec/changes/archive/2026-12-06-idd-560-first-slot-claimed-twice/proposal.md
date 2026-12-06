## Problem

整個系列刪除的 undo 可能少掉一個場次，而且刪除時沒有 `undo_note`、undo 的回答數目不對（PsychQuant/che-ical-mcp#560，2026-11-17 在 iCloud 量到）。形狀：每日系列的第二個場次單獨改過標題，整個系列經系列 ID、span `all` 往後移一天，再整個刪除並 undo。讀回只剩九個場次，第二天的場次（原本的與改過的都）不見；回答說「1 個單獨刪除的場次維持刪除」與「第一個場次單獨改過或刪過」，兩句都不對。

## Root Cause

整串移動之後，改過的場次的 `/RID=` 仍停在舊的時段，讀成時刻剛好是移動後系列的第一個時段。刪除時的紀錄因此在第一個時段同時記了一個沒改過的場次（`keptSlots`）與一個單獨改過的場次（`detached`），而改過的場次真正所在的時段兩邊都沒有。restore 把第一個時段當成系列的錨點，丟掉那筆改過的紀錄，又把改過的場次真正的時段當成多出來的時段移除。刪除時的預告只數「不在預測列表裡的時段」，第一個時段在預測裡，所以不給 `undo_note`。

## Proposed Solution

- 在紀錄上加一個純判斷 `SeriesExceptions.claimsFirstSlotTwice(seriesStart:)`：紀錄的視窗涵蓋系列的第一個時段，而且 `keptSlots` 與 `detached` 都有一筆與它同一時刻。
- `SeriesExceptionsRestorer.restore` 在判斷成立時回傳既有的「只依規則重建」結果（`notApplied`），不移除、不寫一次性事件。這樣的紀錄算作與重建的系列不符，既有的回答文字照用。
- `RulesAloneOnUndo` 加第二個理由 `firstSlotClaimedTwice`；`SeriesDeleteAnchor.forecast(for:)` 在第一個 guard 之後、baseline 與投影之前就從紀錄判斷，所以預告與 undo 一致。`Server.rulesAloneReason` 給它自己的句子（不帶數目，不說「不在預測列表裡」）。
- 這個預告經同一條路徑到 `delete_event`、`delete_events_batch` 的實際呼叫，以及 dry run 中有跑 capture 的列。

## Non-Goals

- #659：舊的 `/RID=` 落在較後的沒改過的時段（往後移 n 個週期且改的是第 k > n+1 個，或往前移）。那個形狀目前日曆是對的，只有數目錯；把判斷放寬到任何時段會讓那裡的編輯變成遺失，所以只看第一個時段。
- #660：改過的場次自己的刪除在整串移動之後的 undo。
- 把改過的場次寫回它真正的時段（選項 (a)）：紀錄看不出真正的時段，也沒有量過這樣的寫入。
- dry run 的預告範圍不放寬：capture 沒跑的列（規則不在模型內、超過列舉預算）仍然沒有預告。

## Success Criteria

- 上面的形狀（每日 +24 小時、每週 +7 天，三個時區），undo 之後每個場次都在，回答說只依規則重建，數目沒有錯。
- 真的單獨改過第一個場次（第一個時段不在 `keptSlots`）照 `main` 的路徑走。
- 刪除時給 `undo_note`，理由是這個新的句子；`delete_events_batch` 的實際呼叫與可預告的 dry run 列也一樣。
- `ZonedSeriesUndoOnMainTests` 裡只有 #560 那一格（UTC、每日、移一天、第二個場次）與 `main` 不同，其餘每一格與 `main` 相同。

## Impact

- Affected specs: `undo-history-discard`（讀改過場次時段的那條 requirement：一個寫明的例外，與預告的第二個理由）
- Affected code: `Sources/CheICalMCP/EventKit/SeriesExceptions.swift`, `Sources/CheICalMCP/EventKit/DeleteUndo.swift`, `Sources/CheICalMCP/Server.swift`, `mcpb/manifest.json`
- Tests: `SeriesExceptionsRestorerTests`, `ZonedSeriesUndoOnMainTests`, `SeriesDeleteForecastTests`, `UndoBatchRestoreTests`, `UndoForecastDocsTests`
- Texts: `CHANGELOG.md`, `README.md`, `README_zh-TW.md`, `.claude/rules/mcp-binary-version-testing.md`（release gate，尚未執行）
