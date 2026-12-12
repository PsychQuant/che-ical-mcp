## MODIFIED Requirements

### Requirement: A name and source that match more than one calendar are refused

Only the calendars of the kind a tool works on (event calendars or reminder lists) SHALL be candidates. When more than one candidate matches `calendar_name`, and either `calendar_source` was given or every match has the same source title, the server SHALL refuse the call on every lookup that resolves one calendar, read or write, and SHALL NOT choose one of them or read them together. The refusal SHALL change nothing in the store. It SHALL give the count of matching calendars. It SHALL list each candidate's `id` when every candidate `id` consists only of ASCII letters, digits and hyphens and is 1 to 64 characters long, and otherwise SHALL list none. It SHALL NOT contain any calendar title or source title. It SHALL tell the caller to pass `calendar_id` when the lookup serves a tool that takes one, and otherwise to rename one of the calendars in the Calendar or Reminders app. `delete_events_batch`, the reminder tools, and the target calendar of `copy_event` and `move_events_batch` take no `calendar_id`.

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

#### Scenario: A tool that takes no calendar id refuses with another remedy

- **WHEN** a lookup for a tool without a `calendar_id` argument finds two calendars of one account that match
- **THEN** it is refused and the text tells the caller to rename one of the calendars, not to pass `calendar_id`

##### Example: the remedy follows the tool

| Lookup | The refusal tells the caller to |
|---|---|
| the range reads of list_events, list_events_quick, search_events and check_conflicts | pass calendar_id |
| create_event and update_event | pass calendar_id |
| the listing delete_events_batch deletes from | rename one of the calendars |
| the target of copy_event and move_events_batch | rename one of the calendars |
| the reminder tools | rename one of the calendars |

---
