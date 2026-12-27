## MODIFIED Requirements

### Requirement: calendar_id selects one calendar

The tools `list_events`, `list_events_quick`, `search_events`, `check_conflicts`, `create_event`, `create_events_batch` (in each row), `update_event`, `delete_events_batch` (by date range), `list_reminders`, `search_reminders`, `list_reminder_tags`, `cleanup_completed_reminders` (without `reminder_ids`), `create_reminder`, `create_reminders_batch` (in each row) and `update_reminder` SHALL accept `calendar_id`, the `id` that `list_calendars` returns. `copy_event` and `move_events_batch` SHALL accept `target_calendar_id` for their target, with the rules of this requirement read for `target_calendar_id`, `target_calendar` and `target_calendar_source`. A tool that requires a calendar name SHALL accept the id in its place, and SHALL refuse a call that gives neither with a text that names both arguments; the text of each of the two arguments in its schema SHALL say that it is required unless the other is given. The schema states no condition for it, as a tool schema cannot be conditional at its top level for every client. A name, source or id argument of another JSON type SHALL refuse the call, or its row in a batch, whatever stands beside it, also in a mode that does not select by calendar (`event_ids`, `reminder_ids`). The refusal of a `create_reminders_batch` row that has a key the row does not take SHALL list `calendar_id` among the keys it takes. JSON null SHALL count as not given, except in `list_reminders`, `search_reminders`, `list_reminder_tags` and `cleanup_completed_reminders`, which SHALL refuse it. In those four tools a source without a name and without an id SHALL be refused, with a text that names both. A `calendar_id` SHALL select the one calendar with that `id` among the calendars of the kind the tool works on; an `id` of a calendar of the other kind, and an empty `calendar_id`, SHALL be refused as not found. When `calendar_name` or `calendar_source` is given with `calendar_id`, the selected calendar alone SHALL be compared with them, by the title and source match (exact, then ignoring case); when it does not match, the call SHALL be refused and SHALL change nothing. Neither argument is ignored.

#### Scenario: calendar_id picks one of two same-title calendars

- **WHEN** a lookup carries the `calendar_id` of one of two event calendars that share a title and an account
- **THEN** that calendar is returned

##### Example: calendar_id against name and source

| calendar_id | calendar_name | calendar_source | Result |
|---|---|---|---|
| pair member 1 | (none) | (none) | pair member 1 |
| pair member 1 | Calendar A | iCloud | pair member 1 |
| pair member 1 | Work | (none) | refused, the name does not match |
| pair member 1 | Calendar A | Google | refused, the source does not match |
| a reminder list | (none) | (none) | refused as not found |
| an id no calendar has | (none) | (none) | refused as not found |
| (empty) | Calendar A | (none) | refused as not found |

#### Scenario: Every tool hands the id to its lookup

- **WHEN** a tool is called with its id argument and no name and no source
- **THEN** the lookup of that tool receives the id, and no name and no source

##### Example: the id reaches the lookup of each tool

| Tool | Argument | The lookup receives |
|---|---|---|
| list_reminders | calendar_id | the id alone |
| search_reminders | calendar_id | the id alone |
| list_reminder_tags | calendar_id | the id alone |
| cleanup_completed_reminders | calendar_id | the id alone |
| create_reminder | calendar_id | the id alone |
| create_reminders_batch, in a row | calendar_id | the id alone |
| update_reminder | calendar_id | the id alone |
| delete_events_batch, with before_date and after_date | calendar_id | the id alone |
| copy_event | target_calendar_id | the id alone |
| move_events_batch | target_calendar_id | the id alone |

#### Scenario: A wrong id never widens a call

- **WHEN** a tool that deletes is called with an id argument that cannot select a calendar
- **THEN** the call is refused before anything is listed or deleted, and is not run on every calendar

##### Example: ids that are refused

| Tool | calendar_id | Result |
|---|---|---|
| cleanup_completed_reminders | the number 5 | refused, nothing listed |
| delete_events_batch | the number 5 | refused, nothing listed |
| cleanup_completed_reminders | (empty) | the lookup receives the empty id, which it refuses as not found |
| delete_events_batch | (empty) | the lookup receives the empty id, which it refuses as not found |
| cleanup_completed_reminders | null | refused, nothing listed |
| delete_events_batch, with no calendar_name | null | refused, nothing listed |
| delete_events_batch, with calendar_name Work | null | counts as not given: the lookup receives the name Work |

#### Scenario: The arguments that select a calendar are checked

- **WHEN** a tool that selects a calendar gets an argument of another type, or no name and no id where one is required
- **THEN** it is refused before the lookup, and a batch refuses only that row

##### Example: arguments that are refused

| Call | Result |
|---|---|
| any of these tools, its name, source or id argument is the number 5, the others are valid | refused: that argument must be a string |
| create_reminders_batch, a row with the name Work and the id 5, and a valid row | the first row is refused, the second goes on |
| cleanup_completed_reminders with reminder_ids and the id 5 | refused: `calendar_id must be a string` |
| a row of create_reminders_batch with the name Work and the id null | the lookup receives the name alone |
| list_reminders, search_reminders, list_reminder_tags, cleanup_completed_reminders with the name Work and the id null | refused |
| the other tools with the name Work and the id null | the lookup receives the name alone |
| copy_event, move_events_batch with neither argument | refused: `target_calendar or target_calendar_id is required` |
| create_reminder, and a row of create_reminders_batch, with neither argument | refused, that row alone: `calendar_name is required for creating reminders (or calendar_id)` |
| delete_events_batch with a date range and neither argument, and no event_ids | refused: `Either event_ids or calendar_name or calendar_id` |

#### Scenario: A calendar named by its id alone

- **WHEN** `delete_events_batch` deletes by date range, as a dry run or for real
- **THEN** its answer has `calendar` with the name the call gave and `calendar_id` with the id it gave, and leaves out the one it did not give

##### Example: the answer and the calendar

| calendar_name | calendar_id | Answer |
|---|---|---|
| Work | (none) | `calendar` is Work, no `calendar_id` |
| (none) | A1 | `calendar_id` is A1, no `calendar` |
| Work | A1 | both |

#### Scenario: A target named by its id alone

- **WHEN** `copy_event` or `move_events_batch` names its target by `target_calendar_id` alone, or by neither argument
- **THEN** the answer repeats the arguments the call gave, and a call with neither is refused

##### Example: the answer and the target

| target_calendar | target_calendar_id | Answer |
|---|---|---|
| Work | (none) | `target_calendar` is Work, no `target_calendar_id` |
| (none) | A1B2-C3 | `target_calendar_id` is A1B2-C3, no `target_calendar` |
| Work | A1B2-C3 | both |
| (none) | (none) | refused: `target_calendar or target_calendar_id is required` |
