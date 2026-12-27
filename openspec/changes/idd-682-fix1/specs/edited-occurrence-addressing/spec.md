## MODIFIED Requirements

### Requirement: Move row names event_ids and the start day

For a `move_events_batch` row, the refusal SHALL be that row's `error`, SHALL say to pass the occurrence's identifier in `event_ids` with its `occurrence_dates` entry set to the day the occurrence starts, and SHALL NOT name `event_id`, a parameter the tool does not have. That day SHALL be printed in the edited occurrence's own time zone (this Mac's zone for an all-day occurrence or one with no zone), the zone in which the call through that identifier reads the entry (measured on iCloud: the day in the series' zone was answered with no occurrence, the day in the occurrence's zone moved it), and the text SHALL say so when that day differs from the day in the series' zone. Limit: on a Google calendar the zone an edited occurrence reports differed between runs (#548, cause not separated), so whether the printed day is accepted there by a later process was not measured. With several occurrences listed, the text prints no day: it prints each start in the series' zone and says to pass the day the occurrence starts, read in that occurrence's own time zone. In a timed series with no time zone the refusal SHALL be the one of a series with a time zone: the move it gives was measured on iCloud in both. The descriptions of `move_events_batch` and `update_event` SHALL name that move as before, and SHALL NOT say of it, or of the route through the series' identifier that the answer for a recurrence rule gives, that it was not measured. The other rows of the call SHALL go on.

#### Scenario: A row with an edited occurrence fails alone

- **GIVEN** a call with two rows, the first naming a series' identifier and the day of an occurrence edited on its own
- **WHEN** the call runs
- **THEN** the first row reports `success: false` with the refusal as its error, and the second row is moved

##### Example: Move row

- **GIVEN** the match `S/RID=818906400` that starts at 2026-12-21T15:00:00+08:00 in `Asia/Taipei`, requested by 2026-12-21
- **WHEN** the row text is built
- **THEN** it holds `pass it in event_ids, with its occurrence_dates entry set to 2026-12-21, the day it starts.` and ends with `Nothing was moved.`

##### Example: Own zone day in the move row

- **GIVEN** series `S` in `Asia/Taipei`, and `S/RID=819511200` that starts at 2026-12-21T08:00:00+08:00 and has the zone `America/Los_Angeles` of its own (2026-12-20 there)
- **WHEN** the row text is built for the requested day 2026-12-21
- **THEN** it holds `with its occurrence_dates entry set to 2026-12-20, the day it starts (the day in that occurrence's own time zone).`, and the update and delete texts for the same match hold no `2026-12-20`

##### Example: Move row in a series with no time zone

- **GIVEN** a series with no time zone, host `Asia/Taipei`, the match `S/RID=819511200` that starts at 2026-12-21T10:00:00+08:00, and the two matches of the example "Two for one day"
- **WHEN** the row text is built for the requested day 2026-12-21 with one match and with both, and again for a series in `Asia/Taipei`
- **THEN** in the series with no time zone each text is the one of the series in `Asia/Taipei`, and no text holds `this move was not measured`

##### Example: the descriptions and the measured routes

- **GIVEN** the descriptions of `move_events_batch` and `update_event`
- **WHEN** a client lists the tools
- **THEN** neither says that a route was not measured for an occurrence whose recurrence ID reads two ways, and `update_event` names both routes: through the series' identifier, and `move_events_batch` with span `this`

