# calendar-resolution Specification

## Purpose

How a tool call finds the one calendar it acts on, from a title, a source and a calendar `id`, and what it does when the call matches none, several, or contradicts itself (#604).

## Requirements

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


<!-- @trace
source: idd-604-fix2
updated: 2026-12-12
code:
  - Tests/CheICalMCPTests/UpdatedIdentifierTests.swift
  - README_zh-TW.md
  - plugin/skills/calendar-management/SKILL.md
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/Server.swift
  - docs/DESIGN_PRINCIPLES.md
  - README.md
-->

---
### Requirement: calendar_id selects one calendar

The tools `list_events`, `list_events_quick`, `search_events`, `check_conflicts`, `create_event`, `create_events_batch` (in each row) and `update_event` SHALL accept `calendar_id`, the `id` that `list_calendars` returns. A `calendar_id` SHALL select the one calendar with that `id` among the calendars of the kind the tool works on; an `id` of a calendar of the other kind, and an empty `calendar_id`, SHALL be refused as not found. When `calendar_name` or `calendar_source` is given with `calendar_id`, the selected calendar alone SHALL be compared with them, by the title and source match (exact, then ignoring case); when it does not match, the call SHALL be refused and SHALL change nothing. Neither argument is ignored.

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

---
### Requirement: create_calendar can name the account

`create_calendar` SHALL accept an optional `calendar_source`, the account's title as `list_calendars` returns it in `source`. Without it the calendar or list SHALL go into the default account, as before. A value that is not a string, JSON null included, SHALL be refused, so that a missing value does not become a write into the default account. With it, the account SHALL be the one whose title equals the value, or, when none does, the one whose title equals it after both are made lowercase, as the other tools compare titles. When several accounts match, those that hold no calendar of the requested kind SHALL be left out, and when that does not leave one account the call SHALL be refused. A value that matches no account SHALL be refused, and the empty string SHALL be refused also when an account has an empty title. Each of these refusals SHALL happen before anything is written and SHALL contain no account title except the caller's own value.

With `calendar_source`, a calendar of the same title and kind SHALL count as already existing only when it is in the chosen account.

When the store refuses the new calendar because the account takes no new calendars or no calendars of that kind, the answer SHALL say that this account does not accept it and that the save was refused, with the EventKit error code. When it cannot be checked whether a refused reminder list was saved, the answer SHALL stay the one that says so, with the same code.

When a save into a named account reports no error, the answer SHALL be "created" only when a new store, read after the save, shows the calendar in the account chosen at the start of the call. Otherwise it SHALL say that the calendar could not be seen there and to look at `list_calendars` before trying again, and no undo entry SHALL be recorded; what was saved SHALL NOT be removed, and the next read SHALL ask for a refresh as after any save that returned. A reminder list whose save reported an error and which a new store then shows as saved SHALL be answered as created without a second look, unless that store does not show it in the account chosen at the start of the call, whatever account the server's own copy of the list names, which SHALL be answered like a calendar that could not be seen.

#### Scenario: The account is chosen by its title

- **WHEN** `create_calendar` is called with a `calendar_source`
- **THEN** the calendar goes into the account that value selects, or the call is refused before the save and nothing is written, or the answer says that the calendar could not be seen there

##### Example: which account a value selects

| Accounts (title, holds a calendar of the kind) | calendar_source | Result |
|---|---|---|
| iCloud yes, Google yes | iCloud | iCloud |
| iCloud yes, Google yes | icloud | iCloud |
| work yes, Work yes | Work | Work |
| iCloud yes, Google yes | Exchange | refused, no account matches |
| iCloud yes | (empty) | refused, no account matches |
| iCloud yes, (empty title) yes | (empty) | refused, no account matches |
| Google yes, Google no | Google | the one that holds a calendar of the kind |
| Google yes, Google yes | Google | refused, 2 accounts match |
| Google no, Google no | Google | refused, 2 accounts match |

#### Scenario: The same title exists in another account

- **WHEN** `create_calendar` names an account and a calendar of the same title and kind is in another account only
- **THEN** it is not taken as existing

##### Example: where a title counts as existing

| Calendar titled A is in | calendar_source | Existing |
|---|---|---|
| Google | iCloud | no |
| iCloud | iCloud | yes |
| Google | (none) | yes |

#### Scenario: The account takes no new calendar

- **WHEN** the save is refused with an EventKit error that says the account takes no new calendar or none of that kind
- **THEN** the answer says so, and any other error is answered as before

##### Example: which refusals are explained

| EventKit error | Kind | The answer |
|---|---|---|
| 17 (the account allows no calendar to be added) | event | this account does not accept a new calendar, eventkit_error_17 |
| 24 (the account allows no reminders) | reminder | this account does not accept a new reminder list, eventkit_error_24 |
| 1 (no calendar) | reminder | unchanged |

#### Scenario: The save reports no error and the calendar is not there

- **WHEN** `create_calendar` names an account and the save reports no error
- **THEN** the answer is "created" only when a new store shows the calendar in that account

##### Example: what is answered as created

| A new store shows | Answered as created |
|---|---|
| the calendar as saved | yes |
| no calendar | no |
| the calendar in another account | no |
| nothing readable | no |
