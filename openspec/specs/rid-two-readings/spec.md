# rid-two-readings Specification

## Purpose

How a timed occurrence's `/RID=` digits are read where the reader cannot tell whether they are an instant or its slot's wall-clock time written as UTC, and how the readers of them refuse where the readings could disagree (#557, #569).

## Requirements

### Requirement: The two readings of a timed occurrence's recurrence ID

The `/RID=` digits of a timed occurrence edited on its own SHALL be read two ways where a reader cannot tell which applies: as an instant (seconds since 2001-01-01 UTC), and as wall-clock time, the digits' civil time in UTC taken in this Mac's zone (`UndoPostState.wallClockReading`). The two SHALL be one reading for an all-day occurrence and where they are the same instant. A wall-clock time the zone skips SHALL still give a value. The digits are an instant when the occurrence was first edited while its series had a time zone, and the wall-clock reading when it had none (#539, iCloud); one series can hold both, so no reader SHALL choose one by the series' current time zone.

#### Scenario: Two readings on a host east of UTC

- **WHEN** the digits are 2026-12-28 20:00 UTC and the host is Asia/Taipei
- **THEN** the readings are 2026-12-29 04:00 and 2026-12-28 20:00 Taipei time

##### Example: the wall-clock reading of the digits

| Digits (UTC) | Zone | Wall-clock reading |
|---|---|---|
| 2026-12-28 20:00 | Asia/Taipei | 2026-12-28 20:00 Taipei |
| 2026-12-28 20:00 | America/Los_Angeles | 2026-12-28 20:00 Los Angeles |
| 2026-12-28 20:00 | UTC | none (one reading) |
| 2027-01-11 00:00, all-day | Asia/Taipei | none (the all-day date reading) |

---
### Requirement: Readers of a recurrence ID refuse where the readings could disagree

The create-undo check, the `days_of_week` and `days_of_month` check through an occurrence's own identifier, and the #509 rule-end check SHALL accept nothing they refused before this change: the day check and the rule-end check SHALL accept only what they accept on both readings, and the create-undo check SHALL add the series' time of day to the instant comparison. The create-undo check of a series SHALL count a timed occurrence edited on its own whose slot came from `/RID=` digits as moved unless it also starts at the series' time of day in the series' zone (this Mac's when it has none). The day check SHALL be made on both readings' days for a timed occurrence with no time zone of its own, and refuse when either fails. The rule-end check SHALL place both readings of each listed occurrence edited on its own that is timed and has no time zone of its own or belongs to a series with none, and refuse when either is moved past the end.

#### Scenario: An occurrence moved by the host's offset

- **WHEN** an occurrence of a weekly series at 09:00 Asia/Taipei carries wall-clock digits 09:00 UTC and was moved by +8 hours to 17:00 Taipei, the instant of those digits
- **THEN** the create-undo check counts it as moved and the create-undo is refused with `modified_occurrences`

##### Example: an occurrence moved by the host's offset is counted

| Series zone | Digits | Start | Counted |
|---|---|---|---|
| Asia/Taipei | wall clock (09:00Z) | 17:00 Taipei | yes (before #557: no) |
| none, host Asia/Taipei | wall clock (09:00Z) | 17:00 Taipei | yes (before #557: no) |

##### Example: an occurrence at its slot with instant digits

| Series zone | Digits | Start | Counted |
|---|---|---|---|
| Asia/Taipei | instant (01:00Z) | 09:00 Taipei | no |
| America/Los_Angeles, series start in winter | instant | 09:00 Los Angeles in summer | no |

##### Example: both days of an occurrence with no zone

| Occurrence | Host | Days checked |
|---|---|---|
| timed, no zone, digits 2026-12-28 20:00Z | Asia/Taipei | Tuesday 2026-12-29 (instant), Monday 2026-12-28 (wall clock) |
| timed, zone Asia/Taipei | Asia/Taipei | the instant reading's day only |
| timed, no zone | UTC | one day |

##### Example: a reading moved past the rule end refuses

| Shape (host America/Los_Angeles, no zone) | Main | Now |
|---|---|---|
| last occurrence 18:00 wall clock (digits 18:00Z), rule end 18:30, series moved to 19:00 | passes (instant 10:00 + 1 h) | refused (wall clock 18:00 + 1 h) |
