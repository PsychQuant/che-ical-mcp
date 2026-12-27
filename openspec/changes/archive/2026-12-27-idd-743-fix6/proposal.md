## Why

#743 第 6 輪 verify 沒有 Blocking，成立的 4 項都是文字。

## What Changes

- 規格：情境的條件改成「事件時區沒有整天形狀」，兩個範例寫明 Mac 的時區，時刻寫到秒。
- README：記錄留不住時，第一次就放行。
- 程式的行為不改。

## Non-Goals

- 記錄檔的權限被人改掉、檢查的瞬間 binary 被換掉：第 6 輪判定不修，理由在報告裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 只改字，與行為一致

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `plugin/README.md`、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`
