## Problem

#536 第 3 輪 verify：兩個範例寫得比測試做的多；傳入空的 ID 時的錯誤沒寫；README 的用詞不準。

## Root Cause

規格或程式沒有涵蓋上面的情況。

## Proposed Solution

範例照測試做的事寫；規格寫明錯誤裡什麼時候給新 ID；README 與 changelog 改用詞並寫明重疊的呼叫不在保證內。

## Non-Goals

- 其他要求不變。

## Success Criteria

相關測試與本機 CI 閘門 0 失敗。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `undo-history-discard`: Reminder records follow the identifier a list change gave

## Impact

- Affected specs: `undo-history-discard`
- Affected code: `README.md`、`README_zh-TW.md`、`CHANGELOG.md`、`Tests/CheICalMCPTests/ReminderListChangeFollowTests.swift`
