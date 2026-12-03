## MODIFIED Requirements

### Requirement: An all-day event is read as the days it stands for

The date fields of `list_events`, `list_events_quick`, `search_events`, `check_conflicts`, and `delete_events_batch` dry-run rows, and `update_event` planning when both the stored and resulting event are all-day, SHALL apply the correction in the server process zone (including `TZ=`). Correction applies only when the event has no time zone of its own or its zone matches the process zone, including an equivalent alias. The two shapes are recognized at second precision. In the iCloud shape the start equals a civil day's first instant one second to three hours after midnight; a day whose first instant is 00:00:00 has no gap and its pairs are kept as returned. Its raw end is one second before a later civil day's first instant shifted forward by that gap. In the Google shape the day begins at 01:00, the raw start is at 23:00 the evening before, and shifting both raw endpoints forward by one hour places them at the first instant of the first day and the last second of the last day. The correction SHALL return the first and last instants of the inferred range at second precision and keep other pairs as returned. The local output fields still use `display_timezone`, the event's zone, or the process zone according to the tool's formatting rules. Matching and membership use the stored values. The duplicate and similar-event outputs, `occurrence_start` and undo item text also keep those values. Timed dates and inherited endpoints when converting to timed SHALL use the original pair.

#### Scenario: A one-day event on the skipped-midnight day

- **WHEN** EventKit returns a one-day all-day event on a day that starts at 01:00 as 01:00 to 00:59:59 of the next day
- **THEN** it is printed from `T01:00:00` to `T23:59:59` when displayed in the process zone, and moved with `start_time` alone it stays one day

##### Example: a one-day event on the day reads as that day

| Returned start | Returned end | Read as |
|---|---|---|
| 01:00 of D | 00:59:59 of D+1 | 01:00 to 23:59:59 of D |
| 23:00 of D-1 | 22:59:59 of D | 01:00 to 23:59:59 of D |
| 22:00 of D-1 | 22:00 of D | unchanged |

##### Example: moving that event by its start keeps one day

| Stored (as returned) | Update | Written |
|---|---|---|
| 01:00 of D to 00:59:59 of D+1 | `start_time` alone, a later day L | L, one day |

##### Example: list_events gives that day

| Event | Printed `start_date_local` | Printed `end_date_local` |
|---|---|---|
| all-day, returned 01:00 of D to 00:59:59 of D+1, displayed in the process zone | `DT01:00:00` | `DT23:59:59` |

#### Scenario: A recognized range crosses a later offset transition

- **WHEN** an iCloud-shaped pair crosses a later fall-back or a Google-shaped pair crosses a wholly skipped civil date
- **THEN** the dates are corrected using their day boundaries, and a canonical pair across the same transition is returned as stored

##### Example: Apia skips 2011-12-30

| Pair | Stored endpoints (UTC) | Read endpoints (UTC) |
|---|---|---|
| Canonical | `2010-09-26T11:00:00Z` to `2012-04-10T10:59:59Z` | unchanged |
| Google shape | `2010-09-26T10:00:00Z` to `2012-04-10T09:59:59Z` | `2010-09-26T11:00:00Z` to `2012-04-10T10:59:59Z` |

#### Scenario: A day whose first instant is seconds after midnight

- **WHEN** a zone's local mean time moves the clock from 23:59:59 to 00:00:12, so the day's first instant is 00:00:12, and EventKit returns a one-day all-day event on that day as 00:00:12 to 00:00:11 of the next day
- **THEN** it is read as 00:00:12 to 23:59:59 of that day, while the days before and after, which begin at 00:00:00, keep their pairs as returned

##### Example: America/Whitehorse 1900-08-20

| Returned start (UTC) | Returned end (UTC) | Read end (UTC) |
|---|---|---|
| `1900-08-20T09:00:12Z` | `1900-08-21T09:00:11Z` | `1900-08-21T08:59:59Z` |
| `1900-08-21T09:00:00Z` | `1900-08-22T08:59:59Z` | unchanged |
