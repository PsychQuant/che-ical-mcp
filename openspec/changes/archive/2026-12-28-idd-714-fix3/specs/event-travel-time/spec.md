## MODIFIED Requirements

### Requirement: Undo and copies keep the travel time

The undo snapshot of an event SHALL record its travel time where it can be read. A delete-undo and an update-undo SHALL write it back when it differs. After the saves of an undo that succeeds, also one that restores part of a batch with `restore_available`, each travel time an event is to have again, written or there before the save, and each clearing SHALL be read once more off the refreshed event and compared to the whole second and by the minutes the tools show, and that one result, not what the write itself answered, SHALL decide both whether a copy is removed and what the answer says; the answer SHALL give the minutes of each one that does not read back, a value or a clearing that cannot be read again among them, and say that it may not be restored; an undo that is refused or stops part-way SHALL keep its own text. The undo of a move by copy SHALL then not remove the copy, and every answer but that of a removed copy, also the one for a copy that was not found, SHALL also say that the copy, if it is still there, may be the only event with the travel time and to check it before removing it; the minutes follow that sentence. The post-state guard SHALL compare it as `travel_time`, and `keep_later_edits` SHALL treat it as a group of its own. A copy SHALL carry the source's travel time, and `not_carried_over` SHALL name `travel_time` when the copy did not keep it. The post-state guard SHALL compare travel times to the whole second and SHALL count a value that cannot be read on either side as unchanged, except that an update whose travel time did not read back after the save, with a value to restore, SHALL refuse its undo unless the current value is exactly that value; when that is the only difference, the refusal SHALL say that the travel time could not be read after the operation, and not that it was changed, SHALL name the minutes undo would write, and SHALL NOT offer `keep_later_edits` or a retry; beside another difference the refusal SHALL name only the other fields, both as changed by the update and as changed after it, and SHALL say that the travel time could not be read after the update, that changing the other fields back is not enough and that `keep_later_edits` refuses; a value SHALL count as already restored only when it equals the undo's target exactly. An occurrence edited on its own only in travel time SHALL count as edited for #416 and for the create-undo of its series.

#### Scenario: A snapshot restores the travel time

- **WHEN** an event's snapshot is applied after its travel time changed
- **THEN** the recorded travel time is written back

##### Example: the snapshot writes 30 minutes back

- **GIVEN** an in-memory event with 30 minutes of travel time, its snapshot, and the travel time then set to 0
- **WHEN** the snapshot is applied
- **THEN** the event's travel time is 30 minutes again

#### Scenario: A restored travel time does not take

- **WHEN** an undo wrote a travel time back and the event reads another value, or none, after the save
- **THEN** the undo succeeds, and its answer names the minutes and says to check them

##### Example: a travel time that did not take

- **GIVEN** a log of one undo with 30 minutes that read back, 45 minutes that cannot be read, and 30.4 seconds that read 29.6
- **WHEN** the answer is made after each
- **THEN** it is the undo's own text for the first, names 45 minutes for one event after the second, and 45 and 1 minutes for two events after the third; a clearing that cannot be read is named with 0 minutes

##### Example: a travel time is read once after the save

- **GIVEN** 30 minutes written back that read as 30 minutes first and 0 later, and the other way round
- **WHEN** the result is asked for three times
- **THEN** it is the first one each time, and the event was read once

##### Example: a batch restored in part

- **GIVEN** a batch of the deletes `K` and `R`, each with 45 minutes, of which only the calendar of `R` is there, and an event of `R` that does not read back
- **WHEN** it is undone with `restore_available`
- **THEN** `K` is kept and `R` restored, and the answer is, whole, the one for a batch restored in part and then the sentence that gives the 45 minutes

##### Example: the undo of a move by copy keeps the copy

- **GIVEN** a move by copy whose source was restored with 30 minutes that read back as 0
- **WHEN** the copy is unchanged, when its title was changed after the move, and when it is not found
- **THEN** nothing is removed, and each answer ends with the sentence that the copy, if it is still there, may be the only event with the travel time and the one that gives the 30 minutes; with 30 minutes that read back, the unchanged copy is removed and both sentences are left out

##### Example: a refusal for a travel time that was not seen

- **GIVEN** the record of an update whose travel time was 30 minutes before it and could not be read after it, and the event with a travel time of 0 now
- **WHEN** its undo is refused with nothing else changed, and with the title changed as well
- **THEN** the first text is, whole, the one in the test, without "was changed after this operation"; the second is, whole, the one in the test: it names only the title as changed, and says that the travel time could not be read after the update; neither tells to use `keep_later_edits`
