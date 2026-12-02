## ADDED Requirements

### Requirement: Recurring retry over a first occurrence moved on its own

When `create_event`, or a `create_events_batch` item, carries a recurrence rule, the duplicate heuristic matches nothing and the retitled read of the requirement "Recurring retry over a retitled first occurrence" refuses nothing, the server SHALL compute the second slot of the request's own rule from the requested start (in the request's time zone; for an all-day request, this Mac's), and, when the rule is one the deleted-occurrence expander follows and that slot is less than four years after the start, read the 30-second window around it in the request's calendar. For each event there of the request's kind that names a series (its own identifier when it has rules and is not detached, or the part of its identifier before `/RID=`), each series read once, the call SHALL fail with an error of its own, writing nothing, when all of these hold: the series object, read without a refresh, has rules, the requested title and the request's kind; it shows its first occurrence at another time than the requested start; and the first-slot proof of the deleted-occurrence check (never through a stand-in, never for a detached object) puts the series' first slot at the requested start. The error SHALL say the series has this title and its first occurrence at this start, that the first occurrence was moved on its own to another time, and that this server cannot tell whether the request is a retry of that series; it names the series' identifier only when it holds only the characters and length the edited-occurrence refusals echo and no `/RID=`. In every other case, including a raise in either read, the event SHALL be created as before. This read SHALL NOT run for a request without a recurrence rule or after the heuristic matched. It was not measured on a device.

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
| `S` | shown at the requested start | at the requested start | recurring, `T` | created |
| none | | | recurring, `T` | created |
| any | any | any | one-off, `T` | created (the read does not run) |
