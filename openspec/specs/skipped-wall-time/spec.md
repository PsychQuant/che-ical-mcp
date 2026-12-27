# skipped-wall-time Specification

## Purpose

A date-time without an offset whose wall time the zone it is read in skips (a clock moved forward) has no instant. This capability defines how the server's flexible date parser refuses such a value: with a message that says the time does not exist in that zone, distinct from the message for a value that is not a date at all (#567).

## Requirements

### Requirement: A date-time inside a skipped interval is refused as not existing in its zone

When a date-time without an offset (`YYYY-MM-DDTHH:MM:SS`) cannot be read in the zone the parser uses for it, but the same value is a calendar date-time read in UTC, the parser SHALL refuse it with a message that names the value and the zone identifier, says that the wall time does not exist in that zone, and says to send a time outside the skipped interval. It SHALL also say that a value with an explicit offset is read, and that it is another local time in that zone. When the skipped time is the midnight of a day that has a first instant, and the input takes a date alone for a whole day, the message SHALL say to send the date alone. A value that is not a calendar date-time in UTC either SHALL keep the existing "is not a valid date" refusal. The parser SHALL NOT move such a time to another instant, and every value it accepts SHALL be read as the same instant as before this requirement.

#### Scenario: A time inside a gap is refused with the zone named

- **WHEN** `2028-03-12T02:30:00` is parsed in `America/Los_Angeles`, where the clock goes from 01:59:59 to 03:00:00 that day
- **THEN** it is refused with a message naming `America/Los_Angeles` and saying that time does not exist there, while `2028-03-12T01:59:59` and `2028-03-12T03:00:00` parse to `09:59:59Z` and `10:00:00Z`

##### Example: refusals and readings around a gap

| Zone | Value | Result |
|---|---|---|
| a zone whose clock skips an interval on day D | a wall time inside the interval | refused: does not exist in that zone |
| the same zone | the last second before the interval, the first instant after it | the same instants as before |
| the same zone | the skipped wall time with an explicit offset | that instant |
| the same zone | `2026-02-30T10:00:00`, `D` at `T24:00:00` | refused: is not a valid date |

---
### Requirement: A date alone whose midnight is skipped is refused as a day without that midnight

Where a date alone (`YYYY-MM-DD`) is read as an instant, it is 00:00 of that day in the zone the server uses for it. When the zone skips that midnight and the day has a first instant, the server SHALL refuse the date with a message that names the date and the zone, says that the day has no 00:00 there, and gives a time of that day to send: its first one, or for `recurrence.end_date` its last one, so that the occurrence of that day stays in the series. The refusal of `update_event` for a date that an all-day endpoint cannot use SHALL be the same message. A date that is not a calendar date, or that the zone skips whole, SHALL keep the "is not a valid date" refusal. What is accepted SHALL NOT change.

#### Scenario: A date alone where an instant is needed

- **WHEN** a date alone is sent as the start of a timed event, or as a bound of a query
- **THEN** a day whose midnight the zone skips is refused with a message about that midnight, and every other date is read or refused as before

##### Example: a date alone whose midnight is skipped

| Zone and date | Result |
|---|---|
| `America/Havana`, a day whose clock goes from 23:59:59 of the day before to 01:00:00 | refused: no 00:00 in that zone; the first time of the day is 01:00:00 |
| the same date as `recurrence.end_date` | refused in the same way; the last time of the day is 23:59:59 |
| the same date where the caller takes a whole day | the first instant of the day |
| the same zone, February 30 | refused: is not a valid date |
| `Pacific/Apia`, `2011-12-30`, a day the zone skipped whole | refused: is not a valid date |
