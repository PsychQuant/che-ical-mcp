# timed-occurrence-all-day Specification

## Purpose

`update_event` refuses to make one timed occurrence of a series all-day on its own (#564): measured on iCloud to be stored on other days than asked, with the cause not separated.

## Requirements

### Requirement: One timed occurrence is not made all-day on its own

`update_event` SHALL refuse, before any field of the event is assigned, a call that writes one occurrence of a series (span `this`, not span `all`; the occurrence found by `occurrence_date`, or an occurrence addressed by its own identifier: one the calendar reports as detached, or an identifier with `/RID=`, #710) when that occurrence is timed before the call and would be all-day after it (`all_day: true`, with or without `start_time` / `end_time`). The answer SHALL say that nothing was written, cite #564 and what was measured, and SHALL NOT name another route (none was measured). It SHALL NOT refuse a one-off timed event made all-day, span `all` through the first occurrence's own identifier, an occurrence that is all-day before the call, or an occurrence that stays timed.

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
