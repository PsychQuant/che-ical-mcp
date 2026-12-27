# batch-following-delete-refusals Specification

## Purpose

Which rows of `delete_events_batch` with span `future` are refused because `delete_event` refuses the same delete, and how the dry run shows them.

## Requirements

### Requirement: A span future row is refused where delete_event refuses the same delete

A row of `delete_events_batch` with span `future`, by `event_ids` or by date range, SHALL be refused where `delete_event` with span `future` through the row's identifier is refused for one of these two reasons:

1. the `/RID=` digits of a timed occurrence with no time zone of its own read as two different instants on this Mac;
2. the occurrence comes first in its series by its original date and was edited to start after another occurrence.

The checks are asked of the event each identifier resolves to, whatever the identifier looks like (an occurrence can carry its `/RID=` in its external identifier alone): the second always, the first when that event has no recurrence rules of its own. By date range, a row whose identifier resolves to an object with recurrence rules (the series' own identifier, or, not seen on iCloud, one with a `/RID=` part) is removed through the occurrence found for the row's date, and that occurrence SHALL be checked for the first reason when the row's turn comes, as `delete_event` checks it.

The refused row SHALL be a failed row whose text says why and ends `This row deleted nothing.`; the other rows SHALL go on, and a refused row SHALL NOT count as having removed later occurrences. When a check cannot be made because the store cannot be read, the row SHALL fail with the error code failed rows carry, as `delete_event` fails, and the error is logged only when the row is answered with it.

Except for that check on an occurrence found by date, the refusals SHALL be read before the call removes anything, in the dry run as in the real call. By `event_ids` the refusal comes before the answer that an earlier row reaches the occurrence. By date range a row that an earlier row of the call removed SHALL be counted in `already_removed`, not refused, and the dry run SHALL show the refusals and SHALL leave the rows it shows as refused out of `deletions`. That dry run takes every row it shows no refusal for as going ahead. When the real call then refuses or fails such a row (an occurrence before it was edited on its own, the occurrence found by date reads two ways, or the identifier no longer resolves), the dry run counts it, and does not show a refusal after it that the row would have made moot. The dry run by date range SHALL need the calendar access the checks need, and fail without it. The limit on the number of deletions counts the listed rows before these refusals.

What span `this` and span `all` delete is not changed by this requirement. The text that refuses a whole-series delete through the identifier of an occurrence edited on its own, the first or a later one, says which calls refuse the span `future` delete; it SHALL name `delete_event` and `delete_events_batch`.

#### Scenario: A row through an occurrence edited on its own

- **WHEN** `delete_events_batch` runs with span `future` and one of its rows names an occurrence whose delete `delete_event` refuses
- **THEN** that row fails with the refusal in the dry run and in the real call, and the rest of the call goes on

##### Example: rows by event_ids

- **GIVEN** a weekly series whose second and fourth occurrence were edited on their own, on a Mac at `+08:00`
- **WHEN** both are named with span `future`, and one of them has no time zone of its own, so that its `/RID=` reads two ways
- **THEN** that one is refused and the other deletes, in either order of the two cases, and no row is shown or counted as covered

##### Example: rows by date range

- **GIVEN** the same series, neither of the two with a time zone of its own
- **WHEN** the range lists only those two
- **THEN** both rows are refused, `deletions` is 0 and nothing is deleted
