## Why

非互動的 `--setup` 開頭印兩行：「CheICalMCP Setup — Requesting Calendar & Reminders permissions...」與「(This triggers macOS TCC permission dialogs for this binary)」。這條路不送請求、不跳對話框（#143），只回報每一項的狀態，所以兩行說的不是事實。`idd-625-setup-texts` 原本照 Choice Default Record 保留它們；維護者在 #625 決定這次就改（Decision comment，「這次就改」），覆蓋那筆紀錄。

## What Changes

- `SetupRunner.openingLines(nonInteractive: true)` 改成：
  - `CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.`
  - `(No permission dialog can appear here. To grant access, run --setup from Terminal.app on this Mac and click the Grant button of each entity not yet granted in the window that opens.)`
- spec `setup-permission-flow`：互動路徑的 requirement 與 scenario 不再引用舊的第一行，改說不印非互動路徑的開頭兩行；非互動路徑的 requirement 加上開頭兩行要說什麼、不說什麼，並加一個 scenario。
- 註解（`openingLines`、`SetupOpeningLinesTests`）、CHANGELOG `[Unreleased]` 的 #625 條目、release gate（第 1 步的引用，加第 6 步看非互動路徑的兩行）。
- 測試：釘住新的兩行（逐字與片語）、`mcpb/README.md` 第 3 步與 `main.swift` 都不含任何一條開頭行、spec 與 gate 不再引用舊行；`ArchivedChangesDocsTests` 把這個 change 加進清單，並記下它取代的兩個 requirement。

## Non-Goals

- 不改非互動路徑的行為：一樣不送請求、逐項回報、有問題時印手動授權的說明、以非零結束。
- 不改執行期的拒絕訊息（#649）。
- 不跑 `--setup`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`：「Interactive --setup presents TCC dialogs from a foreground app context」不再引用舊的非互動行；「Non-interactive --setup reports status without blocking on a dialog」加上開頭兩行的規定與 scenario。

## Impact

- Affected specs: `setup-permission-flow`
- Affected code:
  - `Sources/CheICalMCP/SetupRunner.swift`（兩行與註解）
  - 測試：`SetupOpeningLinesTests`、`SetupTextsDocsTests`、`SetupWindowDocsTests`、`SetupWindowWiringTests`、`ArchivedChangesDocsTests`
  - 文字：`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
- 印出的內容改變：比對舊兩行的 script 會找不到它們（CHANGELOG 寫明）。
