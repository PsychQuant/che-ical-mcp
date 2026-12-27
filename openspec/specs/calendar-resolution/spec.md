# calendar-resolution Specification

## Purpose

How a tool call finds the one calendar it acts on, from a title, a source and a calendar `id`, and what it does when the call matches none, several, or contradicts itself (#604).

## Requirements

### Requirement: A name and source that match more than one calendar are refused

Only the calendars of the kind a tool works on (event calendars or reminder lists) SHALL be candidates. When more than one candidate matches `calendar_name`, and either `calendar_source` was given or every match has the same source title, the server SHALL refuse the call on every lookup that resolves one calendar, read or write, and SHALL NOT choose one of them or read them together. The refusal SHALL change nothing in the store. It SHALL give the count of matching calendars. It SHALL list each candidate's `id` when every candidate `id` consists only of ASCII letters, digits and hyphens and is 1 to 64 characters long, and otherwise SHALL list none. It SHALL NOT contain any calendar title or source title. It SHALL name the arguments the tool has for the title and the source, and tell the caller to pass the tool's id argument: `target_calendar_id` for the target of `copy_event` and `move_events_batch`, `calendar_id` for every other tool.

The one exception: when no `calendar_source` was given and the matches have more than one distinct source title, as written, the server SHALL refuse as it did before #604, with a text that repeats the caller's `calendar_name` and asks for `calendar_source`, and that holds no source title and no `id`. One matching calendar SHALL be used as before. `find_duplicate_events` does not resolve one calendar: it reads every calendar its `calendar_names` match, as before #604.

#### Scenario: Two event calendars share a title and an account

- **WHEN** a lookup is made with a `calendar_name` and `calendar_source` that two calendars of the requested kind match
- **THEN** it is refused with the count and the two `id`s, and no calendar is returned

##### Example: two calendars in one account are refused

| Kind looked up | calendar_name | calendar_source | Event calendars | Reminder lists | Result |
|---|---|---|---|---|---|
| event | Calendar A | iCloud | two titled Calendar A in iCloud | (none) | refused, count 2, both ids listed |
| event | Calendar A | iCloud | one titled Calendar A in iCloud | (none) | that calendar |
| event | Calendar A | (none) | one titled Calendar A in iCloud | one titled Calendar A in iCloud | the event calendar |

##### Example: a refusal names ids and no titles

| Candidate ids | The refusal lists ids | The refusal contains a title or source title |
|---|---|---|
| A1B2-C3, D4E5-F6 | yes | no |
| A1B2-C3, has space | no | no |
| A1B2-C3, an id with the Kelvin sign U+212A | no | no |

#### Scenario: A name two accounts share, with no source

- **WHEN** a lookup has no `calendar_source` and calendars of two different source titles match `calendar_name`
- **THEN** it is refused with the earlier text that asks for `calendar_source`

##### Example: two accounts without a source keep the earlier refusal

| calendar_name | Matches | The refusal asks for | The refusal contains |
|---|---|---|---|
| Calendar A | one in iCloud, one in Google | calendar_source | the caller's calendar_name, no source title, no id |

#### Scenario: The refusal names the arguments of the tool

- **WHEN** a lookup finds two calendars of one account that match
- **THEN** it is refused, and the text names the arguments of the tool that was called and tells the caller to pass its id argument

##### Example: the remedy follows the tool

| Lookup | The refusal names | The refusal tells the caller to |
|---|---|---|
| the target of copy_event and move_events_batch | target_calendar and target_calendar_source | pass target_calendar_id |
| every other tool that selects one calendar or reminder list | calendar_name and calendar_source | pass calendar_id |

---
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

---
### Requirement: list_calendars says which kind each row is

Each row of `list_calendars` SHALL carry `entity_types`, a list holding one name: the list the row was read from, `event` for the event calendars and `reminder` for the reminder lists. A calendar that both lists return SHALL appear as one row per list. Without `type`, the event calendars SHALL come first. The other fields of the row SHALL be unchanged.

#### Scenario: An event calendar and a reminder list share a title

- **WHEN** `list_calendars` is called without `type` and an event calendar and a reminder list share a title in one account
- **THEN** the row from the event list carries `entity_types` of `["event"]` and the row from the reminder list `["reminder"]`

##### Example: entity types of a row

| type argument | Lists read, in order | entity_types of their rows |
|---|---|---|
| event | event calendars | ["event"] |
| reminder | reminder lists | ["reminder"] |
| (none) | event calendars, then reminder lists | ["event"], then ["reminder"] |
