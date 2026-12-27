## Why

#743 第 3 輪 verify 留下 2 個 Blocking 與 10 個 In-scope fix：回撥日的第二個午夜少一天、起訖跨午夜差一分鐘沒有認出、記錄的時間截秒與同時更新、shell 轉送不是拒絕的輸出，以及規格兩處的字比行為寬。

## What Changes

- 當地午夜開始的列，建議的日子就是它涵蓋的日子；時鐘差跨午夜計算。
- 記錄保留小數秒，判斷與更新在同一把鎖裡，讀不到就放行。
- shell 只轉送拒絕。
- 規格寫明哪些型別錯誤不由參數檢查處理，以及記錄寫不進去的條件。

## Non-Goals

- 西元 10000 年的結束日、binary 被單獨留下、輸入大小：第 3 輪判定不修，理由在報告裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 補上回撥日、跨午夜的時鐘差、同時重送與只轉送拒絕

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `Sources/CheICalMCP/MultiDayGuard.swift`、`plugin/hooks/multi-day-guard.sh`、`plugin/README.md`、`plugin/CHANGELOG.md`、`CHANGELOG.md`、`Tests/CheICalMCPTests/MultiDayGuardTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardBinaryTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`
