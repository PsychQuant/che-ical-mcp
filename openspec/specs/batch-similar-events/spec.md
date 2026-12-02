# batch-similar-events Specification

## Purpose

What the similar-events search of `create_events_batch` reads (#590).

## Requirements

### Requirement: The similar-events search of a batch create reads only the rows' calendars

`create_events_batch` SHALL search for similar existing events only in the calendar each row was written to: the calendar of the event a created row saved, or of the existing event a skipped row matched. The search SHALL run once for each distinct pair of a row's title and that calendar, and SHALL NOT read any other calendar. A row that failed SHALL get no search. `similar_events` SHALL list only events found that way. An event a row of the batch created or matched (its own identifier or the answered one) SHALL be left out before the one-per-title rule and the limit, so it neither is listed nor takes the place of an existing event.

#### Scenario: Two rows in two calendars

- **WHEN** a batch creates "Standup" in calendar A and "Standup" in calendar B, and a third row fails because its calendar does not exist
- **THEN** the search runs once for "Standup" in A and once in B, reads no other calendar, and runs nothing for the failed row

##### Example: what is searched

| Row | Outcome | Searched |
|---|---|---|
| "Standup", calendar A | created | "Standup" in A |
| "Standup", calendar A (a second row) | created | the same pair, once |
| "Standup", calendar B | created | "Standup" in B |
| "Retro", a calendar that does not exist | failed | nothing |

---
### Requirement: A failed similar-events search is reported per title and calendar

When a similar-events search of `create_events_batch` fails, the response SHALL carry `similar_events_errors` as a list with one entry for each failed search, each an object with `title` (the row's title searched), `calendar` (the name of the calendar searched, as every other `calendar` key of the responses), `calendar_id` (its identifier, which tells two same-named calendars apart) and `error` (the sanitized error text). The name SHALL be read off the calendar object of the event the row saved or matched, the calendar the search reads; no other calendar SHALL be read for it. Rows of one title whose events are in one calendar (one identifier) SHALL be searched once, also when the calendar's name reads differently between them (renamed between the rows, or read without a name), and their entry SHALL carry the name read for the first of those rows. Two failed searches of the same title in two calendars SHALL be two entries; no failure SHALL replace another. Without a failed search the field SHALL be absent. A failed search SHALL NOT change any row's result. This replaces the object keyed by title (#592), where a title searched in two calendars kept one error: a client that read the field as an object must read it as a list (#591).

#### Scenario: The same title fails in two calendars

- **WHEN** a batch writes "Standup" in calendar A and "Standup" in calendar B, and both searches fail
- **THEN** both rows succeed, and `similar_events_errors` lists two entries, one with `title` "Standup", A's name and A's identifier, one with `title` "Standup", B's name and B's identifier; when A and B have the same name, `calendar_id` tells the two entries apart

##### Example: errors kept

| Searches | Failed | `similar_events_errors` |
|---|---|---|
| "Standup" in A, "Standup" in B (two accounts, both calendars named "Work") | both | two entries, both `calendar` "Work", two `calendar_id`s |
| "Standup" in A, "Retro" in A | "Retro" | one entry, "Retro" in A |
| "Standup" in A twice, A renamed between the rows | that search | one entry, with A's name as the first row read it |
| "Standup" in A | none | absent |

<!-- @trace
source: idd-591-dedupe-and-host-offset
updated: 2026-12-02
code:
  - CHANGELOG.md
  - Tests/CheICalMCPTests/ExclusionRetryTargetTests.swift
  - Tests/CheICalMCPTests/SimilarEventsErrorsDocsTests.swift
  - Tests/CheICalMCPTests/CreateRetryIdentityTests.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/BatchSimilarEventsHandlerTests.swift
-->
