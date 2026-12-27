# skipped-wall-time Specification

## Purpose

A date-time without an offset whose wall time the zone it is read in skips (a clock moved forward) has no instant. This capability defines how the server's flexible date parser refuses such a value: with a message that says the time does not exist in that zone, distinct from the message for a value that is not a date at all (#567).

## Requirements

### Requirement: A date-time inside a skipped interval is refused as not existing in its zone

When a date-time without an offset (`YYYY-MM-DDTHH:MM:SS`) cannot be read in the zone the parser uses for it, but the same value is a calendar date-time read in UTC, the parser SHALL refuse it with a message that names the value and the zone identifier, says that the wall time does not exist in that zone, and says to send a time outside the skipped interval or a value with an explicit offset. A value that is not a calendar date-time in UTC either SHALL keep the existing "is not a valid date" refusal. The parser SHALL NOT move such a time to another instant, and every value it accepts SHALL be read as the same instant as before this requirement.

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
### Requirement: A time alone that today's clock skips is refused as not existing

A time alone (`HH:MM` or `HH:MM:SS`, hours 0 to 23, minutes and seconds 0 to 59) is read as that time today in the zone the parser uses. What this requirement says holds for every value of two or three parts that the parser reads as such hours, minutes and seconds, also when a part is not two digits (`02:30:+0`). When the clock of that zone skips the time today, the parser SHALL refuse it with the message of a skipped date-time, which SHALL also name today's date in that zone. The parser SHALL NOT move such a time to another one. Every other time alone SHALL be read as the same instant as before this requirement.

#### Scenario: A time alone that today's clock skips

- **WHEN** a time alone is parsed on a day on which the zone's clock moves forward
- **THEN** a time inside the skipped interval is refused, naming the value, the day and the zone, and a time outside it is that time today

##### Example: a time alone around a gap

| Zone and day | Value | Result |
|---|---|---|
| `America/Los_Angeles`, a day whose clock goes from 01:59:59 to 03:00:00 | `02:30` | refused: does not exist in that zone on that day |
| the same | `03:00` | the first instant after the change |
| `America/Havana`, a day whose clock goes from 23:59:59 of the day before to 01:00:00 | `00:30` | refused in the same way |
| the same zones, the day before or after | the same times | that time on that day |
