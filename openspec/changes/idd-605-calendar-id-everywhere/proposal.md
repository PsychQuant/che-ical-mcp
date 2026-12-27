## Why

#604 refuses two calendars of one account that share a name, and gave `calendar_id` to seven event tools. The reminder tools, `delete_events_batch`, the target of `copy_event` and `move_events_batch`, and the plugin's routing rules still take a name only, so renaming a calendar is the only way past the refusal (#605).

## What Changes

- `calendar_id` for `list_reminders`, `search_reminders`, `list_reminder_tags`, `cleanup_completed_reminders`, `create_reminder`, `create_reminders_batch`, `update_reminder` and `delete_events_batch`; `target_calendar_id` for `copy_event` and `move_events_batch`.
- The refusals name the arguments of the tool that was called. The advice to rename a calendar goes, as every tool takes an id.
- An optional `calendar_id` on a `calendar_routing` rule.

## Non-Goals

- The gaps listed in #606 (a source without a name, rows without a calendar id, the text of the two-account refusal).
- An id for the list of the quota module.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `calendar-resolution`: every tool that selects one calendar takes an id
- `calendar-routing`: a rule can name its calendar by id

## Impact

- Affected specs: calendar-resolution, calendar-routing
- Affected code: Sources/CheICalMCP/Server.swift, Sources/CheICalMCP/EventKit/EventKitManager.swift, Sources/CheICalMCP/EventKit/CalendarResolution.swift, Sources/CheICalMCP/ReminderCleanup.swift, Sources/CheICalMCP/EventCopySource.swift, Sources/CheICalMCP/EventBatchDeletionSource.swift, Sources/CheICalMCP/ReminderReadSource.swift, Sources/CheICalMCP/ReminderWriteSource.swift, plugin/rules/calendar-routing.md, plugin/skills/calendar-management/SKILL.md, README.md, README_zh-TW.md
