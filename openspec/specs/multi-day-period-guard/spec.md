# multi-day-period-guard Specification

## Purpose

Keeps a period of days, such as a week set aside for exams, from being written as a timed event that covers the calendar's week view: a hook of the Claude Code plugin refuses the write and tells Claude how to send it as an all-day event.

## Requirements

### Requirement: A period of whole days in timed form is refused before the write

The plugin SHALL register a `PreToolUse` hook for `create_event`, `create_events_batch` and `update_event` under both server names, `mcp__che-ical-mcp__` and `mcp__plugin_che-ical-mcp_ical__`. When a row does not pass `all_day: true`, is 24 hours long or longer and has a whole-day shape, the hook SHALL deny the call, and SHALL deny it again each time it is sent. The reason SHALL give the all-day form with its dates for every such row, and in a batch SHALL name each of them, however many there are: `all_day: true`, the first day, and the day after the last day, without a `timezone`, which the server refuses together with `all_day: true`. The first day SHALL be before the day after the last day. One such row SHALL deny the whole batch, so nothing of it is written. There is no second try for a whole-day shape: an event that really runs from midnight to midnight covers the same days as the all-day event.

#### Scenario: A week is sent from midnight to the last second

- **WHEN** Claude calls `create_event` with a start at 00:00:00 and an end at 23:59:59 four days later, without `all_day`
- **THEN** the hook denies the call and the reason gives the all-day dates
- **AND** the same call sent again is denied again

##### Example: five days from midnight

- **GIVEN** a Mac in `Asia/Taipei`, `start_time` `2026-10-26T00:00:00+08:00` and `end_time` `2026-10-30T23:59:59+08:00`
- **WHEN** the hook reads the call
- **THEN** it denies, and the reason holds `all_day: true`, `2026-10-26` and `2026-10-31`

#### Scenario: A week is sent with a shifted start

- **WHEN** the start is not at midnight and the end reads one second before the start's clock, days later
- **THEN** the hook denies the call

##### Example: five days from 01:45

- **GIVEN** a Mac in `Asia/Taipei`, `start_time` `2026-12-21T01:45:00+08:00` and `end_time` `2026-12-26T01:44:59+08:00`
- **WHEN** the hook reads the call
- **THEN** it denies, and the reason holds `2026-12-21` and `2026-12-26`

#### Scenario: One row of a batch is a period

- **WHEN** Claude calls `create_events_batch` and one row is a period in timed form
- **THEN** the hook denies the whole call and names that row

##### Example: the second of three rows

- **GIVEN** a batch whose second row runs from `2026-10-26T00:00:00` to `2026-10-31T00:00:00` and whose other rows last one hour
- **WHEN** the hook reads the call
- **THEN** it denies, and the reason holds `events[1]`

#### Scenario: The period is sent as an all-day event

- **WHEN** the row passes `all_day: true`
- **THEN** the hook prints nothing and the call goes on

##### Example: five all-day days

- **GIVEN** `all_day: true`, `start_time` `2026-10-26` and `end_time` `2026-10-31`
- **WHEN** the hook reads the call
- **THEN** it prints nothing and exits 0

#### Scenario: Many rows of a batch are periods

- **WHEN** more than ten rows of a batch are periods in timed form
- **THEN** the reason names every one of them with its dates

##### Example: eleven periods in one batch

- **GIVEN** a batch of eleven rows, each a period of five days, the last from `2026-11-02` to `2026-11-07`
- **WHEN** the hook reads the call
- **THEN** it denies, and the reason holds `events[10]` with `start_time: "2026-11-02", end_time: "2026-11-07"`

#### Scenario: The two ends are midnights of far apart offsets

- **WHEN** both ends read 00:00 as written, the read zone shows no whole-day shape, and no whole day lies between the two dates
- **THEN** the first day and the number of days are the ones of "How the hook reads a row"

##### Example: midnight at +14:00 to midnight at -12:00

- **GIVEN** `timezone` `UTC`, `start_time` `2026-10-26T00:00:00+14:00` and `end_time` `2026-10-26T00:00:00-12:00`
- **WHEN** the hook reads the call
- **THEN** the reason holds `start_time: "2026-10-26", end_time: "2026-10-27"`

#### Scenario: Rows of any offsets and zones

- **WHEN** a batch holds rows of random lengths, offsets and zones
- **THEN** in each named row the first day and the number of days are the ones of "How the hook reads a row"

##### Example: two thousand random rows

- **GIVEN** a batch of 2,000 rows made from a fixed seed
- **WHEN** the hook reads the call
- **THEN** each row whose ends are midnights of its zone and that is 24 hours long or longer is named, no row shorter than 24 hours is named, and each named row has the days it was made from

---
### Requirement: A long event with clock times passes when the same call is sent again

When a call has a row without `all_day: true` that is 24 hours long or longer and has no whole-day shape, and has no row the first requirement refuses, the hook SHALL deny the call once and SHALL let the same call pass when the same session sends it again unchanged within a day: the same tool under its full name, with the same input. The reason SHALL say that this is for an event that runs without a break and whose clock times the user gave, that a period of days is sent as an all-day event, and that several sessions are sent as one event each, or as a recurring event when they repeat. The hook SHALL keep no title, date or other input of the call: its record is an empty file named by a hash, in the folder `multi-day-guard` of the plugin's data directory (`CLAUDE_PLUGIN_DATA`). It SHALL remove nothing: a record older than a day is written again as a new one, and of two equal calls at that moment one is denied. When the record cannot be kept, the hook SHALL let the call pass, because a refusal with no way through would block the event for good. That is so when `CLAUDE_PLUGIN_DATA` is not an absolute path, when the folder is a link or not a folder, when the record cannot be created or read in it, when another process holds it at that moment, and when something that is not an empty file has the record's name.

#### Scenario: A continuous event is sent twice

- **WHEN** Claude sends the same call a second time in the same session
- **THEN** the hook denies the first and prints nothing for the second

##### Example: a 48-hour event

- **GIVEN** `start_time` `2026-10-26T09:00:00+08:00` and `end_time` `2026-10-28T09:00:00+08:00`
- **WHEN** the call is sent twice in one session
- **THEN** the first is denied and the second passes

#### Scenario: Another call or another session does not inherit the pass

- **WHEN** the second call has another end time, or comes from another session
- **THEN** the hook denies it

##### Example: a changed end time

- **GIVEN** a denied 48-hour call
- **WHEN** a call with an end one hour later is sent, and the first call is sent from another session
- **THEN** both are denied

#### Scenario: The record cannot be kept

- **WHEN** the plugin's data directory is not set, or the record cannot be written and read there
- **THEN** the hook prints nothing for a long event with clock times

##### Example: no data directory

- **GIVEN** no `CLAUDE_PLUGIN_DATA`
- **WHEN** the 48-hour call is sent
- **THEN** the hook prints nothing and exits 0

#### Scenario: The other server name does not inherit the pass

- **WHEN** a denied call is sent again to the same tool of the other server name
- **THEN** the hook denies it

##### Example: the same input under the other server name

- **GIVEN** a 48-hour call denied for `mcp__plugin_che-ical-mcp_ical__create_event`
- **WHEN** the same input is sent to `mcp__che-ical-mcp__create_event`
- **THEN** the hook denies it

#### Scenario: Something else lies in the record folder

- **WHEN** the folder holds an old file with content under a hash-like name, or a folder with the record's name
- **THEN** the hook removes neither, and lets a long event with clock times pass where its record's name is taken

##### Example: an old file and a folder

- **GIVEN** an old file with content named by 64 letters `a`, and a folder at the name of the record of a 48-hour call
- **WHEN** that call is sent for the first time
- **THEN** the hook prints nothing, and the file and the folder are still there

---
### Requirement: Other calls pass

The hook SHALL print nothing and exit 0 for a row shorter than 24 hours, for a row the server's argument check refuses (a key the tool does not read, a value of another type; `recurrence` is checked later, by the tool itself, and does not make a row pass), for a row whose time zone or dates the server cannot read, for a row that does not give both ends, and for input that is not the JSON of a tool call. A failure of the hook SHALL never block a call.

#### Scenario: An event only crosses midnight

- **WHEN** a timed event is shorter than 24 hours
- **THEN** the hook prints nothing

##### Example: a night shift

- **GIVEN** `start_time` `2026-10-26T22:00:00+08:00` and `end_time` `2026-10-27T07:00:00+08:00`
- **WHEN** the hook reads the call
- **THEN** it prints nothing and exits 0

#### Scenario: Only one side is given

- **WHEN** `update_event` passes an `end_time` and no `start_time`
- **THEN** the hook prints nothing, and the server judges the call

##### Example: an update of the end alone

- **GIVEN** `update_event` with `event_id` and `end_time` `2026-10-30T23:59:59+08:00`
- **WHEN** the hook reads the call
- **THEN** it prints nothing and exits 0

#### Scenario: The hook cannot read its input

- **WHEN** the input is not JSON, or its parts have types the server's argument check refuses
- **THEN** the hook prints nothing and exits 0

##### Example: malformed input

- **GIVEN** the inputs `not json`, `[]`, `{"tool_input": 3}`, a batch whose `events` is a string, a period whose `title` is a number, and a period beside a `NaN`
- **WHEN** the hook reads each
- **THEN** it prints nothing and exits 0 for each

#### Scenario: A value names no instant

- **WHEN** a row holds a value the server refuses: an offset it cannot read, a clock reading the zone skips, an unknown time zone, or a type its argument check refuses
- **THEN** the hook prints nothing, and the server judges the call

##### Example: four values that cannot be read

- **GIVEN** rows of whole days whose start is `2026-10-26T00:00:00PST`, whose start is `2026-03-29T02:30:00` in `Europe/Berlin`, whose `timezone` is `No/Such`, or whose `all_day` is the text `true`, each with every other value readable
- **WHEN** the hook reads each call
- **THEN** it prints nothing and exits 0 for each

---
### Requirement: The skill says when an event is all-day

The `calendar-management` skill and the `/quick-event` command SHALL say that a period of days without clock times is created with `all_day: true`, date-only values and an exclusive end. The skill SHALL say what to do when the hook refuses a call, and SHALL give the steps to turn existing multi-day timed events into all-day events, with the user's agreement asked before any change; the steps SHALL look at every timed event that covers more than one day, whatever its length, and SHALL leave repeating events to the user, because one call changes every occurrence of a series. A single day without a clock time keeps the default of `/quick-event`.

#### Scenario: Claude reads the skill before it creates a period

- **WHEN** the user asks for an event that names days and no clock times
- **THEN** the skill's text leads to an all-day event at the first call

##### Example: the rule in both documents

- **GIVEN** `plugin/skills/calendar-management/SKILL.md` and `plugin/commands/quick-event.md`
- **WHEN** their text is read
- **THEN** both hold the all-day rule, and the skill holds the steps for a refused call and for existing events

---
### Requirement: The hook asks the server's binary

The hook SHALL be a shell script that gives its input to `~/bin/CheICalMCP --check-event-input` and prints its answer, so the dates are read by the parser the server itself uses. The option SHALL read no calendar and ask for no permission, and SHALL exit 0. What the binary prints with exit 0 is complete: the refusal, or nothing. The hook SHALL exit 0 in every case, and SHALL let the call pass when the binary is missing or no regular file, is an older one without the option, or fails.

#### Scenario: The binary cannot answer

- **WHEN** the binary is missing, is no regular file, does not know the option, or ends with an error
- **THEN** the hook prints nothing and exits 0

##### Example: a missing binary, an older one and one that ends with status 2

- **GIVEN** a home folder without `bin/CheICalMCP`, one with a program that does not hold the option's name, and one with a program that holds it and ends with status 2
- **WHEN** the hook is given a period of whole days in each
- **THEN** it prints nothing and exits 0 in each

#### Scenario: The binary refuses

- **WHEN** the binary knows the option and the call holds a period
- **THEN** the hook prints the refusal and exits 0

##### Example: the hook with the built binary

- **GIVEN** a home folder whose `bin/CheICalMCP` is the built server
- **WHEN** the hook is given a period of whole days
- **THEN** it prints one JSON object with `permissionDecision` `deny` and exits 0

---
### Requirement: How the hook reads a row

A row is the input of `create_event` or `update_event`, or one entry of `events` in `create_events_batch`. Its start and end SHALL be read as the server reads them, in the row's `timezone`, else in the time zone of the Mac. (Without `timezone` the server reads an update in the event's own zone, which the hook does not know.) Its length is the time between the two instants.

A row has a whole-day shape when the start reads 00:00:00 and the end reads 00:00:00 or a time from 23:59:00 on, or when the end's clock reads one second or one minute before the start's clock, midnight in between included. The clock is the one of the read zone; when it shows no such shape and both values carry an offset, it is the one each value is written with. The first day SHALL be the day of the start on that clock, and the number of days SHALL be the length divided by 24 hours, rounded to the nearest whole number. A clock change of a few hours therefore changes no day, and there is always at least one.

#### Scenario: One period written in two ways

- **WHEN** the same two instants are written with other offsets
- **THEN** the hook gives the same days whenever the read zone shows the shape

##### Example: five days less a second in UTC and in +01:00

- **GIVEN** a Mac in `Asia/Taipei`, `2026-12-20T17:45:00Z` to `2026-12-25T17:44:59Z`, and `2026-12-20T18:45:00+01:00` to `2026-12-25T18:44:59+01:00`
- **WHEN** the hook reads each call
- **THEN** both reasons hold `start_time: "2026-12-21", end_time: "2026-12-26"`

#### Scenario: The clock is set back at the end

- **WHEN** the clock of the read zone is set back within a row of a whole-day shape
- **THEN** the first day and the number of days follow the rule above, as for any other row

##### Example: midnight at +14:00 to the second midnight in Havana

- **GIVEN** `timezone` `America/Havana`, `start_time` `2025-11-01T00:00:00+14:00` and `end_time` `2025-11-02T00:00:00-05:00`
- **WHEN** the hook reads the call
- **THEN** the reason holds `start_time: "2025-11-01", end_time: "2025-11-03"`

##### Example: a day of 25 hours in Havana

- **GIVEN** `timezone` `America/Havana`, `start_time` `2025-11-01T00:00:00-04:00` and `end_time` `2025-11-02T00:00:00-05:00`
- **WHEN** the hook reads the call
- **THEN** the reason holds `start_time: "2025-11-01", end_time: "2025-11-02"`

##### Example: a clock set back three hours

- **GIVEN** `timezone` `Antarctica/Casey`, `start_time` `2023-03-08T09:00:00+11:00` and `end_time` `2023-03-10T08:59:59+08:00`
- **WHEN** the hook reads the call
- **THEN** the reason holds `start_time: "2023-03-08", end_time: "2023-03-10"`

#### Scenario: Midnight lies between the two clocks

- **WHEN** the end reads one minute before the start and midnight is in between
- **THEN** the hook reads a whole-day shape

##### Example: from half a minute after midnight to half a minute before it

- **GIVEN** `timezone` `UTC`, `start_time` `2026-10-26T00:00:30Z` and `end_time` `2026-10-30T23:59:30Z`
- **WHEN** the same call is sent twice
- **THEN** both are denied, and the reason holds `start_time: "2026-10-26", end_time: "2026-10-31"`
