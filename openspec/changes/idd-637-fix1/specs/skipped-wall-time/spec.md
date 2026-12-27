## MODIFIED Requirements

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
