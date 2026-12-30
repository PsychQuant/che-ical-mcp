# event-travel-time Specification

## Purpose

TBD - created by archiving change 'idd-628-event-travel-time'. Update Purpose after archive.

## Requirements

### Requirement: The event write tools take travel_time_minutes

`create_event`, each item of `create_events_batch` and `update_event` SHALL take an optional `travel_time_minutes`, an integer from 0 to 1440, where 0 clears the travel time. JSON null SHALL be the same as leaving it out; any other value SHALL be refused before anything is written, and in `create_events_batch` only that item SHALL fail. The value SHALL be read and written through the undocumented `travelTime` key of `EKEvent`, by code that checks the key exists and catches an Objective-C exception; where it cannot be written, the call SHALL be refused with a message that starts with `TRAVEL_TIME_UNSUPPORTED` and SHALL write nothing. A call that passed a value SHALL answer with `travel_time_minutes`, the value read back after the save (left out when none is read), and with `travel_time_note` when it is not the value passed.

#### Scenario: A value is written

- **WHEN** a create passes `travel_time_minutes`
- **THEN** the event is saved with that travel time and the response gives the value read back

##### Example: thirty minutes on a create

- **GIVEN** a `create_event` call with `travel_time_minutes` 30
- **WHEN** the call runs
- **THEN** the request carries 30, and the response has `travel_time_minutes` 30 and no `travel_time_note`

#### Scenario: The key is missing

- **WHEN** the travel time cannot be written on this Mac
- **THEN** the call is refused with `TRAVEL_TIME_UNSUPPORTED` and nothing is written

##### Example: a missing key writes nothing

- **GIVEN** a `create_event` call with `travel_time_minutes` 30 on an EventKit without the key
- **WHEN** the call runs
- **THEN** it is refused with a message that contains `TRAVEL_TIME_UNSUPPORTED`

#### Scenario: A value out of range

- **WHEN** a call passes a number below 0 or above 1440
- **THEN** it is refused and nothing is written

##### Example: a value out of range

- **GIVEN** `create_event` calls with `travel_time_minutes` -5 and 1441
- **WHEN** each call runs
- **THEN** each is refused with a message that says from 0 to 1440, and no event is created

---
### Requirement: Event reads return travel_time_minutes

Event reads in standard detail, and through `fields`, SHALL include `travel_time_minutes` when the event's travel time is above 0, and SHALL leave it out when it is 0 or cannot be read. Summary detail without `fields` SHALL leave it out.

#### Scenario: An event read

- **WHEN** an event with a travel time is read in standard detail
- **THEN** the read has `travel_time_minutes`

##### Example: a read with travel time, and one without

- **GIVEN** an event with 30 minutes of travel time, one with 0, and one whose travel time cannot be read
- **WHEN** they are formatted in standard detail
- **THEN** only the first has `travel_time_minutes` (30); in summary detail none has it

---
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
