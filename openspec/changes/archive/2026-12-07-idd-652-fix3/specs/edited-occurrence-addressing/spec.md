## MODIFIED Requirements

### Requirement: Span future refusals say what the identifier takes

For `update_event` with span `future`, the refusal SHALL give the occurrence's identifier where it may be echoed (otherwise it points to `list_events`), SHALL NOT say that a span `future` call through that identifier takes the fields of the refused call, and SHALL name the other way with the route the refusal for span `future` through an occurrence's own identifier uses, followed by that refusal's ending (if that identifier is refused, the shape has no tested way) and its sentence on the fields that way leaves out, all read from the same constants so the texts cannot differ. For `delete_event` with span `future`, the refusal SHALL say that the delete through that identifier starts at the occurrence's original date and that this delete cannot be undone. The span of the call SHALL reach the text builder at each caller that takes both spans. In a timed series with no time zone the update text SHALL name no route: in place of that other way it SHALL give the sentence of the next paragraph.

A span `future` call through the identifier of an edited occurrence starts at that occurrence's original date, not at the day it starts on now. This server does not read that date. Every span `future` text, with one occurrence or several, SHALL say so and SHALL give both directions without the original date: when that date is before the requested day, occurrences of the series before the requested day are written (deleted) too; when it is after, the occurrences between the requested day and that date are not reached. It SHALL cite what was measured, without dates: on iCloud, an update of a title and a delete through an occurrence moved later and through one moved earlier, and an update of a title through one moved later in a series with no time zone.

Every span `future` text SHALL also say, whatever the occurrence: where the store recorded that occurrence at another time of day than the series, a span `future` update through its identifier moved the later occurrences of the series to another day (#550), and the update text SHALL add that span `this` on that occurrence is the tested way; the delete text SHALL say instead what #550 measured for a delete: that occurrence and the later ones were removed, and an occurrence the rule shows on its day stayed.

In a timed series with no time zone, the delete refusal SHALL say that the delete through that identifier starts at that occurrence's original date and that what it deletes from there in such a series was not measured, and SHALL add that `delete_event` refuses that call for a timed occurrence with no time zone of its own when the occurrence the call would remove carries `/RID=` digits at the end of its identifier or external identifier that, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac (which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0), and that without such digits this check does not refuse it, naming #549 and what it measured on iCloud (for an occurrence edited in place and one moved later, that call answered `deleted` while the occurrence itself stayed), that names `delete_event` with span `this` for that occurrence only and Calendar for the series or the part of it from an occurrence on, and that where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call and what the call does there was not measured. That sentence SHALL NOT be in any other refusal text, nor in the refusal of any other series. The update text of such a series SHALL be the one of a series with a zone, except that in place of the other way (the route through the series' identifier) it SHALL give one passage after the measured rows: that the call is refused for a timed occurrence with no time zone of its own when the occurrence the call would save carries `/RID=` digits at the end of its identifier or external identifier that, read in the same two ways, give two different instants on this Mac (which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0), naming #550, and that without such digits this check does not refuse it, that names `update_event` with span `this` for that occurrence only, saying that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, and that it does not repeat the routes the answers for a rule and for a `calendar_name` give, as neither was measured for such an occurrence (the first goes through the series' identifier; the second, within one account, copies the occurrence out of the series as a single event, and across accounts gives routes for the whole series), naming no route for those and giving no call with a date, and Calendar for the series or the part of it from an occurrence on, and that where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call and what the call does there was not measured; the sentence of #550 follows it.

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
- **THEN** it holds `starts at that occurrence's original date; what it deletes from there in a timed series with no time zone was not measured.`, the sentence of both directions, `Measured on iCloud, through an occurrence moved later and one moved earlier. In a timed series with no time zone, that call is refused for a timed occurrence with no time zone of its own when the occurrence that call would remove carries /RID= digits at the end of its identifier or external identifier and those digits, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#549: measured on iCloud for an occurrence edited in place and for one moved later, that call answered deleted while that occurrence itself stayed); without such digits this check does not refuse it. To delete that occurrence only, use delete_event with span 'this' through its identifier, and to delete the series, or the part of it from an occurrence on, use Calendar. Where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call, and what that call does there was not measured.`, the sentence of #550 for a delete, and ends `That delete cannot be undone. Nothing was deleted.`; no text of an all-day series or of a series with a zone names #549

##### Example: Update in a series with no time zone

- **GIVEN** the same series and occurrence, requested by 2026-12-26
- **WHEN** the span `future` update text is built
- **THEN** it is the text built for a series in `Asia/Taipei` with the same occurrence and day, except that `In a timed series with no time zone, that call is refused for a timed occurrence with no time zone of its own when the occurrence that call would save carries /RID= digits at the end of its identifier or external identifier and those digits, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#550); without such digits this check does not refuse it. To change that occurrence only, use update_event with span 'this' through its identifier; where the store reports that occurrence as edited on its own, span 'this' there refuses a recurrence rule or clear_recurrence, making that timed occurrence all-day (#564), and a calendar_name other than its current calendar, each with an answer of its own, and this text does not repeat the routes the answers for a rule and for a calendar_name give, as neither was measured for an occurrence whose /RID= reads two ways: the first goes through the series' identifier, and the second, within one account, copies that occurrence out of the series as a single event (across accounts it gives routes for the whole series). To change the series, or the part of it from an occurrence on, use Calendar. Where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call, and what that call does there was not measured.` follows the measured rows, the sentence of #550 follows it, and the text then ends `Nothing was written.` with no `For the rest:`; the text of an all-day series does not hold that sentence

### Requirement: A span future delete through an occurrence whose recurrence ID reads two ways is refused

When a delete with span `future` would remove an occurrence edited on its own (`delete_event` through its own identifier, `delete_event` span `all` through a series' identifier that goes through its first occurrence (#428), and a `delete_events_batch` span `all` row that does so (#436), dry run included), the server SHALL refuse it before anything is read for the undo record or removed, and SHALL delete nothing, when that occurrence is timed, has no time zone of its own, carries `/RID=` digits in its identifier or external identifier, and those digits read as an instant and as the slot's wall-clock time written as UTC (#539) give two different instants in this Mac's zone (#549, the rule of #557). Where that occurrence is all-day, has a time zone of its own, has no `/RID=` digits, or those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check SHALL NOT refuse the delete. The check SHALL read the object the delete would remove: with `occurrence_date`, the occurrence that date selects; an object with recurrence rules of its own and no `occurrence_date` SHALL get the answer that asks for `occurrence_date`, as on `main`, and nothing SHALL be removed. A verify r6 refusal of the same delete SHALL be answered first.

The refusal SHALL name #549 and what it measured, SHALL name `delete_event` with span `this` for that occurrence only, saying that an undo brings it back as a one-off event, and Calendar for the series or the part of it from an occurrence on, SHALL give no route through the series' identifier and no date the caller would have to work out, and SHALL end `Nothing was deleted.` Reached through a series' identifier with span `all` (#428, #436), the refusal SHALL instead say which occurrence it goes through (the series' first occurrence, or the earliest one left after the first was deleted), SHALL name `delete_event` with span `this` for one occurrence (through its own identifier for one edited on its own, through the series' identifier with its `occurrence_date` for the others), also on a `delete_events_batch` row, which takes no `occurrence_date`, saying that an undo brings it back as a one-off event, and Calendar for the series, SHALL NOT offer span `all` through the series' identifier again, and a `delete_events_batch` row SHALL end `This row deleted nothing.`; on that route an occurrence with recurrence rules of its own SHALL get that route's rules text first, the row being refused either way.

#### Scenario: The measured shape

- **GIVEN** an occurrence of a timed series with no time zone, edited on its own, whose identifier ends in `/RID=` digits
- **WHEN** `delete_event` with span `future` is called through that identifier on a Mac where those digits read as two different instants (as in `Asia/Taipei`)
- **THEN** the call is refused and nothing is deleted

##### Example: A span future delete whose recurrence ID reads two ways

- **GIVEN** `S/RID=819223200` (18:00 on 2026-12-17 written as UTC), timed, with no time zone of its own
- **WHEN** the refusal is read on a Mac in `Asia/Taipei`, in `UTC`, and in `Europe/London`; and with the zone `Asia/Taipei` of its own; and all-day
- **THEN** it is refused in `Asia/Taipei`, and not in `UTC` or in `Europe/London` (offset 0 in December), nor with a zone of its own, nor all-day; in `Europe/London` a `/RID=` in July (offset +01:00) is refused

#### Scenario: Row 4 of the measurement goes ahead

- **GIVEN** the same occurrence in a series with a time zone, whose occurrence reads back with that zone
- **WHEN** the same delete is called
- **THEN** it goes ahead as before

### Requirement: A span future update through an occurrence whose recurrence ID reads two ways is refused

When `update_event` is called with span `future` (not span `all`) through an identifier that names one occurrence edited on its own, the server SHALL refuse it before anything is assigned or saved (through the resolved object, before the #416 checks read the series; through the occurrence `occurrence_date` selects, after them), and SHALL write nothing, when that occurrence is timed, has no time zone of its own, carries `/RID=` digits in its identifier or external identifier, and those digits read as an instant and as the slot's wall-clock time written as UTC give two different instants in this Mac's zone (#550, the maintainer's decision; the condition of the #549 delete refusal). Where that occurrence is all-day, has a time zone of its own, has no `/RID=` digits, or those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check SHALL NOT refuse the update, which SHALL go on to the checks it took before. The check SHALL read the object the update would save: with `occurrence_date`, the occurrence that date selects; an object with recurrence rules of its own and no `occurrence_date` SHALL get the answer that asks for `occurrence_date`, as on `main`. Span `all` (through the first occurrence's own identifier or the #428 route) SHALL NOT be refused by this check. The #550 release gate SHALL state that order the same way, by whether the resolved object has recurrence rules of its own: with none, before the undo snapshot is built from it; with some, through the occurrence `occurrence_date` selects, after that snapshot and before any field is assigned; it SHALL NOT state the order by the kind of identifier. It SHALL say that its steps that call with span `future` go through the occurrence's own identifier and are designed for the first path, SHALL name which of them this check can refuse and which it does not (the control in a series with a zone), SHALL say that the step with span `all` reaches neither check, and SHALL say that the second path refuses only when `occurrence_date` selects an occurrence reported as edited on its own: a call through the series' identifier with `occurrence_date` takes that path on iCloud and cannot refuse there, as that lookup never selects such an occurrence (#532); an occurrence's own identifier resolving to an object with rules of its own was not seen there; no step covers a refusal on that path.

The refusal SHALL name #550 and what it measured, SHALL name `update_event` with span `this` for that occurrence only, saying that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, and that it does not repeat the routes the answers for a rule and for a `calendar_name` give, as neither was measured for such an occurrence, and Calendar for the series or the part of it from an occurrence on, SHALL give no route through the series' identifier and no date the caller would have to work out, and SHALL end `Nothing was written.`

#### Scenario: The measured identifiers

- **GIVEN** #550's identifiers `S/RID=819223200` and `S/RID=820432800` (18:00 written as UTC), timed, with no time zone of their own
- **WHEN** `update_event` with span `future` is called through either on a Mac in `Asia/Taipei`
- **THEN** it is refused and nothing is written

##### Example: A span future update whose recurrence ID reads two ways

- **GIVEN** those identifiers on Macs in `Asia/Taipei`, `UTC`, `Europe/London` and `America/Los_Angeles`, with and without a zone of their own, timed and all-day
- **WHEN** the update refusal and the #549 delete refusal are read
- **THEN** each refuses exactly where the other does; with the zone `Asia/Taipei` of its own, and at offset 0, neither does

#### Scenario: An occurrence with a zone of its own goes ahead

- **GIVEN** an edited occurrence that reads back with a time zone of its own
- **WHEN** the same update is called
- **THEN** it goes on as before; telling its digits apart would need placement on the rule's slots (#557)

#### Scenario: The release gate states the order the code makes

- **GIVEN** the #550 section of the release gate
- **WHEN** it gives the order of this refusal
- **THEN** it gives it by whether the resolved object has recurrence rules of its own, not by the kind of identifier

##### Example: The release gate gives the order of the refusal

- **GIVEN** the release gate section of #550 in `.claude/rules/mcp-binary-version-testing.md`, read from its heading to the next
- **WHEN** it is read
- **THEN** it says that the order depends on whether the resolved object has recurrence rules of its own (before the undo snapshot without; with them, `occurrence_date` is required and the occurrence it selects is checked after that snapshot and before any field is assigned), that its span `future` steps go through the occurrence's own identifier and are designed for the first path, which such an occurrence takes on iCloud, which of them this check refuses (steps 2 and 7, and step 4 when the occurrence reads back with no zone) and which it does not (the control, step 5, and step 4 when it reads back with the series' zone), that the span `all` step (6) reaches neither check, and that the second path refuses only when `occurrence_date` selects an occurrence reported as edited on its own, which a call through the series' identifier never does on iCloud (#532), while an occurrence's own identifier resolving to an object with rules was not seen there (Google and Exchange not measured), so no step covers a refusal on it; it holds none of the sentences that put the refusal before the record is read, split the order by the kind of identifier, labelled the second path by source, said every step goes through the occurrence's own identifier, or said the second path itself was not seen on iCloud
