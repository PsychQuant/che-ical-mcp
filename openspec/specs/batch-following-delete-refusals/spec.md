# batch-following-delete-refusals Specification

## Purpose

Which rows of `delete_events_batch` with span `future` are refused because `delete_event` refuses the same delete, and how the dry run shows them.

## Requirements

### Requirement: A span future row is refused where delete_event refuses the same delete

A row of `delete_events_batch` with span `future`, by `event_ids` or by date range, whose identifier names an occurrence edited on its own (it has a `/RID=` part) SHALL be refused where `delete_event` with span `future` through that identifier is refused: when the `/RID=` digits of a timed occurrence with no time zone of its own read as two different instants on this Mac, and when the occurrence comes first in its series by its original date and was edited to start after another occurrence. The refused row SHALL be a failed row whose text says why and ends `This row deleted nothing.`; the other rows SHALL go on, and a refused row SHALL NOT count as having removed later occurrences.

The refusals SHALL be read before the call removes anything, in the dry run as in the real call. By `event_ids` the refusal comes before the answer that an earlier row reaches the occurrence. By date range a row that an earlier row of the call removed SHALL be counted in `already_removed`, not refused, and the dry run SHALL show the refusal on the rows the real call refuses and SHALL leave them out of `deletions`. That dry run takes a row through the series' own identifier as going ahead, as it did before; where the real call refuses such a row, because an occurrence before it was edited on its own, a refusal after it is not shown. The limit on the number of deletions counts the listed rows before these refusals. An identifier with a `/RID=` part that reads back with recurrence rules of its own, not seen on iCloud, is checked on the occurrence found for the row's date, when its turn comes, and the dry run does not show it. Span `this` and span `all` are not changed by this requirement.

#### Scenario: A row through an occurrence edited on its own

- **WHEN** `delete_events_batch` runs with span `future` and one of its rows names an occurrence whose delete `delete_event` refuses
- **THEN** that row fails with the refusal in the dry run and in the real call, and the rest of the call goes on

##### Example: rows by event_ids

- **GIVEN** a weekly series whose second and fourth occurrence were edited on their own
- **WHEN** both are named with span `future`, and the `/RID=` of one of them reads two ways
- **THEN** that one is refused and the other deletes, in either order of the two cases, and no row is shown or counted as covered

##### Example: rows by date range

- **GIVEN** the same series, both `/RID=` reading two ways
- **WHEN** the range lists only those two
- **THEN** both rows are refused, `deletions` is 0 and nothing is deleted
