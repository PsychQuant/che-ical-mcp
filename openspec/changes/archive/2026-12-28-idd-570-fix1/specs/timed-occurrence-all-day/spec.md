## MODIFIED Requirements

### Requirement: An occurrence made timed has the times asked for

After `update_event` with span `this` saves an occurrence of an all-day series as a timed one, and the occurrence was not edited on its own before, the server SHALL read the occurrence again by the identifier it has after the save. When it shows another start or end than the call planned, the server SHALL write the planned start and end once more and read the written occurrence again, by the identifier it has then. An event that is read and is not an occurrence edited on its own SHALL NOT be written. When the occurrence cannot be read, what is read is not an occurrence of its own, that write fails, or the times are still others, the call SHALL fail with a message that says the occurrence was saved and may be at other times. The first save SHALL be recorded in the undo history in every case.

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

##### Example: the message of the failure

- **GIVEN** a failure of this requirement
- **THEN** the reply contains `The occurrence was saved as a timed one, but it may be at other times than the ones asked for`
