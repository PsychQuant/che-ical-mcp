## Why

#743 的第 1 輪 verify 指出 6 個 Blocking：不同時差的午夜會讓理由給出零天的全天日期、批次只列前十列、兩種 server 名稱共用重送資格、型別錯誤的輸入被擋、記錄目錄的檔案操作不夠小心、`/quick-event` 把單日也改成全天。另有幾項是程式這樣做而規格沒寫。

## What Changes

- 理由列出每一列；日期一定是首日早於末日隔天，而且涵蓋那一列的長度。
- 重送資格看完整的工具名稱；記錄只認空的一般檔案，只刪這種檔案。
- 型別錯誤、不存在的時差、被跳過的時刻、只有時刻的值都算讀不出來，放行。
- `/quick-event` 的單日預設還原。
- 規格寫明：全天呼叫不帶 `timezone`、多個場次分開建、從午夜到午夜的事件沒有第二次機會、重複事件留給使用者、記錄目錄的條件。

## Non-Goals

- 不改門檻，也不改兩級的擋法。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 補上第 1 輪 verify 指出的條件

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `plugin/hooks/multi_day_guard.py`、`plugin/hooks/multi-day-guard.sh`、`plugin/commands/quick-event.md`、`plugin/skills/calendar-management/SKILL.md`、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`、`scripts/tests/multi-day-guard-test.sh`、`scripts/tests/multi-day-guard-random.py`（新檔）
