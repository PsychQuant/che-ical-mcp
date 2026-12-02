## 1. Headless fallback（#621）

- [x] 1.1 `SetupWindow.run()` 的 `#else` 改成編譯期 `#error`，`SetupWindow.swift` 不再有 semaphore、`.wait()` 或 `requestBoth`；修正 `SetupWindow`、`runInteractive()` 與 `SetupRunner.swift` 開頭的註解。驗證：`SetupWindowWiringTests.testTheHeadlessFallbackIsACompileTimeError` 在未修的 source 上變紅。

## 2. 設定頁按鈕與開頭文字（#622）

- [x] 2.1 `SetupEntityState.offersSettingsPane` 與 `SetupSettingsPane.urlString(for:)`；`entityRow` 在 `offersSettingsPane` 時放「Open System Settings」，呼叫 `openSettings(entity)`；denied 的說明改成指向這一列的按鈕。驗證：`SetupSettingsPaneTests` 與 wiring pin 在未修的 source 上變紅。
- [x] 2.2 `SetupRunner.openingLines(nonInteractive:)`，`main.swift` 印它，修正 `runInteractive()` 上方的註解。驗證：非互動兩行一字不改；`testNoBannerForSetupFlag` 照舊通過。
- [x] 2.3 `mcpb/README.md` 第 3 步與 `README.md` 的 launchd 段描述設定視窗。驗證：`SetupWindowDocsTests`。

## 3. Spec 與封存測試

- [x] 3.1 MODIFIED 兩個 requirement；`ArchivedChangesDocsTests` 改成拿最後一個帶有該 requirement 的封存 delta 比對，並釘住 `setup-window-gui` 被後來改過的正好是這兩個 requirement；`testTheSetupFallbackIsNotWrittenAsRequiredBehaviour` 改寫。驗證：canonical 與新 delta 差一個字時變紅。
- [x] 3.2 CHANGELOG `[Unreleased]`、release gate（使用者在場：Reminders 被拒時按鈕開的頁、互動路徑的開頭兩行）。
- [ ] 3.3 三個時區的 suite、移除測試檢查、mutants、CI。
