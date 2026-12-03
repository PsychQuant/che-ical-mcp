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
