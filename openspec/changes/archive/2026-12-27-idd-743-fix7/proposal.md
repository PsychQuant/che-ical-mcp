## Why

#743 第 5 到 7 輪 verify 都有「規格的情境與規則不一致」：情境各自再描述一次日期，與規則的字總有一處對不上。

## What Changes

- 規格裡講日子的情境指回同一條規則，不再自己描述。
- `/quick-event` 的時區指示只適用有時刻的事件；兩份 changelog 寫明記錄留不住時第一次就放行。
- 程式的行為不改。

## Non-Goals

- 第 7 輪判定不成立的輸入（`24:00:00`、西元 1 年以前、不合法的 JSON），理由在報告裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 情境指回同一條規則

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `plugin/commands/quick-event.md`、`CHANGELOG.md`、`plugin/CHANGELOG.md`、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`
