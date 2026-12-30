## ADDED Requirements

### Requirement: One occurrence of a series is told from a one-off event in one way

An event an identifier resolves to SHALL count as one occurrence of a series when the calendar reports it as detached or the identifier carries `/RID=`, whichever holds (#710). This one test SHALL decide, for an occurrence addressed by its own identifier: the refusals of `update_event` for one occurrence (another account, another calendar, a change of the recurrence, all-day on a timed one), whether the undo record of an update is that of an occurrence of a series, whether the undo record of a delete is that of an occurrence, and whether the undo of an update or a move of a one-off event finds an occurrence and writes nothing. An event with neither SHALL be treated as before.

#### Scenario: An occurrence with a recurrence part that is not reported as detached

- **WHEN** `update_event` or `delete_event` is called with the identifier of an occurrence that carries `/RID=`, has no rule of its own and is not reported as detached
- **THEN** it is handled as one occurrence of its series, not as a one-off event

##### Example: an identifier with a recurrence part that is not reported as detached

- **GIVEN** the identifiers `S/RID=1000` and `S`, each reported as detached and not
- **WHEN** the test is asked, and its answer is given to the all-day refusal, to the kind of the update's undo record and to the kind of the delete's
- **THEN** all four take `S/RID=1000` as an occurrence both times, and `S` only when it is reported as detached

##### Example: every place that asks uses the one test

- **GIVEN** the source of `updateEvent`, of the undo guard and of the delete records
- **WHEN** it is read
- **THEN** the six decisions of `updateEvent` take one value made from the test, and the guard and the two delete records call it
