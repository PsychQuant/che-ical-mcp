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

The undo snapshot of an event SHALL record its travel time where it can be read. A delete-undo and an update-undo SHALL write it back when it differs, the post-state guard SHALL compare it as `travel_time`, and `keep_later_edits` SHALL treat it as a group of its own. A copy SHALL carry the source's travel time, and `not_carried_over` SHALL name `travel_time` when the copy did not keep it. The post-state guard SHALL compare travel times to the whole second and SHALL count a value that cannot be read on either side as unchanged, except that an update whose travel time did not read back after the save, with a value to restore, SHALL refuse its undo unless the current value is exactly that value; a value SHALL count as already restored only when it equals the undo's target exactly. An occurrence edited on its own only in travel time SHALL count as edited for #416 and for the create-undo of its series.

#### Scenario: A snapshot restores the travel time

- **WHEN** an event's snapshot is applied after its travel time changed
- **THEN** the recorded travel time is written back

##### Example: the snapshot writes 30 minutes back

- **GIVEN** an in-memory event with 30 minutes of travel time, its snapshot, and the travel time then set to 0
- **WHEN** the snapshot is applied
- **THEN** the event's travel time is 30 minutes again
