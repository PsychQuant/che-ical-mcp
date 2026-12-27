## MODIFIED Requirements

### Requirement: Reminder records follow the identifier a list change gave

When a save of `update_reminder`, or of the undo of an `update_reminder` with or without `keep_later_edits`, leaves the reminder under an identifier that is not empty and differs from the one the call or the undone record named, which is not empty either, the server SHALL move every undo and redo record that names the reminder by the old identifier to the new one. `update_reminder` SHALL do so and add its own record in one step of the history, also when the saved reminder cannot be read back; an identifier that reads empty SHALL NOT be given as a new one in that error, nor in the same error of `complete_reminder`; one that is not empty and differs from the identifier passed SHALL be given there, whatever was passed. This is for calls that do not overlap: a second `update_reminder` of the same reminder that starts before the first has answered can leave an entry under an older identifier, and an undo of that entry then answers that the reminder was not found and keeps the entry. Records that name another reminder, records of events, and delete records SHALL keep their identifiers. When the identifier did not change, no record SHALL be rewritten.

The undo SHALL then end its sentence with the new identifier in the form ` (new ID: <id>)`, before any note that the saved reminder could not be read back. When the identifier did not change the answer SHALL be the text it was before this requirement.

#### Scenario: A reminder moved to a list in another account

- **WHEN** `create_reminder`, an `update_reminder` that gives the reminder a new identifier, and two `undo` calls ran
- **THEN** the first undo restores the list, and the second finds the reminder and removes it

##### Example: the records after a move and after its undo

- **GIVEN** a history with a create record of the reminder `other` and, above it, one of the reminder `A`
- **WHEN** the history is given the record of an update that changed `A` to `B`, that record is undone, and the history is given the change of its undo from `B` to `C`
- **THEN** the next record the history hands out names `C`, and the one below it still names `other`

#### Scenario: The undo of a list change gives the new identifier

- **WHEN** the undo of an `update_reminder` saves the reminder under another identifier
- **THEN** its answer ends with that identifier

##### Example: the text both undos return

The text is made by one function for each undo; that the undo returns it, after the save, is pinned in source and was measured.

| Undo | New identifier | Answer |
|---|---|---|
| plain | none | `Undone: restored reminder 'Rent' to previous state` |
| plain | `NEW-1` | `Undone: restored reminder 'Rent' to previous state (new ID: NEW-1)` |
| `keep_later_edits`, restored `list`, kept `title` | `NEW-1` | `Undone: restored reminder 'Rent' in list; kept the later edits to title (new ID: NEW-1)` |

#### Scenario: A reminder update that keeps the identifier

- **WHEN** the save leaves the reminder under the same identifier, or the identifier reads empty
- **THEN** no record is rewritten and no new identifier is given

##### Example: the same and an empty identifier

| Old | After the save | Records name |
|---|---|---|
| `A` | `A` | `A` |
| `A` | (empty) | `A` |
| (empty) | `B` | `A` |
