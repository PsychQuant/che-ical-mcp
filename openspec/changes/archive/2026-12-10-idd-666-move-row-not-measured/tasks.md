## 1. 測試先行（紅）

- [x] 1.1 `EditedOccurrenceAddressTests` 新測試，帶標記 spec-example: edited-occurrence-addressing / Move row in a series with no time zone（requirement「Move row names event_ids and the start day」）：沒有時區的計時系列、主機 `Asia/Taipei`，一個場次與兩個場次的 move row 文字各含 `In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways. Nothing was moved.` 剛好一次並以它結尾；有時區的系列與全天系列的 move row 文字不含 `this move was not measured`。驗證：在舊程式上紅。
- [x] 1.2 `EditedOccurrenceAddressTests` 既有的 Example「Floating series by start only」測試（requirement「Series identifier and day do not address an edited occurrence」）與同一個沒有時區的請求的 move row 逐字斷言，改成在 `the day it starts.` 之後、`Nothing was moved.` 之前含那一句。驗證：在舊程式上紅。
- [x] 1.3 [P] docs pins：`move_events_batch` 說明（`ManifestParityTests`）、兩份 README 的 #532 move row 那一點、CHANGELOG 的 #666 條目，各剛好一次；`ArchivedChangesDocsTests.changes` 列出 `idd-666-move-row-not-measured`。驗證：在舊文字上紅（`ArchivedChangesDocsTests` 封存後才綠）。

## 2. 改文字（綠）

- [x] 2.1 `EditedOccurrenceAddress`：一個共用常數，`request.isFloating` 時在兩個 `.moveRow` 分支的 `Nothing was moved.` 之前加上；註解說 move row 也帶這個說明。驗證：1.1、1.2 綠；既有的 everyCall 迴圈（沒有 `<`、`>`、`&`、#550、原本的日期）照常綠。
- [x] 2.2 [P] `Server.swift` 的 `move_events_batch` 說明，#532 那一句之後加同一個說明。驗證：1.3 的說明 pin 綠。
- [x] 2.3 [P] `README.md`、`README_zh-TW.md` 的 move row 那一點；CHANGELOG `[Unreleased]` 的 #666 條目（#652 條目與它的 pin 不動）。驗證：1.3 的 docs pin 綠。

## 3. 檢查

- [x] 3.1 改到的測試類別（`EditedOccurrenceAddress*`、`MoveRowNotMeasuredDocsTests`、`ManifestParityTests`、`FloatingFollowing*`）綠；相對 `origin/main` 沒有被刪的測試函式（新增三個）。完整 `swift test` 在封存之後跑（`ArchivedChangesDocsTests` 要封存後才綠），結果記在 issue 的 Implementation Complete。
- [x] 3.2 封存：metadata 沒有 email、canonical spec 的 `@trace` 區塊沒有被丟掉；links 與 archived 檢查通過，`ArchivedChangesDocsTests` 綠。
