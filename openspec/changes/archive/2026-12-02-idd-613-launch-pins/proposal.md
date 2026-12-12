## Why

PR #610 與 PR #612 的 verify 留下 14 項 LOW 與 INFO（#613）。每一項都是下面三種之一：測試 pin 檢查的比它註解說的少、斷言有沒有檢查都會過、文字已經過時。其中第 2 項的測試，在檢查退化時會在沒有 deny 變數的情況下啟動 debug server。

## What Changes

- `LaunchedBinary`：
  - 用解析後的路徑（`standardizedFileURL.resolvingSymlinksInPath()`）判斷系統程式。
  - `spawn` 不論路徑都讀它的 binary。
  - 註解收窄到實際讀了哪些 image。
- `LiveStoreGuardTests`：
  - 拒絕一律斷言原因。
  - `extraEntries` 的檢查改用帶有變數位元組、但不能執行的檔案。
  - 新增 pin：`envp` 來自 `entries`；deny 字面值在 Sources 裡只出現一次，且在 `#if DEBUG` 內。
  - launch scan 新增就地改 environment、`popen(`、`launchedProcess(`，並附寫法表。
- `SeriesExceptionsSpecDocsTests`：讀 `scenario`、`as in`、`as` 後面的每一個引用。
- `NoUnrequestedAllCalendarQueryWiringTests`：`[EKCalendar]?` 的預設值改沿用 `noCalendars` 的各種寫法，`noCalendars` 後面不能接字元。
- `AllDayOccurrenceSlotDocsTests`：再釘 spec 與 `UndoPostStateGuard.swift` 的註解。
- `AccessGateOrderDispatchTests`：
  - `wasRecurring` true 的 fixture 要在。
  - switch 行只略過寫得一字不差的那一行。
  - 「兩個」合成 batch。
  - 產生 fixture 的種類改成手寫清單。
- 文字：
  - `CLAUDE.md` 那一句 `LaunchedBinary` 指引。
  - CHANGELOG `[Unreleased]` 的 #600 與 #602 條目。
  - `UndoPostStateGuard.swift` 的一行註解。
  - 兩個 spec requirement。

## Non-Goals

- 不改 production 的行為。Sources 只改一行註解。
- 不把 `LaunchedBinary` 改成讀系統程式 arguments 裡的路徑；這部分仍由「啟動的檔案不寫 build 路徑」的 scan pin 涵蓋。
- 不把測試改成 Swift Testing。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `create-undo-edited-occurrences`：被接受的那個移動，條件寫成「host 的時區在那一天 00:00 UTC 時位於 UTC 或其以東」。
- `test-store-isolation`：Not covered 改成「兩個」同時含兩種實體的合成 batch。

## Impact

- Affected specs: `create-undo-edited-occurrences`、`test-store-isolation`
- Affected code:
  - 測試：
    - `Tests/CheICalMCPTests/Helpers/LaunchedBinary.swift`
    - `Tests/CheICalMCPTests/LiveStoreGuardTests.swift`
    - `Tests/CheICalMCPTests/SeriesExceptionsSpecDocsTests.swift`
    - `Tests/CheICalMCPTests/NoUnrequestedAllCalendarQueryWiringTests.swift`
    - `Tests/CheICalMCPTests/AllDayOccurrenceSlotDocsTests.swift`
    - `Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift`
  - 文字：
    - `Sources/CheICalMCP/EventKit/UndoPostStateGuard.swift`（只改註解）
    - `CLAUDE.md`
    - `CHANGELOG.md`
