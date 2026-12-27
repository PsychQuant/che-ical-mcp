## Why

#743 第 5 輪 verify 沒有 Blocking，留下 8 個 In-scope fix：規格有一個保證寫得比實作強、兩個情境的字與規則不一致，其餘是文件、測試與兩個極端情形。

## What Changes

- shell 不再比對 binary 的輸出，規格也不再保證：以 0 結束的輸出就是完整的。目標不是一般檔案時放行。
- 兩個情境的字改成與「看時鐘讀數、先看事件時區」的規則一致；行為不變。
- 選項讀不到輸入時以 0 結束。
- README 寫明重送以拒絕理由為準；放行範例的標記移到真正驗輸出與結束碼的測試；鎖的測試有自己的時限。

## Non-Goals

- 被時區整天跳過的日期、只保存整秒的檔案系統：第 5 輪判定不修，理由在報告裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 保證與情境的字和行為一致

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `Sources/CheICalMCP/main.swift`、`plugin/hooks/multi-day-guard.sh`、`plugin/README.md`、`Tests/CheICalMCPTests/MultiDayGuardTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardBinaryTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`
