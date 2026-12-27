## Why

#743：代表「哪幾天」的期間（某一週、某段考試期間）被建成有時間的多天事件，行事曆 App 把它畫成從早到晚的色塊，蓋住週檢視。skill 沒有寫何時該用全天，hook 不看長度，server 對多天的有時間事件不警告。使用者決定：直接擋下，讓 Claude 改成全天重送。

## What Changes

- 新增 `PreToolUse` hook `multi-day-guard.sh`（邏輯在 `multi_day_guard.py`），看 `create_event`、`create_events_batch` 的每一列、`update_event`，兩種 server 名稱都看。
- 24 小時以上、整天形狀的有時間事件一律拒絕（`permissionDecision: "deny"`），理由裡給出全天的寫法與日期。
- 24 小時以上、有真實時刻的事件先拒絕一次；同一個 session 把同一個呼叫原樣再送一次就放行。
- 不到 24 小時、讀不出起訖、hook 自己出錯時都放行。
- `calendar-management` skill 與 `/quick-event` 寫明何時用全天、被拒絕時怎麼做；skill 另寫整理既有事件的步驟，改之前先問使用者。

## Non-Goals

- server 端的警告或拒絕（沒有 hook 的 client），在 #745。
- `verify-weekday.sh` 的輸出送不到 Claude，在 #744。
- 不到 24 小時、但其實是整天的事件（例如一天的 00:00 到 23:59）。
- 不採用 `"ask"`（使用者選了直接擋），也不用 `updatedInput` 自動改成全天（會悄悄改掉使用者要的時刻）。

ASSUMPTION: 門檻是 24 小時，而且有真實時刻的長事件以「原樣重送」放行；issue 只寫「例如 24 小時以上」與「要有放行的方法」。

## Capabilities

### New Capabilities

- `multi-day-period-guard`: 寫入之前擋下以有時間的形式寫入的多天期間

### Modified Capabilities

(none)

## Impact

- Affected specs: `multi-day-period-guard`
- Affected code: `plugin/hooks/multi-day-guard.sh`（新檔）、`plugin/hooks/multi_day_guard.py`（新檔）、`plugin/hooks/hooks.json`、`scripts/tests/multi-day-guard-test.sh`（新檔）、`.github/workflows/test.yml`、`plugin/skills/calendar-management/SKILL.md`、`plugin/commands/quick-event.md`、`plugin/CLAUDE.md`、`plugin/README.md`、`plugin/CHANGELOG.md`
