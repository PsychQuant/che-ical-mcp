## Why

#743 的第 2 輪 verify 留下 4 個 Blocking 與 13 個 In-scope fix。其中一半來自同一個原因：hook 用 Python 另寫了一份日期解析，與 server 的 Swift 解析器不一致，也多了 Python 自己的失敗方式（啟動失敗、缺時區資料、接受非 JSON）。使用者決定改用 Swift。

## What Changes

- 判斷搬進 server 的 binary：`CheICalMCP --check-event-input`，用 server 的 `FlexibleDate` 與參數檢查。hook 只剩一支 shell，binary 不在、太舊或失敗時放行。刪掉 `multi_day_guard.py`。
- 日期的規則改以事件時區的時鐘為先，同一對時刻得到同樣的日子；時鐘回撥的日子也算進去。
- 重送的記錄只寫不刪，沒有清理，也就沒有清理的競態。
- `update_event` 的理由不再多一句「如果已是全天」；「多個場次分開建」只留在被擋下的說明裡。
- skill 寫明全天是日期格式規則的例外；整理既有事件時，看所有跨過一天以上的有時間事件。
- 測試改成 Swift，由 `swift test` 跑，CI 不再需要另一個步驟。

## Non-Goals

- `itinerary_reminder.py` 改成 Swift：另開 issue。
- 不改門檻，也不改兩級的擋法。

ASSUMPTION: hook 只找 `~/bin/CheICalMCP`，那是 plugin 的 wrapper 安裝的位置；裝在別處的 binary 不受這支 hook 保護。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `multi-day-period-guard`: 由 server 的 binary 判斷，並補上第 2 輪 verify 指出的條件

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `Sources/CheICalMCP/MultiDayGuard.swift`（新檔）、`Sources/CheICalMCP/main.swift`、`Sources/CheICalMCP/Version.swift`、`plugin/hooks/multi-day-guard.sh`、`plugin/hooks/multi_day_guard.py`（刪除）、`plugin/skills/calendar-management/SKILL.md`、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`、`CHANGELOG.md`、`CLAUDE.md`、`.github/workflows/test.yml`、`Tests/CheICalMCPTests/MultiDayGuardTests.swift`（新檔）、`Tests/CheICalMCPTests/MultiDayGuardBinaryTests.swift`（新檔）、`Tests/CheICalMCPTests/MultiDayGuardDocsTests.swift`（新檔）、`scripts/tests/multi-day-guard-test.sh`（刪除）、`scripts/tests/multi-day-guard-random.py`（刪除）
