## MODIFIED Requirements

### Requirement: Recurring retry over the series' edited first occurrence

When `create_event`, or a `create_events_batch` item, carries a recurrence rule and no exclusion check runs (no `excluded_occurrence_dates`, or an empty list), and the duplicate heuristic (title, the 30-second window around the requested start, the calendar, timed or all-day) matches an event, the `skipped` answer SHALL give as `id` (`event_id` for a batch item) the identifier of the series named before the match's `/RID=` when the target rule of the requirement "Idempotent retry and conflict detection" (capability `recurrence-excluded-dates`) takes that series: the match is its first occurrence edited in place, and the series object reads with rules, the requested title and its first slot at the requested start. Otherwise the answer SHALL keep the matched event's identifier. A request without a recurrence rule SHALL keep the matched event's identifier in every case. A series lookup that raises SHALL be read as not taking the series, so the answer is the matched event's identifier. Nothing SHALL be written. This answer does not compare the series' kind with the request's (the chosen behaviour, #591, the maintainer's decision on #588): for a timed series whose first occurrence at 00:00 was turned all-day on its own (same title), retried by an all-day recurring request at that 00:00 without exclusions, when the series object reads as a timed event the answer is `skipped` with the timed series' identifier, as the exclusion path of `recurrence-excluded-dates` checks that series; when it reads as the all-day first occurrence, its `/RID=` is read as a floating date, its UTC date taken on this Mac's day: on a Mac east of UTC that is the day before the request and the answer keeps the matched occurrence's identifier, and on a Mac at or west of UTC it is the request's day and the answer is the series' identifier there too. Which of the two EventKit returns was not measured on a device. Nothing is written in either case.

#### Scenario: Recurring retry over the first occurrence edited in place

- **GIVEN** a weekly series `S` whose first occurrence's notes were edited on its own (its identifier `S/RID=818301600`)
- **WHEN** the same recurring request is submitted again without exclusions
- **THEN** the response reports `skipped` with `id` `S`, where it reported `S/RID=818301600`, and a one-off request with the same title and start still reports `S/RID=818301600`



---
