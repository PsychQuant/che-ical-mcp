## MODIFIED Requirements

### Requirement: The occurrence slot check follows a series this server renamed

When one of the writes that move undo records under the requirement "Records follow an identifier this server's calendar change gave" gives a series a new identifier (an in-place move of `move_events_batch`, the undo of that move, and `update_event` under the five conditions of that requirement; the undo of an `update_event`, with or without `keep_later_edits`, also calls the note, but runs on one-off events only and so notes nothing), the server SHALL note, in this process and under the same condition under which it moves the records, a rename from the old event identifier to the event identifier and external identifier after the save, each without a `/RID=` part, with the calendar the series is in after the save. It SHALL note a rename only for a series (an event with rules, detached, or whose new identifier carries `/RID=`), only for an identifier it counts as changed (not empty, not equal, not the same series read through an occurrence of itself), and only once for the same rename; it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there); it SHALL NOT change any undo record for this.

The check of whether a series holds the slot of a deleted occurrence (#285, #321) SHALL compare the holders first with the names `main` compares (the recorded series and the series an undo of a whole-series delete recreated from it, found as `main` finds them), unchanged, and then with the names the noted renames give: from the recorded series' own event identifier, the server SHALL move on only by event identifier, along a rename from that identifier and along a recreation link whose recorded event identifier is that identifier, never by external identifier (so a series `main` reaches only through a shared external identifier does not start or join this walk); it SHALL return only names reached through at least one rename: every rename met, also one back to an event identifier already walked, with its own external identifier and calendar, and a series recreated after a rename, by its event identifier. A renamed name SHALL tie a holder to the series by its event identifier in any calendar, and by its external identifier only when the holders are listed in the calendar the rename was noted in and, at the check, as the store this server holds reads it (the read of the recorded calendar just before the check asks for a refresh only when a call of this server marked the store stale since a refresh was last asked for, as a write does and as some failed writes and some reads do, the mark being cleared when the refresh is asked for and not when it finishes; when that read missed the calendar, it marks the store stale and reads again, and that read asks for a refresh; the refresh runs in the background, so a change another app made may not be seen yet), the renamed series' event identifier is found in that calendar and reads back with that external identifier without its `/RID=` part (not found, another external identifier, or a failed lookup, counts as not there); a series recreated from a renamed one ties a holder by its event identifier only. The check SHALL never compare fewer names than `main` compares, so a slot `main` reads as held is held.

Not covered: `update_event` with span `future` from a series' first occurrence and `calendar_name`, which within a Google account moved the whole series under a new identifier (#551), and a whole-series calendar change made through the stand-in of a series whose first occurrence was deleted: neither moves a record nor notes a rename; a series moved to another calendar and left there, since this check lists holders in the occurrence's recorded calendar only (the occurrence is written; when the series is found in another calendar and holds the slot there, the answer says so, by the requirement "The undo of an occurrence delete says when its series holds the slot in another calendar", #653); a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only; and a series in the occurrence's calendar A under an external identifier no rename noted in A, where the occurrence holding the slot can be told only by that external identifier: one back from calendar B under the external identifier a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same), since that identifier counts only in B, or one whose external identifier alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of the writes above notes a rename in A, which is covered while that rename is still kept, not dropped at the cap, the walk from the record's own event identifier reaches it, and, at the check, the renamed series is found in A and reads back with that external identifier; through another app it notes nothing). In these the check and what is written are `main`'s; the answer is `main`'s too, except for the sentence of #653 named above. Redo is out of scope: every event record's redo writes nothing (`redoInstruction`), so no redo gives a series a new identifier.

#### Scenario: A recreated series renamed by a move holds the slot

- **WHEN** one occurrence of a series was deleted, the series was then deleted whole and its undo recreated it from its rules with that slot, a move gave the recreated series new identifiers, and the occurrence delete is undone
- **THEN** the undo writes nothing and says the occurrence is already restored by its series, as it does when no rename happened

##### Example: A recreated series renamed by a move holds the slot

- **GIVEN** an in-memory store where the series `S` was recreated as `E1` and then renamed `G7` (external `X-G7`)
- **WHEN** the delete of its occurrence at the second slot is undone
- **THEN** the outcome is already held and only the series was saved; without the noted rename (`main`), a one-off is written and the slot has two events

##### Example: A rename is noted as a name of the same series

- **GIVEN** `S` recreated as `E1`, then renamed `G7` in calendar `A`, then `G9` in calendar `B`
- **WHEN** the names of `S` are listed
- **THEN** the renamed names are `G7` (A) and `G9` (B) in that order, each with its external identifier, and the names `main` compares are still `E1` alone

##### Example: A rename that keeps the UID still leads to the next one

- **GIVEN** `S` recreated as `E1`/`X1`, renamed `G7`/`X1`, then `G9`/`X9`
- **WHEN** a holder `G9` is at the slot
- **THEN** the slot is held; on `main` it is not

##### Example: A rename never hides a name main reaches

- **GIVEN** a rename `S` → `G7`/`U2`, then the recreations `S` → `E1`/`U1` → `E2`/`U2`
- **WHEN** a holder known as `E2` alone is at the slot
- **THEN** the slot is held, as on `main`

##### Example: No name is noted for an unchanged identifier

- **GIVEN** a rename with no new identifier, an empty one, the same one, the series read through an occurrence of itself (either way), or no old identifier
- **WHEN** it is noted
- **THEN** no rename is in the table

##### Example: A rename noted again keeps its first place

- **GIVEN** the renames `A` and `B` noted in that order, then `A` noted again, then distinct renames up to the cap of 512
- **WHEN** one more distinct rename is noted
- **THEN** `A` is the one dropped and `B` is then the first kept

##### Example: A renamed name does not reach an unrelated series through a shared UID

- **GIVEN** the rename `S` → `G7` (B), the recreation `G7` → `E1`/`V`, and an unrelated recreation `T`/`V` → `T2`
- **WHEN** a `T2` occurrence is at the slot in the occurrence's calendar and the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A rename back to a known event identifier keeps its new UID

- **GIVEN** `S` recreated as `E1`/`X1`, renamed `G7` (B), then back to `E1`/`X9` in the occurrence's calendar, where `E1` is
- **WHEN** an occurrence known there by `X9` with a `/RID=` part alone is at the slot
- **THEN** the slot is held; on `main` it is not

#### Scenario: A renamed UID ties occurrences only in its calendar

- **WHEN** a rename was noted in calendar `B` with the external identifier `U`, and the occurrence is restored into calendar `A`, where an unrelated series with the external identifier `U` has an occurrence at the slot
- **THEN** the occurrence is written, as on `main`; in `B`, while the renamed series is there, an occurrence whose external identifier is `U` with a `/RID=` part holds the slot

##### Example: A renamed UID stops counting once the series left the calendar

- **GIVEN** the rename `S` → `G9`/`U` noted in the occurrence's calendar, after which `G9` moved to another calendar, and an unrelated series with the external identifier `U` in the occurrence's calendar at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A series in another calendar sharing the UID does not hold the slot

- **GIVEN** the rename `S` → `G7`/`U` noted in calendar `B`
- **WHEN** the holder `T`/`U` is listed in calendar `A`, and the holder `Z`/`U/RID=1` in calendar `B`
- **THEN** the first does not hold the slot and the second does; the holder `G7` holds it in either calendar

##### Example: An occurrence known by its external identifier only holds the slot in the renamed calendar

- **GIVEN** a holder at the slot with an unrelated identifier and the external identifier `X-G7/RID=…`, listed in calendar `A`
- **WHEN** the check runs before and after the rename `E1` → `G7` is noted in `A`
- **THEN** it is not held before and held after; at another slot it is not held

##### Example: A renamed UID stops counting once the series reads back with another UID

- **GIVEN** the rename `S` → `E1`/`U` noted in the occurrence's calendar, after which `E1` reads back there as `E1`/`V`, and an unrelated series with the external identifier `U` in that calendar at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A series main reaches only by UID does not start the rename walk

- **GIVEN** a record of `S`/`U`, an unrelated recreation `T`/`U` → `T2`/`V`, and the rename `T2` → `T3`/`W` into the occurrence's calendar, where a `T3` occurrence is at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

#### Scenario: The renaming writes note the rename before they move the records

- **WHEN** one of the five writes moves the undo records to a new identifier
- **THEN** it notes the rename first, under the condition under which it moves the records, on the table the production store reads

##### Example: The renaming writes note the name before they move the records

- **GIVEN** the source of `updateEvent`, `moveEvent`, the `.updateEvent` and `.moveEvent` undo arms and the `keep_later_edits` event arm
- **WHEN** it is read
- **THEN** each calls `noteSeriesRename` right before `CalendarUndoManager.shared.replaceEventIdentifier`, inside the same condition (the in-place move and its undo with a condition the helper repeats through `identifierChanged`), and no other place calls it

##### Example: The check compares main's names first and scopes a renamed UID to its calendar

- **GIVEN** the source of `seriesHoldsSlot` and of the production store
- **WHEN** it is read
- **THEN** the check compares `store.recreations(of:)` followed by `store.renamedAliases(of:in:)`, and the production store maps each renamed name through `idsForCheck(listedIn:)` with the listing calendar's identifier

### Requirement: The undo of an occurrence delete says when its series holds the slot in another calendar

When the check of whether a series holds the slot of a deleted occurrence finds the slot free in the occurrence's recorded calendar, the server SHALL look, before it writes the occurrence, for the calendars the series is in now, found by the event identifiers it has had in this process: the recorded one, those of the series undos recreated from it and those this server's renames gave it, followed from one to the next by event identifier only (a series that another app moved under an identifier this server does not know is not found, and an event under one of those identifiers that reports no recurrence rules, a one-off event or an occurrence edited on its own, does not count as the series). When it is in another calendar and an occurrence at the recorded slot there is one of its own, by one of those event identifiers or by the external identifier the series has in that calendar (another series of that calendar with the same external identifier is not told apart, as in the check of #537), the server SHALL write the occurrence in its recorded calendar as it does without this requirement, and the answer SHALL add that the recurring event is in another calendar now and holds this occurrence's original time there (the time the series' rule gave it, which is not the time an occurrence moved on its own is written back at), so the occurrence may be in both calendars and the user should check both. The answer SHALL NOT advise to delete one: the occurrence at that slot can be another one, where the slot did not follow a move of the whole series. The answer of a batch SHALL give the number of such occurrences and say that both calendars are to be checked for each. A series that is only tied by the external identifier is not looked for in another calendar, since an unrelated series there can have the same one. No other calendar is listed when the series is in none.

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
