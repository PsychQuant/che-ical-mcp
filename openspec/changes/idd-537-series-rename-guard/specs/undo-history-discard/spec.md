## ADDED Requirements

### Requirement: The occurrence slot check follows a series this server renamed

When one of the writes that move undo records under the requirement "Records follow an identifier this server's calendar change gave" gives an event a new identifier (an in-place move of `move_events_batch`, the undo of that move, `update_event` under the five conditions of that requirement, and the undo of an `update_event` on a one-off event with or without `keep_later_edits`), the server SHALL note, in this process and under the same condition under which it moves the records, the old identifier and the event's identifier and external identifier after the save, each without a `/RID=` part, as names of the same series. The check of whether a series holds the slot of a deleted occurrence (#285, #321) SHALL count an occurrence of the series under any name so noted, through any chain of such names and of series an undo of a whole-series delete recreated. The server SHALL NOT note a name for an identifier it does not count as changed (empty, equal, or the same series read through an occurrence of itself), and SHALL NOT change any undo record for this. The undo of a delete notes no name under this requirement.

#### Scenario: A recreated series renamed by a move holds the slot

- **WHEN** one occurrence of a series was deleted, the series was then deleted whole and its undo recreated it from its rules with that slot, a move gave the recreated series new identifiers, and the occurrence delete is undone
- **THEN** the undo writes nothing and says the occurrence is already restored by its series, as it does when no rename happened

##### Example: A recreated series renamed by a move holds the slot

- **GIVEN** an in-memory store where the series `S` was recreated as `E1` and then renamed `G7` (external `X-G7`)
- **WHEN** the delete of its occurrence at the second slot is undone
- **THEN** the outcome is already held and only the series was saved; without the noted name (`main`), a one-off is written and the slot has two events

##### Example: An occurrence known by its external identifier only holds the slot

- **GIVEN** a holder at the slot with an unrelated identifier and the external identifier `X-G7/RID=…`
- **WHEN** the check runs before and after the rename `E1` → `G7` is noted
- **THEN** it is not held before and held after; at another slot it is not held

##### Example: A rename is noted as a name of the same series

- **GIVEN** `S` recreated as `E1`, then renamed `G7`, then `G9`
- **WHEN** the names of `S` are listed
- **THEN** they are `E1`, `G7`, `G9` in that order, each with its external identifier

##### Example: No name is noted for an unchanged identifier

- **GIVEN** a rename with no new identifier, an empty one, the same one, the series read through an occurrence of itself (either way), or no old identifier
- **WHEN** it is noted
- **THEN** no name is added

#### Scenario: The renaming writes note the name before they move the records

- **WHEN** one of the five writes moves the undo records to a new identifier
- **THEN** it notes the rename first, under the condition under which it moves the records, on the table the production store reads

##### Example: The renaming writes note the name before they move the records

- **GIVEN** the source of `updateEvent`, `moveEvent`, the `.updateEvent` and `.moveEvent` undo arms and the `keep_later_edits` event arm
- **WHEN** it is read
- **THEN** each calls `noteSeriesRename` right before `CalendarUndoManager.shared.replaceEventIdentifier`, inside the same condition (the in-place move and its undo with a condition the helper repeats through `identifierChanged`), and no other place calls it
