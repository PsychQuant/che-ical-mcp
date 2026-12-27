## MODIFIED Requirements

### Requirement: An occurrence's own delete is refused where the slot check cannot decide

Where the check of whether a series holds the slot of a deleted occurrence (#285, #321) finds the slot held, the undo SHALL refuse instead of answering that the occurrence is already restored when both of these hold, and only then (a closed list; no third condition is inferred from it): (1) the record is of an occurrence edited on its own (detached, or an identifier with `/RID=`); (2) no plain occurrence (one whose identifiers carry no `/RID=`, that is, one that follows the series' rule) of the recorded series, of a series an undo of a whole-series delete recreated from it, or of a name a rename of this server gave it starts within one second of the record's start. The shape of the record's start (its day, its wall-clock time, its distance from the recorded slot) SHALL NOT be read (the maintainer's decision 2026-12-10, after verify round 3). The holder at the recorded slot SHALL NOT decide the answer by its name: a series recreated or renamed from the recorded one is the same series for this check. The refusal SHALL write nothing, SHALL keep the entry (it is not discarded), SHALL name the record's start and its recorded slot, both in the record's zone, each in its own place, SHALL say the slot is the one its record names (the slot may come from the occurrence date) and that it is held by an occurrence of its series which may show elsewhere if it was moved, SHALL say that the check cannot decide whether the occurrence is back and why in one sentence (the recorded slot may be stale after a whole-series move, as measured on iCloud, or it may be the occurrence's slot come back; the record cannot tell which), SHALL say that no occurrence that follows the series' rule starts at that start and SHALL NOT say that no occurrence of the series starts there, SHALL say to look at the calendar at the start and at the recorded slot and judge, SHALL say that to recreate the occurrence by hand the entry is first given up with `discard_id` and the occurrence then created (a create made first would sit on top of the entry), SHALL NOT advise case by case whether to recreate the occurrence (the maintainer's decision 2026-12-10, comment 7575190858), and SHALL end with the way on that asks the user whether to give the undo up and names `discard_id`. It SHALL apply to the undo of a span `this` delete of one occurrence, to the source of a split move (worded as the move's undo; it SHALL say, as facts and without an instruction, that the copy was not looked up and that, if the copy is still in the calendar it was moved to, it is the only version with the occurrence's edit), and to an occurrence edited on its own deleted by its own identifier as an event. In a batch, the members undone before it SHALL stay undone, the entry SHALL keep the members not yet undone, this one included, and the batch text SHALL say that this member failed before anything of it was written. The accepted cost SHALL be stated by its property, which follows from the rule kept by the maintainer's decision of 2026-12-10 (comment 7573437633), its two examples accepted by comments 7573910288 and 7575190858: every record the rule refuses although its slot really came back, where the held answer was right; with examples, among them an occurrence moved on its own whose slot the series brought back, and an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. It SHALL be stated on these surfaces and only these are required to: the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the #660 section of the release-gate rules. Where the batch undo is described (the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules), the batch case SHALL be stated by its property and SHALL NOT be stated as a closed list of causes: a batch undo undoes its members in turn, and an occurrence's member is decided by this rule when its turn comes, after its series' member was undone when the batch has one: written back when its recorded slot is not held then; refused (nothing written, the members undone before it staying undone, the entry keeping the members not yet undone, this one included, and `discard_id` giving up that whole entry with every member it still holds) when that slot is held and both conditions hold; given the held answer as before when that slot is held and an occurrence that follows the rule starts at its start; examples marked as examples MAY follow: with no series move the series' record normally has that occurrence's slot as deleted on its own (rows of identifiers with `/RID=` run before the series' row), so it is written back; after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused although its real slot stayed deleted. Nothing is written twice, on the first run or on a retry. The shapes not refused, a closed list answered as before, SHALL be the ones the texts list: (a) a plain occurrence of the series, under any of its names, starts at the record's start (the held answer, though it may be another occurrence: one a later whole-series move put there, or one on a store whose occurrences moved on their own carry no `/RID=`); (b) a record that is not of an occurrence edited on its own; (c) a recorded slot that is not held, where the occurrence is written back as a one-off event; (d) a record without an origin, written back with the note that the slot was not checked. Two shapes beside the refusal SHALL be answered as this list says: a record of an occurrence that had not been edited on its own, deleted on its own before its whole series was moved by one period, falls under (b) where an occurrence of the moved series holds the recorded slot, and gets the held answer, which is right, since the deletion does not go with the move and every occurrence is there afterwards (the state after the move was measured on iCloud, #679; the undo was run on in-memory stores); where the moved series has no occurrence at that slot (its first one was deleted and it moved later) (c) applies. A record of an occurrence moved back by one period on its own, whose series was then moved one period later, falls under (a) where its recorded slot is held and an occurrence that follows the rule starts at its start, and gets the held answer although the day the occurrence belongs to is empty (the state after the move was measured on iCloud, #679, and the undo was run on in-memory stores; a known limit, since the record does not tell it from an occurrence that came back); where its recorded slot is held and nothing that follows the rule starts at its start it is refused like any other, and where the slot is not held (c) applies. The texts that name the measurement (the refusal, the `delete_event` and `undo` descriptions, both READMEs and the release gate) SHALL say that it was made on iCloud, and SHALL NOT say that it was made once. The change list, the source comment and the tests that tell the two shapes of #679 SHALL say that the move was measured on iCloud and the undo was run in memory; the change list and the comment SHALL NOT restate one of the conditions (a) to (c) without the others, but SHALL point to them.

#### Scenario: The own delete of an occurrence edited before a whole-series move

- **WHEN** an occurrence of a daily series was edited on its own, the series was then moved 24 hours later, the occurrence was deleted through its own identifier, and that delete is undone, with or without a whole-series delete and its undo in between
- **THEN** the undo writes nothing, keeps the entry and says that the check cannot decide whether the occurrence is back

##### Example: #660 the own delete of a stale occurrence is refused

- **GIVEN** in-memory stores in Asia/Taipei, America/Los_Angeles and UTC, a daily and a weekly series of six moved by one period, its second occurrence edited before the move and then deleted, the record in the store's zone
- **WHEN** the record is undone through `undoDeleteOccurrence`
- **THEN** it throws an error that keeps the entry and says the check cannot decide, and nothing is saved or removed

##### Example: #679 a deletion before a whole-series move is answered as already restored

- **GIVEN** in-memory stores in Asia/Taipei, America/Los_Angeles and UTC with a daily series moved one day later, all its occurrences present, and a record of an occurrence that was not edited, its slot the second one of the moved series
- **WHEN** the record is undone
- **THEN** the outcome is that the occurrence is already held, and nothing is saved or removed

##### Example: #679 an occurrence moved back before a whole-series move is answered as already restored, a known limit

- **GIVEN** the same stores, a daily series moved one day later without the occurrence that had the third slot, which was moved back to the second slot before the move, and the record of its delete
- **WHEN** the record is undone
- **THEN** the outcome is that the edited occurrence is already held, and nothing is saved or removed, although the day after its slot is empty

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

##### Example: #660 shapes outside the two conditions keep the held answer

- **GIVEN** in each of the three zones an occurrence edited in place at its held slot (a plain occurrence at its start), and a record not edited on its own whose slot is held and whose start is empty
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
- **THEN** the error is worded as the move's undo, says the copy was not looked up and, if still in the calendar it was moved to, is the only version with the edit, gives no instruction about it, does not say where the copy is, and ends with the way on; nothing is saved; the entry is kept and `discard_id` removes it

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
- **THEN** it prints the record's start and its recorded slot in the record's zone, each in its own place, says no occurrence that follows the series' rule starts at the start, says the record cannot tell a stale slot from the occurrence's slot come back, says to look at both places, and says to give the entry up with `discard_id` before recreating the occurrence by hand

##### Example: #660 the refusal names the start and the recorded slot in the record's zone

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape in Asia/Kolkata (+05:30, a zone none of the suites runs in), its start 2027-01-17 and its recorded slot 2027-01-16, both at 08:00 UTC
- **WHEN** `undo` is called
- **THEN** the text says it started at `2027-01-17T13:30:00+05:30` and that its record names the slot `2027-01-16T13:30:00+05:30`, held by an occurrence of its series which may show elsewhere, and that no occurrence that follows the series' rule starts at the start; that the recorded slot may be stale after a whole-series move or the occurrence's slot come back, which the record cannot tell; to look at the calendar at the start and at the slot; and that to recreate the occurrence by hand the entry is first given up with `discard_id`. It carries neither time as the host's zone, UTC or Los Angeles would print it (computed on the host that runs it), nor the withdrawn wording, the case-by-case advice included

##### Example: #660 the split-move refusal names the start and the recorded slot in the record's zone

- **GIVEN** a `.moveByCopy` split record of the same shape in Asia/Kolkata
- **WHEN** `undo` is called
- **THEN** the same, and it says to look at the calendar the occurrence was moved from, at the start and at the slot, and does not tell the reader to keep the copy or not to create the occurrence

##### Example: #660 a batch member's refusal names the start and the recorded slot in the record's zone

- **GIVEN** a batch whose member of the same shape in Asia/Kolkata is refused by the store-level undo, its text built by `batchUndoFailure` with the production `describe`
- **WHEN** the batch text is read
- **THEN** the same, with the look and discard-first sentences of the own delete

#### Scenario: The shape of the start is not read

- **WHEN** a record of an occurrence edited on its own has its recorded slot held and no occurrence that follows the rule at its start, whatever its start's day or wall-clock time
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence retitled, carried by a whole-series move and then moved within its day is refused

- **GIVEN** in each of the three zones a daily series moved one day later whose second occurrence had been retitled before the move and then moved two hours within its day through its own identifier, deleted by its own identifier, its recorded slot the moved series' first slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence moved within its day before a whole-series move is refused

- **GIVEN** in each of the three zones a daily series moved two days later whose fourth occurrence had been moved two hours within its day before the move, deleted by its own identifier, its recorded slot a slot of the moved series
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a move by one day into a spring-forward gap is refused

- **GIVEN** a daily 02:30 Los Angeles series moved one day, the deleted occurrence recorded on 2027-03-13 at 02:30 and starting on 2027-03-14 at 03:30, where 02:30 does not exist
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an all-day move from a day with no midnight is refused

- **GIVEN** an all-day daily America/Havana series moved one day, the deleted occurrence recorded on 2028-03-12, a day that starts at 01:00, and starting on 2028-03-13 at 00:00
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a move by one day across a daylight-saving change is refused

- **GIVEN** in America/Los_Angeles across 2027-03-14 and in Pacific/Auckland across 2027-09-26, a daily series moved one day later, the deleted occurrence's start 23 hours after its recorded slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a fixed-seconds shift across a daylight-saving change is refused

- **GIVEN** in America/Los_Angeles the same shape across 2027-03-14, the deleted occurrence's start 86,400 seconds after its recorded slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an all-day stale shape is refused

- **GIVEN** in the zone the suite runs in an all-day record of the stale shape (no zone of its own), its start and its recorded slot both at the host's midnight
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an in-day move in the repeated hour of a fall-back change is refused

- **GIVEN** in America/Los_Angeles an occurrence edited on its own moved from 2027-11-07 01:30 PDT to 01:30 PST, its slot held by a plain occurrence and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

#### Scenario: The accepted cost and the common path

- **WHEN** an occurrence moved on its own has its slot brought back by the series, an occurrence has its slot brought back from the rules alone and the occurrence at that slot is then edited again, or there was no series move at all
- **THEN** the first two are refused (examples of the accepted cost), and the third is written back as before, its slot not held

##### Example: #660 an occurrence moved within its day whose slot is back is refused, the accepted cost

- **GIVEN** in each of the three zones an occurrence edited on its own and moved two hours later, deleted by its own identifier, a plain occurrence of its series at its recorded slot and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence moved by days on its own whose slot is back is refused, the accepted cost

- **GIVEN** an occurrence edited on its own and moved two days later, deleted by its own identifier, a plain occurrence of its series at its recorded slot and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence edited in place whose slot came back and was edited again is refused, the accepted cost

- **GIVEN** in each of the three zones an occurrence edited in place (its start on its slot) and deleted on its own, its series recreated (a recreation noted) with the occurrence at that slot edited again, so it carries `/RID=`
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written, the entry kept

##### Example: #660 a delete_events_batch whose series recorded the occurrence's slot as deleted writes the occurrence back

- **GIVEN** a batch of an occurrence edited on its own and moved 30 minutes, recorded as a rule-less `.deleteEvent` (its row first), and its series recorded with exceptions that keep that slot deleted, with no series move
- **WHEN** the batch is undone
- **THEN** the series is restored with the slot deleted, and the occurrence is written back once as a one-off event

##### Example: #660 a delete_events_batch of an occurrence moved on its own beside its series stops at that member, the accepted cost

- **GIVEN** a batch of an occurrence edited on its own and moved 30 minutes, recorded as a rule-less `.deleteEvent` (its row first), and its series recorded without exceptions (its exceptions not captured), with no series move
- **WHEN** the batch is undone, then undone again
- **THEN** the series is restored once, the run stops at the occurrence's member, which is refused (the member error says the check cannot decide) and is the only member kept, no copy of the occurrence is written, and the retry is refused again without writing anything

##### Example: #660 an undo with no series move writes the occurrence back

- **GIVEN** in each of the three zones a series with no move, an occurrence edited on its own in place, moved two hours or moved two days, deleted by its own identifier, so its recorded slot is empty
- **WHEN** its own delete is undone
- **THEN** it is written back as a one-off event, as before

##### Example: #660 the texts say the undo is refused where the check cannot decide

- **GIVEN** a closed table of surfaces: the `undo`, `delete_event`, `delete_events_batch` and `move_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the release-gate rules
- **WHEN** they are read
- **THEN** each states the refusal and its two conditions once; the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the rules also state the accepted cost by its property and both examples, the property and each example pinned; the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules also state the batch case by its property, its opening and each deciding half (written back, refused, the held answer) and what `discard_id` gives up pinned; the `undo` and `delete_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the rules each state once that a batch entry keeps the members not yet undone; the CHANGELOG states the discard-first order; the `delete_event` and `move_events_batch` descriptions, which describe no batch undo, carry no batch-entry clause and no batch sentence; and none carries the withdrawn wording, condition 2's day-grid wording, round 2's stated limits, round 4's case-by-case advice, round 5's closed list of batch causes and round 6's batch wording that presupposed a series' member included

##### Example: #679 the places that tell the two shapes

- **GIVEN** the change list, the comment of `StaleSlotCheck` and the comments of the two tests
- **WHEN** they are read
- **THEN** each says that the move was measured on iCloud and that the undo was run in memory, and none tells a condition of the refusal apart from the others

