## Why

非互動的 `--setup` 開頭印兩行：「CheICalMCP Setup — Requesting Calendar & Reminders permissions...」與「(This triggers macOS TCC permission dialogs for this binary)」。這條路不送請求、不跳對話框（#143），只回報每一項的狀態，所以兩行說的不是事實。`idd-625-setup-texts` 原本照 Choice Default Record 保留它們；維護者在 #625 決定這次就改（Decision comment，「這次就改」），覆蓋那筆紀錄。

## What Changes

- `SetupRunner.openingLines(nonInteractive: true)` 改成：
  - `CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.`
  - `(No permission dialog can appear here. To grant access, run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac; in the window that opens, click Grant for an entity not yet decided. For one that is denied or write-only, its Open System Settings button only opens the System Settings pane, where access is switched on or upgraded to full access (unless a policy restricts it).)`
  （第 1 輪寫的是另一句第二行，叫使用者對每一個還沒授權的項目按 Grant；PR #650 第 2、3 輪 verify 之後改成這一句：被拒的那一項按 Grant 不會有對話框，Open System Settings 只會打開設定頁。）
- spec `setup-permission-flow`：互動路徑的 requirement 與 scenario 不再引用舊的第一行，改說不印非互動路徑的開頭兩行；非互動路徑的 requirement 加上開頭兩行要說什麼、不說什麼，並加一個 scenario。
- 註解（`openingLines`、`SetupOpeningLinesTests`）、CHANGELOG `[Unreleased]` 的 #625 條目、release gate（第 1 步的引用，加第 6 步看非互動路徑的兩行）。
- PR #650 第 3 輪：同一次非互動執行最後的說明改成依每一項的狀態寫（從沒請求過、被拒或受限、write-only），指向 `Authorization target:` 或 `WARNING:` 那一行點名的 app，不再寫死 CheICalMCP；skipped 狀態行不再說 Grant manually。spec 的非互動 requirement 加上這一段與一個 scenario，兩行改成逐字引用。
- PR #650 第 4 輪：說明的標頭只寫 `What to do:`，不說授權歸誰；沒請求過的那一項只說這一次被判為非互動、所以這裡不會有對話框；denied 與 restricted 分開寫；要改設定的那兩種，點名這一次的 `Authorization target:` 或 `WARNING: macOS will record this grant for` 那一行（`unknown` 表示查不到）。
- 測試：釘住新的兩行（逐字與片語）、`mcpb/README.md` 第 3 步不含非互動的開頭行（它照舊引用互動的兩行）、`main.swift` 不含任何一條開頭行、spec 與 gate 不再引用舊行；`ArchivedChangesDocsTests` 把這個 change 加進清單，並記下它取代的兩個 requirement。

## Non-Goals

- 不改非互動路徑送不送請求與結束碼：一樣不送請求、逐項回報、有問題時以非零結束。最後印的說明在 PR #650 第 3 輪改成依每一項的狀態寫（What Changes 最後一項）。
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
  - `Sources/CheICalMCP/SetupRunner.swift`（兩行、註解、每一項的說明 `guidanceLines`，拿掉 `printGuidanceIfNeeded`）、`Sources/CheICalMCP/main.swift`（不再呼叫 `printGuidanceIfNeeded`）
  - 測試：`SetupOpeningLinesTests`、`SetupTextsDocsTests`、`SetupWindowDocsTests`、`SetupWindowWiringTests`、`SetupCommandTests`、`ArchivedChangesDocsTests`
  - 文字：`CHANGELOG.md`、`plugin/CHANGELOG.md`、`plugin/README.md`、`README.md`、`mcpb/README.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`.claude/rules/mcp-binary-version-testing.md`
- 印出的內容改變：比對舊兩行的 script 會找不到它們（CHANGELOG 寫明）。
