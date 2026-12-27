## MODIFIED Requirements

### Requirement: A period of whole days in timed form is refused before the write

The plugin SHALL register a `PreToolUse` hook for `create_event`, `create_events_batch` and `update_event` under both server names, `mcp__che-ical-mcp__` and `mcp__plugin_che-ical-mcp_ical__`. When a row does not pass `all_day: true`, is 24 hours long or longer and has a whole-day shape, the hook SHALL deny the call, and SHALL deny it again each time it is sent. The reason SHALL give the all-day form with its dates for every such row, and in a batch SHALL name each of them, however many there are: `all_day: true`, the first day, and the day after the last day, without a `timezone`, which the server refuses together with `all_day: true`. The first day SHALL be before the day after the last day. One such row SHALL deny the whole batch, so nothing of it is written. There is no second try for a whole-day shape: an event that really runs from midnight to midnight covers the same days as the all-day event.

#### Scenario: A week is sent from midnight to the last second

- **WHEN** Claude calls `create_event` with a start at 00:00:00 and an end at 23:59:59 four days later, without `all_day`
- **THEN** the hook denies the call and the reason gives the all-day dates
- **AND** the same call sent again is denied again

##### Example: five days from midnight

- **GIVEN** `start_time` `2026-10-26T00:00:00+08:00` and `end_time` `2026-10-30T23:59:59+08:00`
- **WHEN** the hook reads the call
- **THEN** it denies, and the reason holds `all_day: true`, `2026-10-26` and `2026-10-31`

#### Scenario: A week is sent with a shifted start

- **WHEN** the start is not at midnight and the length is a whole number of days less one second
- **THEN** the hook denies the call

##### Example: five days from 01:45

- **GIVEN** `start_time` `2026-12-21T01:45:00+08:00` and `end_time` `2026-12-26T01:44:59+08:00`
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

- **WHEN** both ends read 00:00 as written and no whole day lies between the two dates
- **THEN** the reason gives as many days as the length has, from the first day as written

##### Example: midnight at +14:00 to midnight at -12:00

- **GIVEN** `timezone` `UTC`, `start_time` `2026-10-26T00:00:00+14:00` and `end_time` `2026-10-26T00:00:00-12:00`
- **WHEN** the hook reads the call
- **THEN** the reason holds `start_time: "2026-10-26", end_time: "2026-10-27"`

#### Scenario: Rows of any offsets and zones

- **WHEN** a batch holds rows of random lengths, offsets and zones
- **THEN** the days in the reason are as many as the length of each named row has, rounded

##### Example: two thousand random rows

- **GIVEN** a batch of 2,000 rows made from a fixed seed
- **WHEN** the hook reads the call
- **THEN** each row whose ends are midnights of its zone and that is 24 hours long or longer is named, no row shorter than 24 hours is named, and each named row has the days it was made from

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

### Requirement: How the hook reads a row

A row is the input of `create_event` or `update_event`, or one entry of `events` in `create_events_batch`. Its start and end SHALL be read as the server reads them, in the row's `timezone`, else in the time zone of the Mac. (Without `timezone` the server reads an update in the event's own zone, which the hook does not know.) Its length is the time between the two instants.

A row has a whole-day shape when the start reads 00:00 and the end reads 00:00 or 23:59, or when the end's clock reads one second or one minute before the start's clock, midnight in between included. The clock is the one of the read zone; when it shows no such shape and both values carry an offset, it is the one each value is written with. The first day SHALL be the day of the start on that clock, and the number of days SHALL be the length divided by 24 hours, rounded to the nearest whole number. A clock change of a few hours therefore changes no day, and there is always at least one.

#### Scenario: One period written in two ways

- **WHEN** the same two instants are written with other offsets
- **THEN** the hook gives the same days whenever the read zone shows the shape

##### Example: five days less a second in UTC and in +01:00

- **GIVEN** a Mac in `Asia/Taipei`, `2026-12-20T17:45:00Z` to `2026-12-25T17:44:59Z`, and `2026-12-20T18:45:00+01:00` to `2026-12-25T18:44:59+01:00`
- **WHEN** the hook reads each call
- **THEN** both reasons hold `start_time: "2026-12-21", end_time: "2026-12-26"`

#### Scenario: The clock is set back at the end

- **WHEN** the clock of the read zone is set back within the row
- **THEN** the days in the reason are the ones between the two dates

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
