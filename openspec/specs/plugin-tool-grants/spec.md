# plugin-tool-grants Specification

## Purpose

Which calendar tools the skills and commands of the plugin pre-approve, under the names Claude Code gives them for a server the user registered and for the server the plugin brings.

## Requirements

### Requirement: The plugin pre-approves the calendar tools under the names they have

Claude Code names the tools of the server `mcp__che-ical-mcp__<tool>` when the user registered it and `mcp__plugin_che-ical-mcp_ical__<tool>` when the plugin brings it. In every skill and command of the plugin, a tool of the server in `allowed-tools` that only reads or only creates SHALL be listed under both names. A tool that changes, moves or deletes what exists SHALL be listed under the plugin's name only where this requirement names it: `update_event` in `archive-event` (the maintainer's decision on #597) and `update_reminder` in `quota`, whose `sync` applies its updates without asking (`quota-reminders`). The plugin pre-approves no other such tool for the users of its server; whether it asks there is left to the user's own permission settings. No tool SHALL be listed under the plugin's name alone.

The tools that only read are `list_calendars`, `list_events`, `list_events_quick`, `search_events`, `check_conflicts`, `find_duplicate_events`, `list_reminders`, `search_reminders` and `list_reminder_tags`. The tools that only create are `create_calendar`, `create_event`, `create_events_batch`, `create_reminder` and `create_reminders_batch`. Every other tool of the server counts as one that changes, moves or deletes, `copy_event` included, as it can delete the original.

#### Scenario: A plugin user runs a skill or a command

- **WHEN** a skill or command of the plugin calls a tool of the server that the plugin brings
- **THEN** the plugin pre-approves every listed read and create, and of the tools that change, move or delete only `update_event` in `archive-event` and `update_reminder` in `quota`

##### Example: the tools of every file

| File, under `plugin/` | Under both names | Under the user's own name only |
|---|---|---|
| `skills/archive-event/SKILL.md` | list_calendars, list_events, search_events, create_event, update_event, check_conflicts, list_reminders | (none) |
| `skills/calendar-management/SKILL.md` | list_calendars, create_calendar, list_events, create_event, list_reminders, create_reminder, search_events, list_events_quick, create_events_batch, check_conflicts, find_duplicate_events | delete_calendar, update_event, delete_event, update_reminder, complete_reminder, delete_reminder, copy_event, move_events_batch, delete_events_batch |
| `skills/quota/SKILL.md` | list_calendars, create_calendar, list_reminders, search_reminders, create_reminder, update_reminder | (none) |
| `commands/quick-event.md` | list_calendars, check_conflicts, create_event, search_events, list_events | (none) |
| `commands/remind.md` | list_calendars, create_reminder | (none) |
| `commands/today.md` | list_events_quick, list_reminders | (none) |
| `commands/week.md` | list_events_quick, list_reminders | (none) |
| `skills/event-modules/SKILL.md` | list_calendars, list_events, search_events | (none) |
| `skills/itinerary-check/SKILL.md` | list_calendars, list_events, search_events | (none) |
