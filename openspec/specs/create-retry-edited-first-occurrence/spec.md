# create-retry-edited-first-occurrence Specification

## Purpose

What a recurring `create_event` retry answers when the series' first occurrence was edited on its own: the series' identifier for one edited in place, a refusal for one retitled in place (#578), and a refusal for one moved off the requested start when that can be shown (#585).

## Requirements

### Requirement: Recurring retry over the series' edited first occurrence

When `create_event`, or a `create_events_batch` item, carries a recurrence rule and no exclusion check runs (no `excluded_occurrence_dates`, or an empty list), and the duplicate heuristic (title, the 30-second window around the requested start, the calendar, timed or all-day) matches an event, the `skipped` answer SHALL give as `id` (`event_id` for a batch item) the identifier of the series named before the match's `/RID=` when the target rule of the requirement "Idempotent retry and conflict detection" (capability `recurrence-excluded-dates`) takes that series: the match is its first occurrence edited in place, and the series object reads with rules, the requested title and its first slot at the requested start. Otherwise the answer SHALL keep the matched event's identifier. A request without a recurrence rule SHALL keep the matched event's identifier in every case. A series lookup that raises SHALL be read as not taking the series, so the answer is the matched event's identifier. Nothing SHALL be written. This answer does not compare the series' kind with the request's (the chosen behaviour, #591, the maintainer's decision on #588): for a timed series whose first occurrence at 00:00 was turned all-day on its own (same title), retried by an all-day recurring request at that 00:00 without exclusions, when the series object reads as a timed event the answer is `skipped` with the timed series' identifier, as the exclusion path of `recurrence-excluded-dates` checks that series; when it reads as the all-day first occurrence, its `/RID=` is read as a floating date, its UTC date taken on this Mac's day: on a Mac east of UTC that is the day before the request and the answer keeps the matched occurrence's identifier, and on a Mac at or west of UTC it is the request's day and the answer is the series' identifier there too. Which of the two EventKit returns was not measured on a device. Nothing is written in either case.

#### Scenario: Recurring retry over the first occurrence edited in place

- **GIVEN** a weekly series `S` whose first occurrence's notes were edited on its own (its identifier `S/RID=818301600`)
- **WHEN** the same recurring request is submitted again without exclusions
- **THEN** the response reports `skipped` with `id` `S`, where it reported `S/RID=818301600`, and a one-off request with the same title and start still reports `S/RID=818301600`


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

---
### Requirement: Recurring retry over a retitled first occurrence

When `create_event`, or a `create_events_batch` item, carries a recurrence rule and the duplicate heuristic matches nothing, the server SHALL read the same window again, and when an event of the same kind (timed or all-day) in it is taken by that target rule for a series with the requested title and of the request's kind (the series object timed for a timed request, all-day for an all-day one), with the requested title compared to the series object and not to the event, the call SHALL fail with an error of its own that says the series has this title and its first occurrence at this start, that the first occurrence was edited on its own and now has another title, and that this server cannot tell whether the request is a retry of that series, naming both identifiers only in the shape the edited-occurrence refusals echo, and writing nothing. Otherwise the event SHALL be created as before. The second read SHALL NOT run for a request without a recurrence rule or after the heuristic matched. A series lookup that raises SHALL be read as not taking the series.

#### Scenario: Recurring retry over a retitled first occurrence

- **GIVEN** a weekly series `S` titled `T` whose first occurrence was retitled on its own in place to `U`
- **WHEN** a recurring request titled `T` with `S`'s first start is submitted, with or without exclusions
- **THEN** the call fails with the refusal naming `S` and `S/RID=818301600`, and no series is created, where a second series was created

##### Example: retitled first occurrence

| Window event | Series object read | Request | Answer |
|---|---|---|---|
| `S/RID=818301600` titled `U`, starts at the requested start | `S`, rules, title `T`, first slot at the start | recurring, `T` | the refusal |
| the same | the same | one-off, `T` | created (the second read does not run) |
| the same | `S`, title `Other` | recurring, `T` | created |
| `S/RID=818128800` (two days earlier), moved to the requested start | `S`, title `T` | recurring, `T` | created |
| the same as the first row, all-day | timed series | recurring, timed `T` | created (the event is not of the request's kind) |
| the same as the first row, all-day | `S` timed, rules, title `T`, first slot at the start | recurring, all-day `T` | created (the series is not of the request's kind) |

---
### Requirement: Recurring retry over a first occurrence moved on its own

When `create_event`, or a `create_events_batch` item, carries a recurrence rule, the duplicate heuristic matches nothing and the retitled read of the requirement "Recurring retry over a retitled first occurrence" refuses nothing, the server SHALL compute the second slot of the request's own rule from the requested start (in the request's time zone; for an all-day request, this Mac's), and, when the rule is one the deleted-occurrence expander follows and that slot is less than four years after the start, read the 30-second window around it in the request's calendar. For each event there of the request's kind that names a series (its own identifier when it has rules and is not detached, or the part of its identifier before `/RID=`), each series read once, the call SHALL fail with an error of its own, writing nothing, when all of these hold: the series object, read without a refresh, is in the request's calendar and has rules, the requested title and the request's kind; it shows its first occurrence at another time than the requested start; and the first-slot proof of the deleted-occurrence check (never through a stand-in, never for a detached object) puts the series' first slot at the requested start. The error SHALL say the series has this title and its first occurrence at this start, that the first occurrence was moved on its own to another time, and that this server cannot tell whether the request is a retry of that series; it names the series' identifier only when it holds only the characters and length the edited-occurrence refusals echo and no `/RID=`. In every other case, including a thrown lookup failure in either read, the event SHALL be created as before. Rules are not compared: a series of another rule that meets these conditions is refused too. For an all-day request the window takes the all-day events that overlap it, including those of the day before the slot. This read SHALL NOT run for a request without a recurrence rule or after the heuristic matched. It was not measured on a device, nor in a long-lived process, where the unrefreshed series object may still carry a title changed elsewhere.

#### Scenario: Recurring retry over a first occurrence moved on its own

- **GIVEN** a weekly series `S` titled `T` whose first occurrence at `2026-12-07T10:00:00+08:00` was moved on its own to the next day
- **WHEN** the same recurring request is submitted again
- **THEN** the call fails with the refusal naming `S`, and no series is created, where a second series was created

##### Example: moved first occurrence

| Second-slot event | Series object read | First slot proven | Request | Answer |
|---|---|---|---|---|
| `S` (rules) | rules, title `T`, shown the next day | at the requested start | recurring, `T` | the refusal |
| `S/RID=` and digits (edited) | the same | the same | recurring, `T` | the refusal |
| `S` | the same | not proven (detached object, no `/RID=` read, nothing listed at its start) | recurring, `T` | created |
| `S` | title unknown, or `Other` | at the requested start | recurring, `T` | created |
| `S` | in another calendar than the request's | at the requested start | recurring, `T` | created |
| `S` | shown at the requested start | at the requested start | recurring, `T` | created |
| none | | | recurring, `T` | created |
| any | any | any | one-off, `T` | created (the read does not run) |
