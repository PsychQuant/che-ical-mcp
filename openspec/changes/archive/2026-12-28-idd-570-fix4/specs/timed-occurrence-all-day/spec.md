## MODIFIED Requirements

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
