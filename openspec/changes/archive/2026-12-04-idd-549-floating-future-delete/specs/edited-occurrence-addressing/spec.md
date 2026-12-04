## MODIFIED Requirements

### Requirement: Span future refusals say what the identifier takes

For `update_event` with span `future`, the refusal SHALL give the occurrence's identifier where it may be echoed (otherwise it points to `list_events`), SHALL NOT say that a span `future` call through that identifier takes the fields of the refused call, and SHALL name the other way with the route the refusal for span `future` through an occurrence's own identifier uses, followed by that refusal's ending (if that identifier is refused, the shape has no tested way) and its sentence on the fields that way leaves out, all read from the same constants so the texts cannot differ. For `delete_event` with span `future`, the refusal SHALL say that the delete through that identifier starts at the occurrence's original date and that this delete cannot be undone. The span of the call SHALL reach the text builder at each caller that takes both spans. In a timed series with no time zone the update text SHALL name no route: in place of that other way it SHALL give the sentence of the next paragraph.

A span `future` call through the identifier of an edited occurrence starts at that occurrence's original date, not at the day it starts on now. This server does not read that date. Every span `future` text, with one occurrence or several, SHALL say so and SHALL give both directions without the original date: when that date is before the requested day, occurrences of the series before the requested day are written (deleted) too; when it is after, the occurrences between the requested day and that date are not reached. It SHALL cite what was measured, without dates: on iCloud, an update of a title and a delete through an occurrence moved later and through one moved earlier, and an update of a title through one moved later in a series with no time zone.

Every span `future` text SHALL also say, whatever the occurrence: where the store recorded that occurrence at another time of day than the series, a span `future` update through its identifier moved the later occurrences of the series to another day (#550), and the update text SHALL add that span `this` on that occurrence is the tested way; the delete text SHALL say instead what #550 measured for a delete: that occurrence and the later ones were removed, and an occurrence the rule shows on its day stayed.

In a timed series with no time zone, the delete refusal SHALL say that the delete through that identifier starts at that occurrence's original date and that what it deletes from there in such a series was not measured, and SHALL add that `delete_event` refuses that call for a timed occurrence with no time zone of its own wherever this Mac's offset from UTC is not 0 at that occurrence's original time, naming #549 and what it measured on iCloud (for an occurrence edited in place and one moved later, that call answered `deleted` while the occurrence itself stayed), that names `delete_event` with span `this` for that occurrence only and Calendar for the series or the part of it from an occurrence on, and that at offset 0 this check does not refuse that call and what the call does there was not measured. That sentence SHALL NOT be in any other refusal text, nor in the refusal of any other series. The update text of such a series SHALL be the one of a series with a zone, except that in place of the other way (the route through the series' identifier) it SHALL give one sentence after the measured rows: that the call is refused for a timed occurrence with no time zone of its own wherever this Mac's offset from UTC is not 0 at that occurrence's original time, naming #550, that names `update_event` with span `this` for that occurrence only (span `this` takes no recurrence rule, `calendar_name` or `all_day` there) and Calendar for the series or the part of it from an occurrence on, and that at offset 0 this check does not refuse that call and what the call does there was not measured; the sentence of #550 follows it.

#### Scenario: The span of the call selects the text

- **GIVEN** an edited occurrence that starts on the requested day
- **WHEN** the call was made with span `future`
- **THEN** the span `future` text is answered, and the span `this` instruction (pass it as `event_id` and leave `occurrence_date` out) is not in it

##### Example: Update with span future

- **GIVEN** the match `S/RID=819511200` that starts on 2026-12-21 in `Asia/Taipei`
- **WHEN** the text for `update_event` with span `future` is built
- **THEN** after `Its identifier is S/RID=819511200.` it holds `With span 'future' through that identifier a call takes only some fields, and that call answers which. Such a call starts at that occurrence's original date. This server does not read that date: when it is before 2026-12-21, occurrences of the series before 2026-12-21 are written too; when it is after 2026-12-21, the occurrences between 2026-12-21 and that date are not reached. Measured on iCloud with a title, through an occurrence moved later and one moved earlier, and through one moved later in a series with no time zone.`, then the sentence of #550, then `For the rest: use span 'this' on that occurrence, and ` and the shared sentence about the next occurrence that was not edited on its own, and ends with `Nothing was written.`

##### Example: Delete with span future

- **GIVEN** the same match
- **WHEN** the text for `delete_event` with span `future` is built
- **THEN** it holds `delete_event with span 'future' through that identifier, where that call allows it, deletes the series from that occurrence's original date on. This server does not read that date: when it is before 2026-12-21, occurrences of the series before 2026-12-21 are deleted too; when it is after 2026-12-21, the occurrences between 2026-12-21 and that date are not reached. Measured on iCloud, through an occurrence moved later and one moved earlier.`, then the sentence of #550 for a delete, and ends `That delete cannot be undone. Nothing was deleted.`

##### Example: Moved later with span future

- **GIVEN** `S/RID=819511200` that now starts at 2026-12-29T10:00:00+08:00, requested by 2026-12-29
- **WHEN** the span `future` texts are built
- **THEN** they are the texts above with 2026-12-29 as the requested day, and they hold no other date

##### Example: Both directions with span future

- **GIVEN** one occurrence, and two, that start on 2026-12-29, in a series with a zone and in one with none
- **WHEN** the texts of every call are built
- **THEN** the span `future` update and delete texts each hold the sentence of both directions once and `original date` once, and the span `this` texts and the move row hold neither

##### Example: The sentence of #550

- **GIVEN** one occurrence, and two, in a series with a zone and in one with none
- **WHEN** the span `future` texts are built
- **THEN** the update text holds `Where the store recorded that occurrence at another time of day than the series, a span 'future' update through its identifier moved the later occurrences of the series to another day (#550); span 'this' on that occurrence is the tested way.` once, followed by `For the rest:` in a series with a zone (in a series with no time zone it is followed by `Nothing was written.`, the route being replaced, see the Example "Update in a series with no time zone"), the delete text holds `Where the store recorded that occurrence at another time of day than the series, a span 'future' delete through its identifier removed that occurrence and the later ones, and an occurrence the rule shows on its day stayed (#550).` once, followed by `That delete cannot be undone.`, and no span `this` text or move row names #550

##### Example: Several with span future

- **GIVEN** the two matches of the example "Two for one day"
- **WHEN** the span `future` texts are built
- **THEN** they hold the same sentences as for one occurrence, with `through one of those identifiers` in place of `through that identifier`

##### Example: Delete in a series with no time zone

- **GIVEN** a series with no time zone, host `Asia/Taipei`, and `S/RID=819835200` that starts at 2026-12-26T20:00:00+08:00, requested by 2026-12-26
- **WHEN** the span `future` delete text is built
- **THEN** it holds `starts at that occurrence's original date; what it deletes from there in a timed series with no time zone was not measured.`, the sentence of both directions, `Measured on iCloud, through an occurrence moved later and one moved earlier. In a timed series with no time zone, that call is refused for a timed occurrence with no time zone of its own wherever this Mac's offset from UTC is not 0 at that occurrence's original time, as its /RID= then reads as two different times (#549: measured on iCloud for an occurrence edited in place and for one moved later, that call answered deleted while that occurrence itself stayed); to delete that occurrence only, use delete_event with span 'this' through its identifier, and to delete the series, or the part of it from an occurrence on, use Calendar. At offset 0 this check does not refuse that call, and what that call does there was not measured.`, the sentence of #550 for a delete, and ends `That delete cannot be undone. Nothing was deleted.`; no text of an all-day series or of a series with a zone names #549

##### Example: Update in a series with no time zone

- **GIVEN** the same series and occurrence, requested by 2026-12-26
- **WHEN** the span `future` update text is built
- **THEN** it equals the text built for a series in `Asia/Taipei` with the same occurrence and day (true when #549 was archived; #550, archived in the same PR, made the update text of such a series differ, and the living spec holds the current Example)

## ADDED Requirements

### Requirement: A span future delete through an occurrence whose recurrence ID reads two ways is refused

When a delete with span `future` would remove an occurrence edited on its own (`delete_event` through its own identifier, `delete_event` span `all` through a series' identifier that goes through its first occurrence (#428), and a `delete_events_batch` span `all` row that does so (#436), dry run included), the server SHALL refuse it before anything is read for the undo record or removed, and SHALL delete nothing, when that occurrence is timed, has no time zone of its own, carries `/RID=` digits in its identifier or external identifier, and those digits read as an instant and as the slot's wall-clock time written as UTC (#539) give two different instants in this Mac's zone (#549, the rule of #557). Where that occurrence is all-day, has a time zone of its own, has no `/RID=` digits, or this Mac's offset is 0 at that instant, this check SHALL NOT refuse the delete. The check SHALL read the object the delete would remove: with `occurrence_date`, the occurrence that date selects; an object with recurrence rules of its own and no `occurrence_date` SHALL get the answer that asks for `occurrence_date`, as on `main`, and nothing SHALL be removed. A verify r6 refusal of the same delete SHALL be answered first.

The refusal SHALL name #549 and what it measured, SHALL name `delete_event` with span `this` for that occurrence only, saying that an undo brings it back as a one-off event, and Calendar for the series or the part of it from an occurrence on, SHALL give no route through the series' identifier and no date the caller would have to work out, and SHALL end `Nothing was deleted.` Reached through a series' identifier with span `all` (#428, #436), the refusal SHALL instead say which occurrence it goes through (the series' first occurrence, or the earliest one left after the first was deleted), SHALL name `delete_event` with span `this` for one occurrence (through its own identifier for one edited on its own, through the series' identifier with its `occurrence_date` for the others), also on a `delete_events_batch` row, which takes no `occurrence_date`, saying that an undo brings it back as a one-off event, and Calendar for the series, SHALL NOT offer span `all` through the series' identifier again, and a `delete_events_batch` row SHALL end `This row deleted nothing.`; on that route an occurrence with recurrence rules of its own SHALL get that route's rules text first, the row being refused either way.

#### Scenario: The measured shape

- **GIVEN** an occurrence of a timed series with no time zone, edited on its own, whose identifier ends in `/RID=` digits
- **WHEN** `delete_event` with span `future` is called through that identifier on a Mac whose offset at that instant is not 0
- **THEN** the call is refused and nothing is deleted

##### Example: A span future delete whose recurrence ID reads two ways

- **GIVEN** `S/RID=819223200` (18:00 on 2026-12-17 written as UTC), timed, with no time zone of its own
- **WHEN** the refusal is read on a Mac in `Asia/Taipei`, in `UTC`, and in `Europe/London`; and with the zone `Asia/Taipei` of its own; and all-day
- **THEN** it is refused in `Asia/Taipei`, and not in `UTC` or in `Europe/London` (offset 0 in December), nor with a zone of its own, nor all-day; in `Europe/London` a `/RID=` in July (offset +01:00) is refused

#### Scenario: Row 4 of the measurement goes ahead

- **GIVEN** the same occurrence in a series with a time zone, whose occurrence reads back with that zone
- **WHEN** the same delete is called
- **THEN** it goes ahead as before
