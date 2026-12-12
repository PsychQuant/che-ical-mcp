## Why

`--setup` 的互動路徑在 #164 之後改成先開設定視窗，但有兩處沒有跟著改（#621、#622）：

- `SetupWindow.run()` 給沒有 AppKit 或 SwiftUI 的 build 留了一條 headless fallback。它在 main actor 上等 semaphore，而要 signal 的 task 也要 main actor，所以永遠不會結束，也從來沒有發出任何請求。這個 package 只支援 macOS，這條路從來沒有編譯過，但 spec 把它寫成三個「intended outcome, not met」的 scenario（#621）。
- 視窗底部的「Open System Settings」一律打開「行事曆」那一頁；Reminders 被拒時，按鈕開錯頁（#622）。
- 互動路徑開頭印的兩行、`main.swift` 的註解、`mcpb/README.md` 第 3 步與 `README.md` 的 launchd 段，描述的還是開視窗之前的流程（#622）。

## What Changes

- 拿掉 headless fallback：`SetupWindow.run()` 在沒有 AppKit 或 SwiftUI 時是編譯期 `#error`。修好 fallback 也沒辦法在這個 package 裡編譯或執行，所以選擇移除（Diagnosis 的理由）。
- 設定頁的按鈕移到每一列：狀態是 denied、write-only 或 error 的那一列，有一個打開自己那一頁的「Open System Settings」。純值 `SetupEntityState.offersSettingsPane` 與 `SetupSettingsPane.urlString(for:)`。denied 的說明改成指向這一列的按鈕。
- 開頭的兩行改由 `SetupRunner.openingLines(nonInteractive:)` 產生：非互動路徑的兩行一字不改；互動路徑說會開設定視窗、按 Grant 才會請求、關掉視窗就結束。
- 文字：`main.swift` 的註解、`SetupWindow.swift` 與 `SetupRunner.swift` 的註解、`mcpb/README.md` 第 3 步、`README.md` 的 launchd 段、CHANGELOG `[Unreleased]`、release gate 一節。
- `ArchivedChangesDocsTests`：同一個 requirement 被後來封存的 change 改過時，拿最後那個 change 的 delta 比對；`setup-window-gui` 的封存內容不動。

## Non-Goals

- 不改非互動路徑的行為與輸出。
- 不在本機開設定視窗或互動式執行 `--setup`；Reminders 那一頁的連結有沒有效，留給 release gate 由使用者在場時看。
- 不改封存的 `setup-window-gui` delta 與 tasks。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `setup-permission-flow`：「Interactive --setup presents TCC dialogs from a foreground app context」拿掉 fallback 的三個 scenario，改寫成沒有 AppKit 或 SwiftUI 就不能編譯，並加上開頭兩行的 scenario；「The window grants access directly and surfaces the authorization target binary」改成每一列各自的設定頁按鈕。

## Impact

- Affected specs: `setup-permission-flow`
- Affected code:
  - `Sources/CheICalMCP/SetupWindow.swift`
  - `Sources/CheICalMCP/SetupRunner.swift`
  - `Sources/CheICalMCP/main.swift`
  - 測試：`SetupSettingsPaneTests`、`SetupOpeningLinesTests`、`SetupWindowWiringTests`、`SetupWindowDocsTests`、`ArchivedChangesDocsTests`
  - 文字：`mcpb/README.md`、`README.md`、`CHANGELOG.md`、`.claude/rules/mcp-binary-version-testing.md`
