## MODIFIED Requirements

### Requirement: The undo of an occurrence delete says when its series holds the slot in another calendar

When the check of whether a series holds the slot of a deleted occurrence finds the slot free in the occurrence's recorded calendar, the server SHALL look, before it writes the occurrence, for the calendars the series is in now, found by the event identifiers it has had in this process: the recorded one, those of the series undos recreated from it and those this server's renames gave it, followed from one to the next by event identifier only (a series that another app moved under an identifier this server does not know is not found). When it is in another calendar and an occurrence at the recorded slot there is one of its own, by one of those event identifiers or by the external identifier the series has in that calendar, the server SHALL write the occurrence in its recorded calendar as it does without this requirement, and the answer SHALL add that the recurring event is in another calendar now and holds this occurrence's original time there (the time the series' rule gave it, which is not the time an occurrence moved on its own is written back at), so the occurrence may be in both calendars and the user should check both. The answer SHALL NOT advise to delete one: the occurrence at that slot can be another one, where the slot did not follow a move of the whole series. The answer of a batch SHALL give the number of such occurrences. A series that is only tied by the external identifier is not looked for in another calendar, since an unrelated series there can have the same one. No other calendar is listed when the series is in none.

This holds for the undo of the delete of one occurrence, of an occurrence deleted by its own identifier beside its series, and of a move that split an occurrence out.

#### Scenario: A series moved to another calendar holds the slot there

- **WHEN** one occurrence of a series was deleted, the series was then deleted whole and its undo recreated it with that slot, the series was moved to another calendar and left there, and the occurrence delete is undone
- **THEN** the occurrence is written in its recorded calendar and the answer says that the series holds the occurrence's original time in another calendar

##### Example: where the series is when the occurrence delete is undone

| Where the series is | Written | The answer names the other calendar's occurrence |
|---|---|---|
| in the recorded calendar, with the slot | nothing | no: already restored by its series |
| in another calendar, with the slot | the occurrence | yes |
| in another calendar under a new identifier this server gave it, with the slot | the occurrence | yes |
| in another calendar, without the slot | the occurrence | no |
| another series there, with the same external identifier only | the occurrence | no |
