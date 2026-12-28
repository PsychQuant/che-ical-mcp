## MODIFIED Requirements

### Requirement: One occurrence of a series is told from a one-off event in one way

An event an identifier resolves to SHALL count as one occurrence of a series when the calendar reports it as detached or the identifier carries `/RID=`, whichever holds (#710). This one test SHALL decide, for an occurrence addressed by its own identifier: the refusals of `update_event` for one occurrence (another account, another calendar, a change of the recurrence, all-day on a timed one), whether the undo record of an update is that of an occurrence of a series, whether the undo record of a delete is that of an occurrence, and whether the undo of an update or a move of a one-off event finds an occurrence and writes nothing. The identifier SHALL be the one the event was found by, not the one it reads back: the caller's; for an undo the record's; and for a row of `delete_events_batch` that reaches a series through its first occurrence, because the series' own identifier finds nothing (#436), the identifier of that occurrence, which the server found. The kind of an update's undo record SHALL be decided after the save, from what the calendar reports then. The refusal of a change of the recurrence SHALL say which kind of identifier was used: for one with `/RID=`, that it is one occurrence's, with the series' identifier to use instead, also when an `occurrence_date` came with it. It does not repeat the identifier the caller gave. An event with neither SHALL be treated as before.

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
- **THEN** the six decisions of `updateEvent` are made from the test, the last one after the save, each call compared whole; the guard and the two delete records call it, the latter with the identifier the event was found by

##### Example: the delete record asks with the identifier the caller gave

- **GIVEN** an event without a rule of its own that is not reported as detached and reads back no `/RID=`
- **WHEN** the record of its delete is made for the identifier `S/RID=1000`, and for `S`
- **THEN** the first is the record of an occurrence, the second that of a whole event

##### Example: the refusal of a rule change says which kind of identifier was used

- **GIVEN** `S/RID=1000`, reported as detached and not, and `S`
- **WHEN** a rule change is refused
- **THEN** the answer is, whole, the same for the first both times: that the identifier is one occurrence's, and to call with the series `S`; for `S` it says that the rule cannot be changed on one occurrence
