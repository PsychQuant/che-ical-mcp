# event-availability Specification

## Purpose

TBD - created by archiving change 'idd-657-event-availability'. Update Purpose after archive.

## Requirements

### Requirement: The event write tools take availability and report the value the event has after the save

`create_event`, each item of `create_events_batch` and `update_event` SHALL take an optional `availability` argument whose value is one of `busy`, `free`, `tentative` and `unavailable`. JSON null SHALL be the same as leaving it out. Any other value SHALL be refused before anything is written; in `create_events_batch` only that item SHALL fail. The value SHALL be set only when the calendar the event is saved in (for an update with `calendar_name`, the new calendar) supports it; the response SHALL give the value read back after the save. A call that passed a value (not null) SHALL answer with `availability`, the value read off the event after the save (left out when the calendar keeps none), and with `availability_note` when the calendar does not support the value or the value read back is not the one passed; when the write's own check found the value unsupported the note SHALL say only that, and otherwise SHALL state what was read back. A value that is not a string SHALL be refused as not a string. A create answered as a skipped duplicate SHALL write nothing and SHALL report the existing event's value, except when it answers with the series' identifier in place of the matched occurrence's (#544, #578), where `availability` SHALL be left out.

#### Scenario: A value the calendar supports is kept

- **WHEN** a create passes `availability` with a value the calendar supports
- **THEN** the value is written, and the response's `availability` is the value read back (that value when the store keeps it, with no note)

##### Example: free on an all-day create

- **GIVEN** a `create_event` call for an all-day event with `availability` `free`, on a calendar that keeps it
- **WHEN** the call runs
- **THEN** the request carries `free`, and the response is `created` with `availability` `free` and no `availability_note`

#### Scenario: A value the calendar does not support

- **WHEN** a write passes a value the calendar does not support
- **THEN** the value is not set, the response gives the value read back (when one is read) and an `availability_note` that says the value is not supported

##### Example: tentative where the calendar keeps busy

- **GIVEN** a `create_event` call with `availability` `tentative` on a calendar that keeps the event `busy`
- **WHEN** the call runs
- **THEN** the response has `availability` `busy` and an `availability_note` that says the calendar does not support `tentative`

#### Scenario: An unknown value

- **WHEN** a call passes a value that is not one of the four
- **THEN** it is refused and nothing is written; in a batch, only that item fails

##### Example: an unknown value writes nothing

- **GIVEN** `create_event` calls with `availability` `FREE` and `out of office`
- **WHEN** each call runs
- **THEN** each is refused with a message that names the four values, and no event is created

##### Example: one batch row with an unknown value

- **GIVEN** a `create_events_batch` call whose rows pass `free`, `freee` and nothing
- **WHEN** the call runs
- **THEN** the first and third rows are created, the first with `availability` `free`, and the second fails with a message that names the four values

#### Scenario: A skipped duplicate

- **WHEN** a create matches an existing event and is answered as skipped
- **THEN** nothing is written and the response reports the existing event's value, with a note when it differs from the value passed; when the answer gives the series' identifier in place of the matched occurrence's (#544, #578), `availability` is left out

##### Example: a retry with another value

- **GIVEN** a `create_event` call with `availability` `free` that matches an existing event kept `busy`
- **WHEN** the call runs
- **THEN** the response is `skipped` with `availability` `busy` and an `availability_note` that says the call wrote nothing

---
### Requirement: Event reads return availability

Event reads (`list_events`, `search_events`, `list_events_quick`) in standard detail, and through `fields`, SHALL include `availability` with the event's value, and SHALL leave it out when the calendar keeps no availability for its events. Summary detail without `fields` SHALL leave it out.

#### Scenario: An event read

- **WHEN** an event is read in standard detail
- **THEN** the read has `availability` when the calendar keeps one

##### Example: free on a read, and none

- **GIVEN** an event whose availability is `free`, and one whose calendar keeps none
- **WHEN** both are formatted in standard detail
- **THEN** the first has `availability` `free` and the second has no `availability`; in summary detail neither has it, and `fields` `availability` gives it with the id
