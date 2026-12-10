## MODIFIED Requirements

### Requirement: An occurrence's own delete is refused where the slot check cannot decide

Where the check of whether a series holds the slot of a deleted occurrence (#285, #321) finds the slot held, the undo SHALL refuse instead of answering that the occurrence is already restored when all three of these hold, and only then (a closed list; no fourth condition is inferred from it): (1) the record is of an occurrence edited on its own (detached, or an identifier with `/RID=`); (2) the record's start is not within one second of its recorded slot and is a whole number of days from it at the same wall-clock time, read in the record's time zone (the host's for a record without one); (3) no plain occurrence (one whose identifiers carry no `/RID=`) of the recorded series, of a series an undo of a whole-series delete recreated from it, or of a name a rename of this server gave it starts within one second of the record's start. The holder at the recorded slot SHALL NOT decide the answer by its name: a series recreated or renamed from the recorded one is the same series for this check. The refusal SHALL write nothing, SHALL keep the entry (it is not discarded), SHALL name the record's start and its recorded slot, both in the record's zone, each in its own place, SHALL say that the check cannot decide whether the occurrence is back and why (an occurrence edited before a whole-series move keeps its original slot in its identifier; an occurrence moved by whole days on its own reads the same), SHALL say that no occurrence that follows the series' rule starts at that start and SHALL NOT say that no occurrence of the series starts there (condition 3 rules out only plain occurrences), SHALL say to look at the calendar at that start before creating anything and that an occurrence edited on its own found there is a different occurrence, SHALL say that if the occurrence had been moved on its own (not with the whole series) the occurrence at the recorded slot is its rule slot come back and nothing should be created again, and SHALL end with the way on that asks the user whether to give the undo up and names `discard_id`. It SHALL apply to the undo of a span `this` delete of one occurrence, to the source of a split move (worded as the move's undo; it SHALL say the copy was not looked up and that, if the copy is still in the calendar it was moved to, it is the only version with the occurrence's edit), and to an occurrence edited on its own deleted by its own identifier as an event. In a batch, the members undone before it SHALL stay undone, the entry SHALL keep the members not yet undone, this one included, and the batch text SHALL say that this member failed before anything of it was written. Every other shape SHALL answer as before. The stated limits, a closed list of shapes answered as before though the recorded slot may be stale (the maintainer's decision 2026-12-10; #679), SHALL be listed wherever the limits are listed (the CHANGELOG, this requirement and `StaleSlotCheck`'s documentation): (a) a record whose start is on its recorded slot again (moved back on its own by whole periods, then the series moved), where condition 2 is false; (b) an occurrence moved within its day on its own whose whole series was then moved by one period: if it follows the move, its recorded slot is another slot of the moved series and its start is off that slot's day grid, so condition 2 is false and the held answer stands, the entry used up and the edit lost; this rests on an occurrence with an edited time following a whole-series move, which is unmeasured (only a retitled one was measured, #560); (c) a record whose start a plain occurrence holds that is not the deleted one, where condition 3 is false; (d) a store that moved such an occurrence by a fixed number of seconds across a daylight-saving change (unmeasured), where condition 2 is false. A sentence that says the identifier of an occurrence moved within its day is its true slot SHALL say that it is so unless the whole series was moved after that edit.

#### Scenario: The own delete of an occurrence edited before a whole-series move

- **WHEN** an occurrence of a daily series was edited on its own, the series was then moved 24 hours later, the occurrence was deleted through its own identifier, and that delete is undone, with or without a whole-series delete and its undo in between
- **THEN** the undo writes nothing, keeps the entry and says that the check cannot decide whether the occurrence is back

##### Example: #660 the own delete of a stale occurrence is refused

- **GIVEN** in-memory stores in Asia/Taipei, America/Los_Angeles and UTC, a daily and a weekly series of six moved by one period, its second occurrence edited before the move and then deleted, the record in the store's zone
- **WHEN** the record is undone through `undoDeleteOccurrence`
- **THEN** it throws an error that keeps the entry and says the check cannot decide, and nothing is saved or removed

##### Example: #660 an edited occurrence deleted as an event in the same shape is refused

- **GIVEN** the daily shape in each of the three zones, recorded as a `.deleteEvent` that carries the occurrence's origin
- **WHEN** it is undone through `recreateDeletedEvent`
- **THEN** the same refusal, nothing written

##### Example: #660 a stale record on a later slot is refused too

- **GIVEN** the weekly shape with the third occurrence edited, its recorded slot the moved series' second slot
- **WHEN** its own delete is undone
- **THEN** the same refusal in each of the three zones

##### Example: #660 a recreated series at the stale slot does not show the occurrence back

- **GIVEN** in each of the three zones the stale daily shape, then the whole-series delete of the moved series whose exceptions keep every slot but the deleted one, undone (the series recreated under a new identifier, the deleted slot still empty)
- **WHEN** the occurrence's own delete is undone, through `undoDeleteOccurrence` and as an event record through `recreateDeletedEvent`
- **THEN** both are refused, nothing written

##### Example: #660 a renamed series at the stale slot does not show the occurrence back

- **GIVEN** in each of the three zones the moved series under a name a rename gave it (`S` → `G7`), the deleted occurrence's start empty
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written; after a plain occurrence under that name is added at the start, the answer is the edited occurrence's held answer

##### Example: #660 an occurrence of the series at the deleted one's start keeps the held answer

- **GIVEN** in each of the three zones the moved series recreated from its rules alone, so a plain occurrence starts at the deleted occurrence's start
- **WHEN** its own delete is undone
- **THEN** the answer is the edited occurrence's held answer

##### Example: #660 an occurrence moved within its day keeps the held answer

- **GIVEN** in each of the three zones an occurrence edited on its own and moved two hours later, deleted by its own identifier, a plain occurrence of its series at its recorded slot
- **WHEN** its own delete is undone
- **THEN** the answer is the edited occurrence's held answer

##### Example: #660 an occurrence moved by whole days cannot be told from a stale slot

- **GIVEN** an occurrence edited on its own and moved two days later, deleted by its own identifier, a plain occurrence of its series at its recorded slot and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 shapes outside the three conditions keep the held answer

- **GIVEN** in each of the three zones an occurrence edited in place at its slot, and a record not edited on its own, each slot held by a plain occurrence of the recorded series
- **WHEN** each delete is undone
- **THEN** the edited one answers the edited held answer and the other the held answer

##### Example: #660 a recreation under the same identifier is told by the start

- **GIVEN** the stale shape where the store noted a recreation of the series under its own identifier
- **WHEN** the delete is undone, then undone again after a plain occurrence of the series is added at the deleted occurrence's start
- **THEN** no recreation is listed for the series; the first undo is refused writing nothing, the second answers the edited held answer

##### Example: #660 the refusal reaches the caller and the entry is kept

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape above an older entry
- **WHEN** `undo` is called, then `undo` with `discard_id` set to the top entry's id
- **THEN** the first answer is an error that names the event, says the check cannot decide, says nothing was written and the entry was kept, and ends with the way on, without "already restored"; nothing is saved; the entry is still on top under the same id; the second removes it, leaving the older entry

##### Example: #660 a split move's source in the same shape is refused

- **GIVEN** a `.moveByCopy` split record whose source is the stale occurrence
- **WHEN** `undo` is called
- **THEN** the error is worded as the move's undo, says the copy was not looked up and, if still in the calendar it was moved to, is the only version with the edit, does not say where the copy is, and ends with the way on; nothing is saved; the entry is kept and `discard_id` removes it

##### Example: #660 a batch member in the same shape is refused after the members before it

- **GIVEN** a batch of the stale member and a free member, the free member undone first
- **WHEN** the batch is undone, then undone again
- **THEN** the free member is saved once, the error keeps only the stale member, which is the only one not yet undone, its member error says the check cannot decide, and the second undo is refused again without saving anything

##### Example: #660 a batch keeps the members not yet undone, the refused one included

- **GIVEN** a batch of three members, the stale one in the middle
- **WHEN** the batch is undone three times
- **THEN** the first run saves the last member and keeps the first and the stale one; the second saves the first and keeps the stale one; the third is refused and saves nothing

#### Scenario: The refusal's text lets the reader tell the two readings apart

- **WHEN** the refusal is shown, for an occurrence's own delete, for a split move's source, and for a batch member
- **THEN** it prints the record's start and its recorded slot in the record's zone, each in its own place, says no occurrence that follows the series' rule starts at the start and that one edited on its own there is a different occurrence, and says that for an occurrence moved on its own the occurrence at the recorded slot is its rule slot come back

##### Example: #660 the refusal names the start and the recorded slot in the record's zone

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape in Asia/Kolkata (+05:30, a zone none of the suites runs in), its start 2027-01-17 and its recorded slot 2027-01-16, both at 08:00 UTC
- **WHEN** `undo` is called
- **THEN** the text says it started at `2027-01-17T13:30:00+05:30`, a whole number of days from the slot its identifier records, `2027-01-16T13:30:00+05:30`; that none that follows the series' rule starts at the start; that one edited on its own there is a different occurrence; that the occurrence at the recorded slot is its rule slot come back and nothing should be created again; and says to look at the calendar at the start before creating anything; it carries no time in the host's zone or in UTC and not the withdrawn "and none starts at"

##### Example: #660 the split-move refusal names the start and the recorded slot in the record's zone

- **GIVEN** a `.moveByCopy` split record of the same shape in Asia/Kolkata
- **WHEN** `undo` is called
- **THEN** the same, and it says that if the copy is not there, before creating anything, to look at the calendar the occurrence was moved from, at the start

##### Example: #660 a batch member's refusal names the start and the recorded slot in the record's zone

- **GIVEN** a batch whose member of the same shape in Asia/Kolkata is refused by the store-level undo, its text built by `batchUndoFailure` with the production `describe`
- **WHEN** the batch text is read
- **THEN** the same, with the look-before-creating sentence of the own delete

#### Scenario: The stated limits answer as before

- **WHEN** a record is of a shape in the closed list of stated limits
- **THEN** the held answer stands, pinned as observed, and the limit is stated in the texts

##### Example: #660 an occurrence moved within its day before a whole-series move keeps the held answer, a stated limit

- **GIVEN** in each of the three zones a daily series moved one day later, whose second occurrence had been moved two hours within its day before the move and was deleted by its own identifier, its recorded slot the moved series' first slot held by a plain occurrence
- **WHEN** its own delete is undone
- **THEN** the answer is the edited occurrence's held answer, and its own start stays empty

##### Example: #660 a fixed-seconds shift across a daylight-saving change keeps the held answer, a stated limit

- **GIVEN** in America/Los_Angeles the same shape across 2027-03-14, the deleted occurrence's start 86,400 seconds after its recorded slot
- **WHEN** its own delete is undone
- **THEN** the answer is the edited occurrence's held answer

#### Scenario: Condition 2 reads wall-clock times

- **WHEN** the start is a whole number of days from the recorded slot by the calendar of the record's zone, across a daylight-saving change, or the record is all-day
- **THEN** the stale shape is refused as for a timed record without a change

##### Example: #660 a move by one day across a daylight-saving change is refused

- **GIVEN** in America/Los_Angeles a daily series moved one day later across 2027-03-14, the deleted occurrence's start 23 hours after its recorded slot, the same wall-clock time
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an all-day stale shape is refused

- **GIVEN** in the zone the suite runs in an all-day record of the stale shape (no zone of its own), its start and its recorded slot both at the host's midnight
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 the texts say the undo is refused where the check cannot decide

- **GIVEN** a closed table of surfaces: the `undo`, `delete_event`, `delete_events_batch` and `move_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the release-gate rules
- **WHEN** they are read
- **THEN** each states the refusal and its conditions once (the READMEs, the CHANGELOG and the rules also the stated limit (b) or its device step); the `undo` and `delete_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the rules each state once that a batch entry keeps the members not yet undone (the `delete_event` and `move_events_batch` descriptions describe no batch undo and do not); and none carries the withdrawn wording
