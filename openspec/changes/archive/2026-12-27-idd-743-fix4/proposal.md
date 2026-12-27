## Why

#743 的四輪 verify 每一輪都有「建議的日期算錯」，後三輪都出在前一輪補的特例上。規則本身太複雜：看時區的日子、看字面的日子、看涵蓋的日子，再用兩小時的差決定用哪一個。

## What Changes

- 天數改成長度除以 24 小時的四捨五入，從起點那天數起。另外兩個分支刪掉。
- 記錄被別的程序鎖住時放行，不等。
- shell 要求輸出有頭有尾才轉送。
- skill 與 README 明說：只有拒絕理由提出時，原樣重送才有用。

結束在回撥日第二個午夜的列，因此不再把那一天算進去。寫的人要的是到那個日期為止，全天事件的結束日也是不含的，這樣才是原本的意思。

## Non-Goals

- umask 讓新記錄不可讀的情形：重送時一樣放行，不處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 日子的規則換成長度的四捨五入

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `Sources/CheICalMCP/MultiDayGuard.swift`、`plugin/hooks/multi-day-guard.sh`、`plugin/skills/calendar-management/SKILL.md`、`plugin/README.md`、`Tests/CheICalMCPTests/MultiDayGuardTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardBinaryTests.swift`、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`
