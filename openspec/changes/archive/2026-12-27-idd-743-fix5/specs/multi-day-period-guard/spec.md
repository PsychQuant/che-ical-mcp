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

- **WHEN** the start is not at midnight and the end reads one second before the start's clock, days later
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

- **WHEN** both ends read 00:00 as written, not in the read zone, and no whole day lies between the two dates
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
