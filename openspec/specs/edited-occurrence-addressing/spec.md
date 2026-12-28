# edited-occurrence-addressing Specification

## Purpose

What `update_event`, `delete_event` and `move_events_batch` answer when a recurring series' identifier and a day name an occurrence that was edited on its own, which has an identifier of its own and is no longer reached through the series' identifier. The answer gives that identifier and writes nothing, so a caller is not told that a visible occurrence does not exist.

## Requirements

### Requirement: Series identifier and day do not address an edited occurrence

The occurrence lookup by a series' identifier and a day SHALL stay as it is: it resolves the occurrence that starts on that day and is still addressed by the series' identifier. When that lookup resolves nothing in `update_event` or `delete_event` (span `this` or `future` with `occurrence_date`) or in `move_events_batch` (span `this` with an occurrence date), the call SHALL look for occurrences of that series that were edited on their own and start on the requested day.

The search SHALL read only the events of the requested day's window, the window the lookup enumerates. It SHALL take an event only when its identifier is the series' identifier followed by `/RID=` (the exact series part, so a longer identifier that begins with the same characters is not taken) and it starts on the requested day: in the series' zone, in this Mac's zone for a series with no time zone, and in this Mac's zone for an all-day occurrence. Of each event the search SHALL read its identifier, its all-day state, its start and its own time zone, and nothing else: it SHALL NOT read the digits after `/RID=` as a date, an occurrence date, an external identifier or whether the event is detached, and it SHALL NOT list the series. An edited occurrence whose identifier equals the series' identifier, or does not begin with the series' identifier followed by `/RID=` (one tied to its series by the external identifier only), SHALL NOT be found; no such source was measured. The search reads nothing after `/RID=`: that what follows it is ASCII digits is the echo check's rule (requirement "Identifier echoed only in a known shape"), not the search's, so an event taken with another suffix is still found and only its identifier is not echoed. On iCloud and on Google through EventKit, every occurrence edited on its own that was read had an identifier of the series' identifier followed by `/RID=` and digits, an edited occurrence of a series whose first occurrence was deleted included; a slot before 2001 would give a negative number after `/RID=`, which the echo check does not echo, and none was read on a device.

An occurrence that was moved off the requested day SHALL NOT be selected through the series' identifier and that day, as before this capability: the call answers for what starts on that day (an occurrence of the series that is still addressed by the series' identifier, the refusal below for an edited one that starts there, or not found when nothing of the series does), and `list_events` shows the moved occurrence under its own identifier.

When exactly one such occurrence is found, the call SHALL be refused, SHALL write nothing, and the refusal SHALL say that an occurrence of this series that starts on the requested day was edited on its own, so the series' identifier and that day do not address it, and SHALL give that occurrence's identifier, the one `list_events` shows, where the identifier may be echoed (requirement "Identifier echoed only in a known shape"; otherwise the refusal points to `list_events`). In `update_event` and `delete_event` with span `this` the refusal SHALL say to pass that identifier as `event_id` (where it is not echoed, the id `list_events` shows for it) and to leave `occurrence_date` out; that retry of `update_event` or `delete_event` was measured on iCloud, where an occurrence edited on its own reports no recurrence rule of its own (where one does, the call asks for `occurrence_date`), and not on Google or Exchange. A move row's refusal SHALL say instead to pass the identifier (or the id `list_events` shows) in `event_ids` with its `occurrence_dates` entry set to the day it starts (requirement "Move row names event_ids and the start day"). No refusal SHALL print or imply an original date, or say that an occurrence was on the requested day: every date in it is the requested day, the start of a listed occurrence, or, in a move row, the day a listed occurrence starts in its own time zone (requirement "Move row names event_ids and the start day"). The refusal of `delete_event` SHALL end by saying that nothing was deleted, the others that nothing was written or moved.

The search SHALL run only after the lookup resolved nothing, and before anything is assigned, saved or removed.

#### Scenario: An occurrence edited in place is pointed to by its identifier

- **GIVEN** a weekly series whose occurrence of one day was edited on its own (its title changed) and still starts on that day
- **WHEN** `update_event` or `delete_event` is called with the series' identifier, span `this` and that day as `occurrence_date`
- **THEN** the call is refused, nothing is written, and the refusal gives the occurrence's own identifier and says to pass it as `event_id` without `occurrence_date`

##### Example: Edited in place

- **GIVEN** series `S`, read in `Asia/Taipei`, and an edited occurrence `S/RID=819511200` that starts at 2026-12-21T10:00:00+08:00
- **WHEN** the refusal for `update_event`, span `this`, requested day 2026-12-21 is built
- **THEN** the text is `An occurrence of this series that starts on 2026-12-21 was edited on its own, so the series' identifier and that day do not address it. Its identifier is S/RID=819511200: pass it as event_id and leave occurrence_date out. Nothing was written.`; for `delete_event` it ends with `Nothing was deleted.`

#### Scenario: An occurrence moved to another day is found only by the day it starts on

- **GIVEN** an occurrence edited on its own that was moved to start two days after its own day, and no other occurrence of the series starts on its own day
- **WHEN** the series' identifier is passed with the day it was moved off, and then with the day it starts on
- **THEN** the first answer is not found with the requested day as a date, and the second is the refusal with its identifier

##### Example: Moved off the day

- **GIVEN** series `S` in `Asia/Taipei`, and `S/RID=819511200` that now starts at 2026-12-23T08:00:00+08:00, on a host in `Asia/Taipei`, `America/Los_Angeles` or `UTC`
- **WHEN** the edited occurrences are collected for 2026-12-21 and for 2026-12-23
- **THEN** none comes back for 2026-12-21, even when the day's events held the occurrence, so `update_event`, `delete_event` and a move row answer not found (`S (no occurrence on 2026-12-21)` for the first two); one comes back for 2026-12-23

#### Scenario: A plain occurrence that starts on the day is resolved as before

- **GIVEN** a day on which an occurrence still addressed by the series' identifier starts, and onto which an edited occurrence was moved as well
- **WHEN** the series' identifier and that day are passed
- **THEN** the plain occurrence is resolved and written to as before, and no refusal is built

##### Example: A plain occurrence still resolves

- **GIVEN** the source of `updateEvent`, `deleteEvent` and `moveEvent`
- **WHEN** the branch that handles the lookup is read
- **THEN** the search for edited occurrences is called only inside the branch taken when `findOccurrence` returned nothing, before the not-found throw, and `findOccurrence` still tests an event through `FutureDeletionCoverage.isRequested`

#### Scenario: No slot is read

- **GIVEN** edited occurrences whose `/RID=` digits name another day than the one they start on: a series with no time zone (wall time read as UTC), a series that got its time zone after its occurrences were edited, an all-day series
- **WHEN** the series' identifier is passed with the day the digits name
- **THEN** the answer is not found, and no occurrence is named

##### Example: No slot is read

- **GIVEN** series `S` at Thursdays 20:00 in `Asia/Taipei` (and the same series with no time zone, on a Taipei host), the occurrence `S/RID=819230400` that starts at 2026-12-17T20:00:00+08:00 and `S/RID=820440000` that starts at 2027-01-02T20:00:00+08:00, both in the day's events
- **WHEN** the edited occurrences are collected for 2026-12-18, 2027-01-01, 2026-12-31, 2026-12-17 and 2027-01-02, on hosts in `Asia/Taipei`, `America/Los_Angeles` and `UTC`
- **THEN** none comes back for the first three days, `S/RID=819230400` alone for 2026-12-17 and `S/RID=820440000` alone for 2027-01-02; an identifier with any digits is matched by its start alone, and every text for 2027-01-02 holds no date but `2027-01-02`

##### Example: The search reads no slot

- **GIVEN** the source of `EditedOccurrenceAddress` and of the manager functions the search runs
- **WHEN** they are read with comments stripped
- **THEN** a reading is built from the event's identifier, all-day state, start and time zone only; the source holds no reading of an occurrence date, an external identifier, `isDetached` or a number from the identifier; the only code past the `/RID=` marker is the echo's check that the digits are ASCII digits; and no series listing is called

#### Scenario: A timed series with no time zone is matched by start only

- **GIVEN** a weekly series with no time zone at 20:00 wall time on Thursdays, whose occurrence of one Thursday was moved to the Saturday after it, on a host in `Asia/Taipei`
- **WHEN** the series' identifier is passed with the Friday between them, with the Thursday, and with the Saturday
- **THEN** the answer is not found for the Friday and the Thursday, and the refusal for the Saturday names that occurrence

##### Example: Floating series by start only

- **GIVEN** series `S` with no time zone, host `Asia/Taipei`, and `S/RID=819835200` (2026-12-24T20:00:00Z, the wall time of the Thursday slot read as UTC) that now starts at 2026-12-26T20:00:00+08:00
- **WHEN** the edited occurrences are collected for Friday 2026-12-25, for Thursday 2026-12-24 and for Saturday 2026-12-26
- **THEN** none comes back for Friday and none for Thursday; for Saturday one comes back, and its move row text is `An occurrence of this series that starts on 2026-12-26 was edited on its own, so the series' identifier and that day do not address it. Its identifier is S/RID=819835200: pass it in event_ids, with its occurrence_dates entry set to 2026-12-26, the day it starts. In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways. Nothing was moved.`

#### Scenario: No text prints an original date

- **GIVEN** one or two edited occurrences that start on the requested day, in a series with a zone and in one with none
- **WHEN** the text of each call is built
- **THEN** no text holds `was on that day`, `had on`, `original date is`, a date after `original date`, `now starts`, `starts now` or `no longer address`, and every date in it is the requested day (a move row may also print the day the occurrence starts in its own time zone, example "Own zone day in the move row")

##### Example: No original date in any text

- **GIVEN** `S/RID=819511200` starting at 2026-12-21T10:00:00+08:00 and `S/RID=818906400` starting at 2026-12-21T15:00:00+08:00, requested by 2026-12-21
- **WHEN** the five texts are built for each one alone and for both
- **THEN** the only date in each is `2026-12-21`, and `2026-12-14` is in none


<!-- @trace
source: idd-docs-verify-leftovers
updated: 2026-11-18
code:
  - README_zh-TW.md
  - README.md
  - CHANGELOG.md
-->


<!-- @trace
source: idd-574-docs-leftovers
updated: 2026-12-03
code:
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHistoryTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - README.md
  - Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift
  - scripts/build-mcpb.sh
  - Sources/CheICalMCP/EventKit/MoveByCopyUndo.swift
  - CHANGELOG.md
  - mcpb/manifest.json
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHandlerTests.swift
  - Tests/CheICalMCPTests/ReleaseProcedureDocsTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressWiringTests.swift
-->

---
### Requirement: Several edited occurrences are all listed

When two or more occurrences of the series that were edited on their own start on the requested day, the refusal SHALL list each of them with its identifier and its start, in the order of their starts, SHALL NOT pick one, and the call SHALL write nothing. An occurrence held twice by the day's events SHALL be listed once.

#### Scenario: One occurrence edited in place and one moved onto the day

- **GIVEN** an edited occurrence that starts on the requested day and another one moved onto that day
- **WHEN** the series' identifier and that day are passed
- **THEN** the refusal lists both identifiers with their starts, and nothing is written

##### Example: Two for one day

- **GIVEN** series `S` in `Asia/Taipei`, `S/RID=819511200` starting at 2026-12-21T10:00:00+08:00 and `S/RID=818906400` starting at 2026-12-21T15:00:00+08:00
- **WHEN** the matches for 2026-12-21 are collected and the span `this` text is built
- **THEN** two matches come back in start order, and the text starts with `More than one occurrence of this series that was edited on its own starts on 2026-12-21: S/RID=819511200 (starts at 2026-12-21T10:00:00+08:00); S/RID=818906400 (starts at 2026-12-21T15:00:00+08:00).`

---
### Requirement: Span future refusals say what the identifier takes

For `update_event` with span `future`, the refusal SHALL give the occurrence's identifier where it may be echoed (otherwise it points to `list_events`), SHALL NOT say that a span `future` call through that identifier takes the fields of the refused call, and SHALL name the other way with the route the refusal for span `future` through an occurrence's own identifier uses, followed by that refusal's ending (if that identifier is refused, the shape has no tested way) and its sentence on the fields that way leaves out, all read from the same constants so the texts cannot differ. For `delete_event` with span `future`, the refusal SHALL say that the delete through that identifier starts at the occurrence's original date and that this delete cannot be undone. The span of the call SHALL reach the text builder at each caller that takes both spans. In a timed series with no time zone the update text SHALL name no route: in place of that other way it SHALL give the passage that the last paragraph of this requirement describes for the update text.

A span `future` call through the identifier of an edited occurrence starts at that occurrence's original date, not at the day it starts on now. This server does not read that date. Every span `future` text, with one occurrence or several, SHALL say so and SHALL give both directions without the original date: when that date is before the requested day, occurrences of the series before the requested day are written (deleted) too; when it is after, the occurrences between the requested day and that date are not reached. It SHALL cite what was measured, without dates: on iCloud, an update of a title and a delete through an occurrence moved later and through one moved earlier, and an update of a title through one moved later in a series with no time zone.

Every span `future` text SHALL also say, whatever the occurrence: where the store recorded that occurrence at another time of day than the series, a span `future` update through its identifier moved the later occurrences of the series to another day (#550), and the update text SHALL add that span `this` on that occurrence is the tested way; the delete text SHALL say instead what #550 measured for a delete: that occurrence and the later ones were removed, and an occurrence the rule shows on its day stayed.

In a timed series with no time zone, the delete refusal SHALL say that the delete through that identifier starts at that occurrence's original date and that what it deletes from there in such a series was not measured, and SHALL add that `delete_event` refuses that call for a timed occurrence with no time zone of its own when the occurrence the call would remove carries `/RID=` digits at the end of its identifier or external identifier that, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac (which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0), and that without such digits this check does not refuse it, naming #549 and what it measured on iCloud (for an occurrence edited in place and one moved later, that call answered `deleted` while the occurrence itself stayed), that names `delete_event` with span `this` for that occurrence only and Calendar for the series or the part of it from an occurrence on, and that where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call and what the call does there was not measured. That passage SHALL NOT be in any other refusal text, nor in the refusal of any other series. The update text of such a series SHALL be the one of a series with a zone, except that in place of the other way (the route through the series' identifier) it SHALL give one passage after the measured rows: that the call is refused for a timed occurrence with no time zone of its own when the occurrence the call would save carries `/RID=` digits at the end of its identifier or external identifier that, read in the same two ways, give two different instants on this Mac (which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0), naming #550, and that without such digits this check does not refuse it, that names `update_event` with span `this` for that occurrence only, saying that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, and that it does not repeat the routes the answers for a rule and for a `calendar_name` give, as neither was measured for such an occurrence (the first goes through the series' identifier; the second, within one account, copies the occurrence out of the series as a single event, and across accounts gives routes for the whole series), naming no route for those and giving no call with a date, and Calendar for the series or the part of it from an occurrence on, and that where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call and what the call does there was not measured; the sentence of #550 follows it.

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
- **THEN** it is the text built for a series in `Asia/Taipei` with the same occurrence and day, except that `In a timed series with no time zone, that call is refused for a timed occurrence with no time zone of its own when the occurrence that call would save carries /RID= digits at the end of its identifier or external identifier and those digits, read as an instant and as its original wall-clock time written as UTC, give two different instants on this Mac, which is so wherever the wall-clock time those digits give occurs once on this Mac, not skipped or repeated by a daylight-saving change, at an offset from UTC that is not 0 (#550); without such digits this check does not refuse it. To change that occurrence only, use update_event with span 'this' through its identifier; where the store reports that occurrence as edited on its own, span 'this' there refuses a recurrence rule or clear_recurrence, making that timed occurrence all-day (#564), and a calendar_name other than its current calendar, each with an answer of its own, and this text does not repeat the routes the answers for a rule and for a calendar_name give, as neither was measured for an occurrence whose /RID= reads two ways: the first goes through the series' identifier, and the second, within one account, copies that occurrence out of the series as a single event (across accounts it gives routes for the whole series). To change the series, or the part of it from an occurrence on, use Calendar. Where the two readings are one instant, as at offset 0 outside a daylight-saving change, this check does not refuse that call, and what that call does there was not measured.` follows the measured rows, the sentence of #550 follows it, and the text then ends `Nothing was written.` with no `For the rest:`; the text of an all-day series does not hold that passage


<!-- @trace
source: idd-docs-verify-leftovers
updated: 2026-11-18
code:
  - README_zh-TW.md
  - README.md
  - CHANGELOG.md
-->


<!-- @trace
source: idd-574-docs-leftovers
updated: 2026-12-03
code:
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHistoryTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - README.md
  - Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift
  - scripts/build-mcpb.sh
  - Sources/CheICalMCP/EventKit/MoveByCopyUndo.swift
  - CHANGELOG.md
  - mcpb/manifest.json
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHandlerTests.swift
  - Tests/CheICalMCPTests/ReleaseProcedureDocsTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressWiringTests.swift
-->

---
### Requirement: Move row names event_ids and the start day

For a `move_events_batch` row, the refusal SHALL be that row's `error`, SHALL say to pass the occurrence's identifier in `event_ids` with its `occurrence_dates` entry set to the day the occurrence starts, and SHALL NOT name `event_id`, a parameter the tool does not have. That day SHALL be printed in the edited occurrence's own time zone (this Mac's zone for an all-day occurrence or one with no zone), the zone in which the call through that identifier reads the entry (measured on iCloud: the day in the series' zone was answered with no occurrence, the day in the occurrence's zone moved it), and the text SHALL say so when that day differs from the day in the series' zone. Limit: on a Google calendar the zone an edited occurrence reports differed between runs (#548, cause not separated), so whether the printed day is accepted there by a later process was not measured. With several occurrences listed, the text prints no day: it prints each start in the series' zone and says to pass the day the occurrence starts, read in that occurrence's own time zone. In a timed series with no time zone (not an all-day series, and not one with a time zone), the refusal, with one occurrence listed and with several, SHALL end with `In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways.` before `Nothing was moved.`: the move it gives was not measured for such an occurrence, as the update refusal of such a series already says of the same move. That sentence SHALL NOT name a tool, a date, #549, #550 or an original date. The other rows of the call SHALL go on.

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
- **WHEN** the row text is built for the requested day 2026-12-21 with one match and with both, and again for a series in `Asia/Taipei` and for an all-day series
- **THEN** in the series with no time zone each text holds `In a timed series with no time zone, this move was not measured for an occurrence whose /RID= reads two ways. Nothing was moved.` once and ends with it; in the series with a zone and in the all-day series no text holds `this move was not measured`

---
### Requirement: Identifier echoed only in a known shape

A refusal SHALL echo an identifier read from the store only when it is exactly the series' identifier the lookup used, followed by `/RID=` and one or more ASCII digits, every character of it is an ASCII letter, an ASCII digit, or one of `:` `/` `=` `-` `.` `_` and the at sign, and it is at most 200 characters long. The digits SHALL be checked to be ASCII digits and SHALL NOT be read as a date. Otherwise the text SHALL give no identifier and SHALL say to use the id `list_events` shows for the occurrence. The text SHALL NOT hold the event's title, its calendar's name or its account.

#### Scenario: An identifier with other characters is not echoed

- **GIVEN** an edited occurrence whose identifier holds a character outside the allowed list
- **WHEN** the refusal is built
- **THEN** the identifier is not in the text, and the text points to `list_events`

##### Example: Identifier outside the allowed characters

For the series identifier `6F2A:9B1C`:

| Identifier | Echoed |
| ---------- | ------ |
| `6F2A:9B1C/RID=819511200` | yes |
| `OTHER-1` | no |
| `6F2A:9B1C/RID=81951x` | no |
| `6F2A:9B1C/RID=1/RID=2` | no |
| `6F2A:9B1C/RID=` | no |
| the series identifier with a space in it, followed by `/RID=1` | no |
| one of 201 characters | no |

---
### Requirement: Not-found answer prints the local day

When no edited occurrence starts on the requested day, `update_event` and `delete_event` SHALL answer `Event not found: <identifier> (no occurrence on <day>)`, where `<identifier>` is the one the caller passed and `<day>` is the requested day as `yyyy-MM-dd` in the zone the day was read in: the event's zone, or this Mac's when the event has none. The day SHALL NOT be printed as a UTC instant. A `move_events_batch` row SHALL keep its answer `No occurrence of this event falls on occurrence_date.` The same answers SHALL be given, and no identifier SHALL be named, for a day an edited occurrence was moved off when nothing of the series starts on it, and for an edited occurrence whose identifier is not the series' identifier followed by `/RID=`.

#### Scenario: The requested day reads as the caller wrote it

- **GIVEN** a series in `Asia/Taipei` with no occurrence on 2026-12-21
- **WHEN** `update_event` or `delete_event` is called with `occurrence_date` 2026-12-21
- **THEN** the error text ends with `(no occurrence on 2026-12-21)`

##### Example: Local day in the not-found text

- **GIVEN** the requested instant 2026-12-20T16:00:00Z, which is midnight of 2026-12-21 in `Asia/Taipei`, and the identifier `S`
- **WHEN** the not-found detail is built for the zone `Asia/Taipei`
- **THEN** it is `S (no occurrence on 2026-12-21)`


<!-- @trace
source: idd-574-docs-leftovers
updated: 2026-12-03
code:
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/EditedOccurrenceAddress.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHistoryTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - README.md
  - Sources/CheICalMCP/EventKit/DetachedOccurrenceSpan.swift
  - scripts/build-mcpb.sh
  - Sources/CheICalMCP/EventKit/MoveByCopyUndo.swift
  - CHANGELOG.md
  - mcpb/manifest.json
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowHandlerTests.swift
  - Tests/CheICalMCPTests/ReleaseProcedureDocsTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressTests.swift
  - Tests/CheICalMCPTests/EditedOccurrenceAddressWiringTests.swift
-->

---
### Requirement: Refusal reasons stay off stderr

The refusals of this capability SHALL be trusted error messages: their text SHALL reach the caller unchanged, and the handlers SHALL write nothing to stderr for them, so an identifier read from the store does not appear there.

#### Scenario: A refused call writes no stderr line

- **GIVEN** `update_event`, `delete_event` or a `move_events_batch` row whose write is refused with a reason of this capability
- **WHEN** the handler answers
- **THEN** the response carries the reason unchanged and nothing was written to stderr during the call

##### Example: Stderr stays empty

- **GIVEN** a write source that throws `occurrenceAddressRefused` (or `moveRefused` for a move row) with the reason `R`
- **WHEN** the tool call is answered with stderr captured
- **THEN** the answer is `Error: R` (the row's `error` is `R`), and the captured stderr is empty, while an error that is not trusted writes one line through the same capture

---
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

---
### Requirement: A span future update through an occurrence whose recurrence ID reads two ways is refused

When `update_event` is called with span `future` (not span `all`) through an identifier that names one occurrence edited on its own, or with an `occurrence_date` that selects an occurrence reported as edited on its own, the server SHALL refuse it before anything is assigned or saved (through the resolved object, before the #416 checks read the series; through the occurrence `occurrence_date` selects, after them), and SHALL write nothing, when that occurrence is timed, has no time zone of its own, carries `/RID=` digits in its identifier or external identifier, and those digits read as an instant and as the slot's wall-clock time written as UTC give two different instants in this Mac's zone (#550, the maintainer's decision; the condition of the #549 delete refusal). Where that occurrence is all-day, has a time zone of its own, has no `/RID=` digits, or those digits read as one instant both ways (as at offset 0 outside a daylight-saving change), this check SHALL NOT refuse the update, which SHALL go on to the checks it took before. The check SHALL read the object the update would save: with `occurrence_date`, the occurrence that date selects; an object with recurrence rules of its own and no `occurrence_date` SHALL get the answer that asks for `occurrence_date`, as on `main`. Span `all` (through the first occurrence's own identifier or the #428 route) SHALL NOT be refused by this check. The #550 release gate SHALL state that order the same way, by whether the resolved object has recurrence rules of its own: with none, before the undo snapshot is built from it; with some, through the occurrence `occurrence_date` selects, after that snapshot and before any field is assigned; it SHALL NOT state the order by the kind of identifier. It SHALL say that its steps that call with span `future` go through the occurrence's own identifier and are designed for the first path, SHALL name which of them this check can refuse and which it does not (the control in a series with a zone), SHALL say that the step with span `all` reaches neither path of this check, and SHALL say that the second path refuses when `occurrence_date` selects an occurrence reported as edited on its own or when the caller's identifier itself carries `/RID=` (an occurrence's own identifier resolving to an object with rules of its own), in either case only when that occurrence is timed, has no time zone of its own and the `/RID=` digits of its identifier or external identifier read as two different instants (through the series' identifier only its external identifier can carry them, as that lookup selects an event whose identifier is the series' own): a call through the series' identifier with `occurrence_date` takes that path on iCloud and cannot refuse there, as the series' identifier carries no `/RID=` and that lookup never selects such an occurrence (#532); an occurrence's own identifier resolving to an object with rules of its own was not seen there; no step covers a refusal on that path.

The refusal SHALL name #550 and what it measured, SHALL name `update_event` with span `this` for that occurrence only, saying that where the store reports that occurrence as edited on its own span `this` there refuses a recurrence rule or `clear_recurrence`, making that timed occurrence all-day (#564), and a `calendar_name` other than its current calendar, each with an answer of its own, and that it does not repeat the routes the answers for a rule and for a `calendar_name` give, as neither was measured for such an occurrence (the first goes through the series' identifier; the second, within one account, copies the occurrence out of the series as a single event, and across accounts gives routes for the whole series), and Calendar for the series or the part of it from an occurrence on, SHALL give no route through the series' identifier and no date the caller would have to work out, and SHALL end `Nothing was written.` It SHALL NOT name `move_events_batch`: within one account the route the `calendar_name` answer gives needs an `occurrence_dates` day the caller would have to work out (PR #648 r3), which this text does not give; the README and the `update_event` description name that tool with the not-measured caveat and no date (the maintainer's decision on #667, 2026-12-09).

#### Scenario: The measured identifiers

- **GIVEN** #550's identifiers `S/RID=819223200` and `S/RID=820432800` (18:00 written as UTC), timed, with no time zone of their own
- **WHEN** `update_event` with span `future` is called through either on a Mac in `Asia/Taipei`
- **THEN** it is refused and nothing is written

##### Example: A span future update whose recurrence ID reads two ways

- **GIVEN** those identifiers on Macs in `Asia/Taipei`, `UTC`, `Europe/London` and `America/Los_Angeles`, with and without a zone of their own, timed and all-day
- **WHEN** the update refusal and the #549 delete refusal are read
- **THEN** each refuses exactly where the other does; with the zone `Asia/Taipei` of its own, and at offset 0, neither does

#### Scenario: The second path reads the caller's identifier

- **GIVEN** an object with recurrence rules of its own reached through the caller's identifier, and the occurrence `occurrence_date` selects
- **WHEN** `update_event` with span `future` is called
- **THEN** the check reads the caller's identifier and the selected occurrence together: it refuses when either names one occurrence, and only when that occurrence is timed, has no time zone of its own and the `/RID=` digits of its identifier or external identifier read two ways

##### Example: The condition reads the caller's identifier, not the occurrence's external identifier alone

- **GIVEN** an occurrence in the shape the second path selects through the series' identifier `S` (the lookup selects an event whose identifier is the caller's): its identifier is `S` and its external identifier ends in #550's `/RID=819223200`, timed, with no time zone of its own, on a Mac in `Asia/Taipei`
- **WHEN** the update refusal is read through `S` with that occurrence reported as edited on its own, and with it not reported so
- **THEN** the first is refused and the second is not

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
- **THEN** it says that the order depends on whether the resolved object has recurrence rules of its own (before the undo snapshot without; with them, `occurrence_date` is required and the occurrence it selects is checked after that snapshot and before any field is assigned), that its span `future` steps go through the occurrence's own identifier and are designed for the first path, which such an occurrence takes on iCloud, which of them this check refuses (steps 2 and 7, and step 4 when the occurrence reads back with no zone) and which it does not (the control, step 5, and step 4 when it reads back with the series' zone), that the span `all` step (6) reaches neither path of this check, and that the second path refuses when `occurrence_date` selects an occurrence reported as edited on its own or the caller's identifier itself carries `/RID=`, in either case only for a timed occurrence with no time zone of its own whose identifier or external identifier carries `/RID=` digits that read two ways (through the series' identifier, the external identifier); a call through the series' identifier, which carries no `/RID=`, never selects such an occurrence on iCloud (#532), while an occurrence's own identifier resolving to an object with rules was not seen there (Google and Exchange not measured), so no step covers a refusal on it; it holds none of the sentences that put the refusal before the record is read, split the order by the kind of identifier, labelled the second path by source, said every step goes through the occurrence's own identifier, said the second path itself was not seen on iCloud, said the second path refuses only for an occurrence reported as edited on its own, or said the span `all` step reaches neither check

---
### Requirement: One occurrence of a series is told from a one-off event in one way

An event an identifier resolves to SHALL count as one occurrence of a series when the calendar reports it as detached or the identifier carries `/RID=`, whichever holds (#710). This one test SHALL decide, for an occurrence addressed by its own identifier: the refusals of `update_event` for one occurrence (another account, another calendar, a change of the recurrence, all-day on a timed one), whether the undo record of an update is that of an occurrence of a series, whether the undo record of a delete is that of an occurrence, and whether the undo of an update or a move of a one-off event finds an occurrence and writes nothing. The identifier SHALL be the one the event was found by, not the one it reads back: the caller's; for an undo the record's; and for a row of `delete_events_batch` that reaches a series through its first occurrence, because the series' own identifier finds nothing (#436), the identifier of that occurrence, which the server found. The kind of an update's undo record SHALL be decided after the save, from what the calendar reports then. The refusal of a change of the recurrence SHALL say which kind of identifier was used: for one with `/RID=`, that it is one occurrence's, with the series' identifier to use instead, also when an `occurrence_date` came with it. It does not repeat the identifier the caller gave. An event with neither SHALL be treated as before.

#### Scenario: An occurrence with a recurrence part that is not reported as detached

- **WHEN** `update_event` or `delete_event` is called with the identifier of an occurrence that carries `/RID=`, has no rule of its own and is not reported as detached
- **THEN** it is handled as one occurrence of its series, not as a one-off event

##### Example: an identifier with a recurrence part that is not reported as detached

- **GIVEN** the identifiers `S/RID=1000` and `S`, each reported as detached and not
- **WHEN** the test is asked, and its answer is given to the all-day refusal, to the kind of the update's undo record and to the kind of the delete's
- **THEN** all four take `S/RID=1000` as an occurrence both times, and `S` only when it is reported as detached

##### Example: every place that asks uses the one test

- **GIVEN** the source of `updateEvent`, of the undo guard and of the delete records
- **WHEN** it is read
- **THEN** the six decisions of `updateEvent` are made from the test, the last one after the save, each call compared whole; the guard and the two delete records call it, the latter with the identifier the event was found by

##### Example: the delete record asks with the identifier the caller gave

- **GIVEN** an event without a rule of its own that is not reported as detached and reads back no `/RID=`
- **WHEN** the record of its delete is made for the identifier `S/RID=1000`, and for `S`
- **THEN** the first is the record of an occurrence, the second that of a whole event

##### Example: the refusal of a rule change says which kind of identifier was used

- **GIVEN** `S/RID=1000`, reported as detached and not, and `S`
- **WHEN** a rule change is refused
- **THEN** the answer is, whole, the same for the first both times: that the identifier is one occurrence's, and to call with the series `S`; for `S` it says that the rule cannot be changed on one occurrence
