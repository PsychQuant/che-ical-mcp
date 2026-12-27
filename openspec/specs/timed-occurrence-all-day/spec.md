# timed-occurrence-all-day Specification

## Purpose

`update_event` refuses to make one timed occurrence of a series all-day on its own (#564): measured on iCloud to be stored on other days than asked, with the cause not separated.

## Requirements

### Requirement: One timed occurrence is not made all-day on its own

`update_event` SHALL refuse, before any field of the event is assigned, a call that writes one occurrence of a series (span `this`, not span `all`; the occurrence found by `occurrence_date`, or an occurrence addressed by its own identifier) when that occurrence is timed before the call and would be all-day after it (`all_day: true`, with or without `start_time` / `end_time`). The answer SHALL say that nothing was written, cite #564 and what was measured, and SHALL NOT name another route (none was measured). It SHALL NOT refuse a one-off timed event made all-day, span `all` through the first occurrence's own identifier, an occurrence that is all-day before the call, or an occurrence that stays timed.

Measured on iCloud, host Asia/Taipei (2026-11-22): the call answered `updated` and stored 2026-12-29 to 2026-12-30 for an asked 2026-12-30. Not measured, and refused all the same: a series with no zone of its own, a host west of UTC, other sources, an occurrence already edited on its own addressed by its own identifier.

#### Scenario: The measured shape is refused

- **WHEN** `update_event` names a timed weekly series with `occurrence_date` 2026-12-28, span `this`, `all_day: true`, `start_time` and `end_time` 2026-12-30
- **THEN** it answers with the #564 refusal and the occurrence is not changed

#### Scenario: An all-day occurrence moved with all_day true is not refused

- **WHEN** the same call names an occurrence of an all-day series
- **THEN** the refusal does not apply

##### Example: shapes

| Write | Occurrence before | After the call | Refused |
|---|---|---|---|
| one occurrence (span `this`) | timed | all-day | yes |
| one occurrence (span `this`) | all-day | all-day | no |
| one occurrence (span `this`) | timed | timed | no |
| one occurrence (span `this`) | all-day | timed | no |
| one-off event | timed | all-day | no |
| span `all` through the first occurrence's own identifier | timed | all-day | no |
| span `future` from an occurrence | timed | all-day | no (other checks apply) |

---
### Requirement: An occurrence made timed has the times asked for

After `update_event` with span `this` saves an occurrence of an all-day series as a timed one, and the occurrence was not edited on its own before, the server SHALL read the occurrence again by the identifier it has after the save. When it shows another start or end than the call planned, the server SHALL write the planned start and end once more and read the written occurrence again, by the identifier it has then. An event that is read SHALL NOT be written when it has another identifier than the one asked for, or is not a timed occurrence edited on its own. A successful call SHALL answer with the occurrence it read last. When the occurrence cannot be read, what is read is another event or not a timed occurrence of its own, that write fails, or the times are still others, the call SHALL fail with a message that says the occurrence was saved, that it could not be confirmed as a timed event at the times asked for, and to look at it and set its times in the calendar app where they are wrong. The first save SHALL be recorded in the undo history in every case.

#### Scenario: Which saves are looked at again

- **WHEN** `update_event` saves an event
- **THEN** the event is read again by this requirement only when one occurrence of an all-day series, not edited on its own before, was made timed with span `this`

##### Example: which saves

| Saved | Read again |
|---|---|
| one occurrence of an all-day series, now timed, span `this` | yes |
| the same, still all-day | no |
| the same, edited on its own before | no |
| one occurrence of a timed series, still timed | no |
| the whole series, span `all` | no |
| a one-off event | no |

#### Scenario: The store shifted the occurrence

- **WHEN** the occurrence reads back at other times than planned
- **THEN** the planned times are written once and the call succeeds only when the occurrence then shows them

##### Example: what happens after the save

The call planned 10:00 to 11:00.

| Read after the save | Second write | Read after it | Result |
|---|---|---|---|
| 10:00 to 11:00 | none | not read | success |
| 18:00 to 19:00 | succeeds | 10:00 to 11:00 | success |
| 10:00 to 19:00 | succeeds | 10:00 to 11:00 | success |
| 18:00 to 19:00 | succeeds | 18:00 to 19:00 | failure |
| 18:00 to 19:00 | fails | not read | failure |
| 18:00 to 19:00 | succeeds | not found | failure |
| not found | none | not read | failure |
| the whole series | none | not read | failure |
| an occurrence that is all-day still | none | not read | failure |
| 18:00 to 19:00 | succeeds | all-day still, 10:00 to 11:00 | failure |
| an event with another identifier | none | not read | failure |
| 18:00 to 19:00 | succeeds, and the occurrence has a new identifier | 10:00 to 11:00, under the new identifier | success, and the reply has the new `occurrence_id` |

##### Example: the message of the failure

- **GIVEN** a failure of this requirement
- **THEN** the reply contains `The occurrence was saved, but it could not be confirmed that it is a timed event at the times asked for`
