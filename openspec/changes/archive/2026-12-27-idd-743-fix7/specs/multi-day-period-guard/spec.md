## MODIFIED Requirements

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
