## ADDED Requirements

### Requirement: An occurrence's own delete is refused where the slot check cannot decide

Where the check of whether a series holds the slot of a deleted occurrence (#285, #321) finds the slot held, the undo SHALL refuse instead of answering that the occurrence is already restored when all three of these hold, and only then (a closed list; no fourth condition is inferred from it): (1) the record is of an occurrence edited on its own (detached, or an identifier with `/RID=`); (2) the record's start is not within one second of its recorded slot; (3) every occurrence at the slot that the check matches is one of the recorded series itself, none of a series an undo of a whole-series delete recreated from it and none of a name a rename of this server gave it. The refusal SHALL write nothing, SHALL keep the entry (it is not discarded), SHALL say that the check cannot decide whether the series already holds the occurrence and why (an occurrence edited before a whole-series move keeps its original slot in its identifier), and SHALL end with the way on that asks the user whether to give the undo up and names `discard_id`. It SHALL apply to the undo of a span `this` delete of one occurrence, to the source of a split move (worded as the move's undo; the copy is not looked up and stays where it was moved to), and to an occurrence edited on its own deleted by its own identifier as an event. In a batch, the members undone before it SHALL stay undone and the entry SHALL keep only the members not yet undone, this one included. Every other shape SHALL answer as before. A store that recreates a series under the removed identifier SHALL be refused the same way (no recreation link joins a series to itself).

#### Scenario: The own delete of an occurrence edited before a whole-series move

- **WHEN** an occurrence of a daily series was edited on its own, the series was then moved 24 hours later, the occurrence was deleted through its own identifier, and that delete is undone
- **THEN** the undo writes nothing, keeps the entry and says that the check cannot decide whether the series already holds the occurrence

##### Example: #660 the own delete of a stale occurrence is refused

- **GIVEN** in-memory stores in Asia/Taipei, America/Los_Angeles and UTC, a daily and a weekly series of six moved by one period, its second occurrence edited before the move and then deleted
- **WHEN** the record is undone through `undoDeleteOccurrence`
- **THEN** it throws an error that keeps the entry and says the check cannot decide, and nothing is saved or removed; on `main` it answered already held

##### Example: #660 an edited occurrence deleted as an event in the same shape is refused

- **GIVEN** the daily shape in each of the three zones, recorded as a `.deleteEvent` that carries the occurrence's origin
- **WHEN** it is undone through `recreateDeletedEvent`
- **THEN** the same refusal, nothing written

##### Example: #660 a stale record on a later slot is refused too

- **GIVEN** the weekly shape with the third occurrence edited, its recorded slot the moved series' second slot
- **WHEN** its own delete is undone
- **THEN** the same refusal in each of the three zones

##### Example: #660 shapes outside the three conditions keep the held answer

- **GIVEN** an occurrence edited in place at its slot; a record not edited on its own; the stale shape whose holder is a series the server noted as recreated from the recorded one
- **WHEN** each delete is undone
- **THEN** each answers already held (edited or not), as on `main`

##### Example: #660 a recreation under the same identifier is refused, writing nothing

- **GIVEN** the stale shape where the store noted a recreation of the series under its own identifier
- **WHEN** the delete is undone
- **THEN** no recreation is listed for the series and the undo is refused, writing nothing

##### Example: #660 the refusal reaches the caller and the entry is kept

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape above an older entry
- **WHEN** `undo` is called, then `undo` with `discard_id` set to the top entry's id
- **THEN** the first answer is an error that names the event, says the check cannot decide and ends with the way on; the entry is still on top under the same id and nothing is saved; the second removes it, leaving the older entry

##### Example: #660 a split move's source in the same shape is refused

- **GIVEN** a `.moveByCopy` split record whose source is the stale occurrence
- **WHEN** `undo` is called
- **THEN** the error is worded as the move's undo and says the copy was not looked up; nothing is saved; the entry is kept and `discard_id` removes it

##### Example: #660 a batch member in the same shape is refused after the members before it

- **GIVEN** a batch of the stale member and a free member, the free member undone first
- **WHEN** the batch is undone, then undone again
- **THEN** the free member is saved once, the error keeps only the stale member, and the second undo is refused again without saving anything

##### Example: #660 the texts say the undo is refused where the check cannot decide

- **GIVEN** the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the release-gate rules
- **WHEN** they are read
- **THEN** each says the refusal once
