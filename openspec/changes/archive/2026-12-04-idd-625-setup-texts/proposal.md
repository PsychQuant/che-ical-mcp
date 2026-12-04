## Why

PR #624 把 `--setup` 的操作說明改成設定視窗之後，還有幾處文字說的跟程式做的不一樣（#625）：

- 三句疑難排解（`mcpb/README.md` 的 Alt method、`troubleshoot-tcc` 第 6 步、`README.md` 的 launchd 註記）說跑 `--setup` 就會送出請求、把 CheICalMCP 加進「隱私權與安全性」。互動路徑只在按下 Grant 時才送請求；非互動路徑什麼都不送（#143）。
- `SetupRunner.openingLines(nonInteractive:)` 與 `SetupOpeningLinesTests` 的註解說非互動路徑自己送出兩個請求；`requestBoth` 的註解說它請求兩個權限。它唯一的呼叫者傳 `true`，請求的 closure 從來不會被呼叫。
- 互動路徑的第二行說按下 Grant 後 macOS 就會顯示對話框，而且是「for this binary」。被拒或受限的那一列也有 Grant 按鈕，按了不會有對話框；re-exec 沒發生時，授權記在 host 上（下一行的 `WARNING:` 會說）。
- `ArchivedChangesDocsTests` 的類別註解寫「eight changes archived on 2026-12-02」，清單是九個，日期也不再固定。
- `SetupView` 裡兩個 `entityRow(…, entity:)` 呼叫沒有 pin，把 `.event` 與 `.reminder` 對調，每個測試都還會過。

## What Changes

- 三句改成：從 Terminal 跑 `--setup`，在視窗裡按那一項的 Grant 按鈕；macOS 要先收到請求才會把 app 列進清單，只開視窗不會送出請求（從程式碼讀出，沒有在裝置上量過；第 1 輪寫的是「加進清單的是那個按鈕送出的請求」，PR #650 第 3 輪改掉）。
- 互動路徑第二行：保留「Nothing is requested until you click a Grant button there;」與「Close the window to finish.」，改說還沒決定的那一列會出現 macOS 的對話框、被拒的那一列不會、它有自己的 Open System Settings 按鈕（write-only 那一列按 Grant 會怎樣沒有量過，這一行不說；第 1 輪寫的是「只有還沒決定的那一列」，PR #650 第 2 輪改掉）；拿掉「for this binary」。`mcpb/README.md` 第 3 步引用這一行，一起改。
- 註解：`openingLines`、`requestBoth`、`SetupOpeningLinesTests` 說非互動路徑不送請求、只回報狀態，它的兩行照舊印。`ArchivedChangesDocsTests` 的類別註解不寫固定的數目與日期。
- `README.md` 裡 #143 那段說從 Terminal 跑 `--setup`「to trigger the dialog」，改成在視窗按 Grant 才有對話框；`TCCDriftDetectorBannerTests` 一句斷言訊息（request → report）。
- 新的 pin：三句各在自己的段落點名 Grant 按鈕一次、舊句不在；註解的新舊句；`requestBoth` 在 `Sources/` 只有一個呼叫且傳 `true`；非互動的 `evaluateEntity` 在任何狀態都不呼叫 request；兩個 `entityRow` 呼叫的標籤、狀態與 entity。
- CHANGELOG `[Unreleased]`，plugin 的 changelog（`plugin/CHANGELOG.md` 與 `plugin/README.md`）。

## Non-Goals

- 非互動路徑印的兩行（「Requesting Calendar & Reminders permissions...」與「(This triggers macOS TCC permission dialogs for this binary)」）一字不改：issue 沒有要求改印出的內容，#621／#622 的封存 change 把「非互動路徑保留它的兩行」列為 Non-Goal，canonical spec 的 scenario 也引用第一行。要不要改留給維護者決定（Diagnosis 的 Choice Default Record）。
- 不改 `EventKitManager.accessDeniedMessage` 的執行期訊息；同樣的說法另開 #649。
- 不改 `requestBoth` 的簽名與行為，不開設定視窗、不跑 `--setup`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: (none)
- Affected code:
  - `Sources/CheICalMCP/SetupRunner.swift`（兩個註解、互動路徑第二行）
  - 測試：`SetupTextsDocsTests`（新）、`SetupOpeningLinesTests`、`SetupCommandTests`、`SetupWindowWiringTests`、`ArchivedChangesDocsTests`（類別註解）、`TCCDriftDetectorBannerTests`（一句斷言訊息）
  - 文字：`README.md`、`mcpb/README.md`、`plugin/skills/troubleshoot-tcc/SKILL.md`、`CHANGELOG.md`、`plugin/CHANGELOG.md`、`plugin/README.md`
