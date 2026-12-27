## MODIFIED Requirements

### Requirement: An all-day event is read as the days it stands for

The date fields of `list_events`, `list_events_quick`, `search_events`, `check_conflicts`, and `delete_events_batch` dry-run rows, and `update_event` planning when both the stored and resulting event are all-day, SHALL apply the correction in the server process zone (including `TZ=`). Correction applies only when the event has no time zone of its own or its zone matches the process zone, including an equivalent alias. The two shapes are recognized at second precision. In the iCloud shape the start equals a civil day's first instant one second to three hours after midnight. Its raw end is one second before a later civil day's first instant shifted forward by that gap. In the Google shape the day begins at 01:00, the raw start is at 23:00 the evening before, and shifting both raw endpoints forward by one hour places them at the first instant of the first day and the last second of the last day. The correction SHALL return the first and last instants of the inferred range at second precision and keep other pairs as returned. The local output fields still use `display_timezone`, the event's zone, or the process zone according to the tool's formatting rules. Matching and membership use the stored values. The duplicate and similar-event outputs, `occurrence_start` and undo item text also keep those values. The correction SHALL NOT apply to timed dates. When `update_event` makes an all-day event timed with `all_day: false` and neither `start_time` nor `end_time`, the event SHALL run from the first instant of its first day to the last second of its last day in the process zone, unless it has a zone of its own that is not the process zone's. One occurrence of a series is not covered (#570). A recurrence rule in the same call SHALL be checked against that first day. An all-day event stored without length SHALL be refused with that call, as before (#364).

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
- **THEN** it is read as 00:00:12 to 23:59:59 of that day, while a pair that starts at 00:00:00 of the day after is returned as stored

##### Example: America/Whitehorse 1900-08-20

| Returned start (UTC) | Returned end (UTC) | Read end (UTC) |
|---|---|---|
| `1900-08-20T09:00:12Z` | `1900-08-21T09:00:11Z` | `1900-08-21T08:59:59Z` |
| `1900-08-21T09:00:00Z` | `1900-08-22T08:59:59Z` | unchanged |

#### Scenario: All-day to timed without times

- **WHEN** an all-day event is made timed with `all_day: false` alone
- **THEN** it runs over its whole days, also when a day is short or its midnight is skipped

##### Example: the days as a timed range

| All-day event | Process zone | Times after the store's own conversion | Timed range |
|---|---|---|---|
| 2027-03-14 (23 hours) | America/Los_Angeles | 03-14 00:00:00 to 03-14 23:59:59 | the same, nothing written |
| 2027-03-14 (23 hours) | America/Los_Angeles | 03-14 00:00:00 to 03-14 22:59:59 | 03-14 00:00:00 to 03-14 23:59:59 |
| 2028-03-12 | America/Havana | 03-12 01:00:00 to 03-13 00:59:59 | 03-12 01:00:00 to 03-12 23:59:59 |
| 2027-03-13 and 2027-03-14 | America/Los_Angeles | 03-13 00:00:00 to 03-14 23:59:59 | the same, nothing written |
| 2027-03-14, with the zone Asia/Tokyo | America/Los_Angeles | 03-13 08:00:00 to 03-14 07:59:59 | the same, nothing written |
