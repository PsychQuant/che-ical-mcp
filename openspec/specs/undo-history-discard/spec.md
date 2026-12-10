# undo-history-discard Specification

## Purpose

Allow clients to explicitly abandon a blocked top undo record using stable identity, while preserving older history, redo records and in-flight operation safety. Redo writes again only completions; for a create, delete, update or move it answers with the tool that repeats the operation. That is the intended design (#295), not a missing replay: replaying those writes would be a change to this contract.

## Requirements

### Requirement: Stable history identity
The server SHALL expose an id for each undo history entry, stable across pop and restore. History entries and counts SHALL come from one actor snapshot.

#### Scenario: History entry is retried
- **WHEN** an undo fails and its record is restored
- **THEN** its id equals the previously listed id

---
### Requirement: Explicit top record removal
undo with discard_id SHALL remove only the current top undo record with that id. It SHALL NOT call EventKit, create a redo record, or remove any other record. Omitted discard_id SHALL retain normal undo behavior. A present discard_id SHALL be a nonempty UUID string.

#### Scenario: Dead event above a reminder
- **WHEN** a client passes the listed top event record id as discard_id
- **THEN** that record is removed and the older reminder record is reachable

#### Scenario: Dead reminder above an event
- **WHEN** a client passes the listed top reminder record id as discard_id
- **THEN** that record is removed and the older event record is reachable

#### Scenario: Malformed request
- **WHEN** discard_id is null, a number, boolean, object, empty string or malformed UUID
- **THEN** the request fails without changing either stack

---
### Requirement: Stale and busy protection
The manager SHALL reject removal from an empty stack, removal with a nonmatching id, and removal during an active undo or redo. Failure SHALL leave both stacks unchanged. Normal not-found errors SHALL preserve the history record for retry. The state a recorded operation left SHALL be read back by the item's identifier right after its save, as the undo reads it, so a value the store normalizes on save is recorded as the undo sees it; a change another process makes between the save and that read is recorded as part of that state (#424), a known limit. An undo refused because the item no longer holds the state the recorded operation left SHALL write nothing and SHALL preserve the history record (#236), except in the six discard scenarios below (#204 identity lost, the successor shape of a recurring completion without an occurrence snapshot, the update of a recurring event (not the restorable whole-series update of #263, whose refusals keep the record and whose read-back mismatch after a write discards it), the update or move of a one-off event that repeats at undo time, a span "future" delete in one of the three cases of the scenario "Delete of an occurrence and the following ones", and a calendar operation, #273); no other refusal discards its record. The undo of an `update_event` (except the restorable whole-series update of #263, which never changes the series' calendar and reads no calendar to restore into: a series that is gone is not found, and one without a calendar is refused as such, the record kept) and of a move reads the calendar it restores into before it checks the event (#269): when that calendar is missing, the refusal of the scenario "Calendar to restore into not found" comes first and the record is kept, whatever state the event is in (changed, repeating, a detached occurrence, or not found); the discard of the update or move of a one-off event that repeats at undo time applies only once that calendar resolves.

#### Scenario: Item changed after the operation
- **WHEN** undo finds that the event or reminder was changed after the recorded operation, in a field the undo would overwrite or delete and that is not already at the value the undo writes
- **THEN** nothing is written, the error names the changed fields, the record stays on top with the same id, and undo with that id as discard_id removes it

#### Scenario: Keeping later edits when undoing an update (#265, opt-in)
- **WHEN** the record is an `update_event` of a one-off event or an `update_reminder`, undo finds the item changed after it, and the caller passes `keep_later_edits: true`
- **THEN** the fields are compared in groups (an event's start, end, all-day flag, time zone, alarms, calendar and availability; its location and place; a reminder's due date, start date, alarms, repetition, completion and list; every other field alone; what the update changed compared without the guard's geocode exemption, its other tolerances kept): when no later edit is in a group the update changed, only those groups are written back from the record, the later edits are kept, the answer names both, and the record is used up; otherwise, or when a changed field is in no group, nothing is written and the refusal is the one above; when the update changed none of the fields undo restores, the undo runs as without `keep_later_edits`. Without `keep_later_edits`, and for every other record, the scenario above applies unchanged. The refusal of an update-undo lists the fields the update changed and the fields changed after it separately, and says whether `keep_later_edits` applies

#### Scenario: Series occurrences could not be checked
- **WHEN** undo of `create_event` for a recurring event cannot look for occurrences edited on their own (the series has no identifier or calendar)
- **THEN** nothing is written, the error names `unchecked_occurrences`, and the record stays on top with the same id until it is discarded

#### Scenario: Item not found
- **WHEN** undo cannot find the item under its recorded identifier
- **THEN** nothing is written, the record stays on top with the same id, and the error names the item and discard_id

#### Scenario: Calendar to restore into not found (#269)
- **WHEN** undo of a single `delete_event` (a whole event or one occurrence), `update_event` or move of an event (`move_events_batch`, `copy_event` with `delete_original`, also a whole-series move through the stand-in, #369; a move that fell back to a copy or split one occurrence out has its own record, #466, whose restore of the source is refused here in the words of a move) finds no calendar under the identifier it recorded for the calendar it restores into, or the record has none; a same-named calendar in another account does not count; the calendars are read only after Calendar access is checked (no access is that error, not a missing calendar), and a miss is read once more after the view is marked stale before it counts (that re-read requests a background refresh and reads at once, so it can still see the old view); the update and move undo read the calendar before checking the event, so this refusal comes before a refusal for a changed event, an event that repeats or is a detached occurrence now (which would discard the record), or an event not found, and the record is kept in each case
- **THEN** nothing is written for that event, the record stays on top with the same id, and the error names the event as the undo texts show titles (quotes replaced, hidden characters dropped, capped) and neither the calendar nor its account (a shared or subscribed calendar's title is set by someone else and an account name is often an e-mail address, #37, as #290 for lists), says the calendar is not available (deleted, or its account turned off or still syncing) or, for a record without an identifier, that it cannot be found, says that nothing was written and the entry was kept, offers running undo again only when the identifier was recorded, says what giving up the undo loses (the deleted event or occurrence; for an update the event stays as it is; for a move it stays in the calendar it was moved to; for a move by copy the copy stays there, if it is still there), and then to ask the user whether to give up the undo and, if they agree, to read undo_history and call undo with the entry's id as discard_id; it names no tool besides undo and undo_history. The reminder counterpart is the list of #242; a batch is checked before its first write instead (scenario "Batch member cannot be restored")

#### Scenario: Recurring occurrence identity lost (#204)
- **WHEN** undo or redo of an identity-guarded recurring completion finds that the identifier resolves to another occurrence
- **THEN** nothing is written and the record is discarded, so older records stay reachable

#### Scenario: Recurring completion without an occurrence snapshot, successor shape
- **WHEN** undo or redo of a recurring completion recorded without the #204 snapshot finds that the identifier resolves to a reminder that still repeats and whose completion is the opposite of the state the undo or redo expects (what EventKit leaves when it advances a recurring reminder in place)
- **THEN** nothing is written and the record is discarded, as for #204, so older records stay reachable

#### Scenario: Recurring completion without an occurrence snapshot, other mismatch
- **WHEN** undo or redo of such a record finds the reminder in any other state than the one it expects (the same completion at another time, or a reminder that no longer repeats)
- **THEN** nothing is written and the record is kept, even when the reminder already looks like what the write would produce

#### Scenario: Update of a recurring event (#236, #262)
- **WHEN** undo meets the record of an `update_event` that touched a recurring event: one occurrence (span "this" with `occurrence_date`, or a detached occurrence addressed by its own identifier), an occurrence and the following ones (span "future"), the whole series (span "all") other than the restorable whole-series update of the next scenario, or an update that made a one-off event repeat or removed a series' repetition
- **THEN** nothing is looked up or written, the error names the kind of change and says to revert it in Calendar if it should be reverted (for the whole series it also says which whole-series update undo restores), and the record is discarded, so older records stay reachable; `undo_history` lists such a record as `Updated recurring event: <title> (undo not available)`

#### Scenario: Restorable whole-series update on iCloud (#263)
- **WHEN** undo meets the record of an `update_event` that, when it was saved, passed only event_id, span and title, notes or location, with span all through the series' own identifier, on an iCloud calendar, on a series that starts and ends within the dates undo lists its occurrences over (at most four years; never a series with no end, nor a count whose last occurrence cannot be bounded, which is a count with days of the month, months, weeks or days of the year, set positions, days of the week on a daily, monthly or yearly rule, or a monthly or yearly start after the 28th) and whose first occurrence was not edited or deleted on its own (through the series' identifier such a series goes through an occurrence's own identifier, #428, or a stand-in, #326, or shows a first occurrence that is not its first slot), with no location written over a place with coordinates (the series' own or that of an occurrence edited on its own) or over a series place named other than its location, with the same occurrences edited or deleted on their own listed before and after the save, and where each occurrence edited on its own, in each field it wrote, either followed the update (it had the series' old value and took the new one) or kept an own value different from both, and nothing else of it changed (the call wrote no recurrence; the slots compare to the second). The two shapes are inferred across the three fields from what was measured (follows: notes and location; keeps: title), so an occurrence that already held the written value is in neither, unless the written value equals the old one; the inverse was measured only on a series that had not started. An occurrence edited on its own and moved more than a year outside the listed dates is not listed: its slot counts as deleted, and it is not checked or compared. This record's own comparisons read nil and empty notes, location and place title as the same, and a place without coordinates whose title is the location string moves with the location; #236's guard on the series compares them exactly, so the undo of a write that clears a field may be refused there. As for every update-undo, coordinates added later to a place that had none do not block the undo and are overwritten. `undo_history` lists such a record as `Updated recurring event: <title before the update> (whole series; undo restores its <fields>)`
- **THEN** the undo first runs the post-state check of the scenario "Item changed after the operation" on the series object (a field changed since and not at the value the undo writes refuses as there, record kept). It then writes nothing and keeps the record, with an error that names the reason and says to ask the user whether to give up the undo and, if they agree, to read undo_history and call undo with the entry's id as discard_id (naming no other tool), when any of these holds: the recorded identifier no longer reads as the same series (other identifiers, a detached occurrence, no repetition); its rule differs from the rule after the update; its calendar is not on iCloud; its occurrences cannot be listed over the recorded windows, or those windows no longer hold the series; or the occurrences edited or deleted on their own differ from those listed after the update (one deleted, back, newly edited, or edited again, by slot and by the compared fields). Otherwise it writes the recorded values of the fields the update wrote, and only those, to the series with span "all" in one save; a failed save is rolled back, nothing is restored and the record is kept. After the save it reads the series and lists its occurrences again over the recorded windows: when the written fields, the rule and the occurrences edited or deleted on their own equal those before the update, the answer says what was restored and that those occurrences, as listed, were compared; otherwise the error says that the values were written, names what differs, says to check the series in Calendar, and the record is discarded. Redo of such an undo writes nothing (scenario "Redo of a record whose redo writes nothing"); `keep_later_edits` does not apply to it (it undoes as without the flag)

#### Scenario: Update of a one-off event
- **WHEN** undo meets the record of an `update_event` on an event that repeated neither before nor after the update, and the event still neither repeats nor is a detached occurrence
- **THEN** it restores the recorded values as for any update, subject to the post-state check

#### Scenario: Update or move of a one-off event that repeats at undo time
- **WHEN** undo meets the record of an `update_event`, or of a `move_events_batch` move that was not a series move, on a one-off event, and the event now repeats or is a detached occurrence (a later update or another app made it so)
- **THEN** nothing is written, the error says the event repeats now (or is an edited occurrence) and how to revert the change if it should be reverted (a move: move it back), and the record is discarded; a move of an item that was already an edited occurrence is refused the same way. This applies only when the calendar the undo restores into resolves: it is read first, and when it is missing the refusal of the scenario "Calendar to restore into not found" (#269) is given instead and the record is kept

#### Scenario: Delete of an occurrence and the following ones (#244)
- **WHEN** undo meets the record of a `delete_event` with span "future" in exactly one of these three cases, and in no other: (1) `event_id` named a detached occurrence, whose span "future" delete also removes the following occurrences of its series; (2) on a series, the delete did not start at the series' first occurrence (it started at a later one, the last one, or the first one left after earlier deletes); (3) on a series, the delete started at the series' first occurrence and the series' identifier still resolved after it; or the record of a `delete_events_batch` that holds such a delete
- **THEN** nothing is looked up or written (for a batch, no member is undone, the refusal coming before the first member runs), the error says to restore the occurrences in Calendar if they should come back, and the record is discarded, so older records stay reachable; `undo_history` lists the single record as `Deleted occurrences of recurring event: <title> (undo not available)`

#### Scenario: Calendar operation (#273)
- **WHEN** undo meets the record of a `create_calendar` (one that created a calendar; one that found an existing calendar of that title records nothing), an `update_calendar` or a `delete_calendar`, each recorded after its save or removal succeeded so that undo after it does not revert an older operation in its place
- **THEN** nothing is looked up or written, the error says the calendar operation cannot be undone and why (a created calendar may hold items added since; a renamed or recolored one may have changed again; a deleted one cannot be recreated with its events or reminders), names neither the calendar nor its account (#37), says that nothing was written and that the entry was discarded, so the next undo reverts the operation recorded before it and not the calendar operation, and says how to revert it by hand (in Calendar, or with `update_calendar`, `create_calendar`, or `delete_calendar` with `require_empty: true`); the record is discarded, so older records stay reachable; `undo_history` lists such a record as `Created calendar: <title> (undo not available)`, `Updated calendar: <title before the update> (undo not available)` or `Deleted calendar: <title> (undo not available)`; its redo writes nothing (it never reaches the redo stack)

#### Scenario: Delete of one occurrence (#244)
- **WHEN** undo meets the record of a `delete_event` with span "this" on a recurring event (or a detached occurrence), or such a member of a `delete_events_batch`
- **THEN** it recreates that occurrence as a one-off event at its start and end (never a second series); when the record names the series and the slot its rule gave the occurrence, and the series already holds that slot, it writes nothing (the scenario "Occurrence delete whose slot the series already holds"); an absolute-date alarm of the series becomes an alarm at the occurrence's start, and the undo text names `absolute_alarms` (for a batch member that wrote its one-off event, the batch's undo text names it once, from what the member's undo returned, #323); `undo_history` lists the record as `Deleted occurrence of event: <title> (undo restores it as a one-off event)`

#### Scenario: Delete of a whole series that holds no exceptions (#244, #285)
- **WHEN** undo meets the record of a `delete_event` (or a `delete_events_batch` member) with span "future" that started at the series' first occurrence, after which the series' identifier no longer resolved, or with span "all", and the record holds no exceptions of the series because they could not be checked when the series was deleted (the series had no identifier or calendar, or none of its occurrences was listed inside the delete window)
- **THEN** it recreates the series from the recorded snapshot, rules included; occurrences deleted or edited on their own before the delete are not part of the snapshot, so they come back as plain occurrences of the series (an edited one without its edit), and the undo text says the series was restored from its rules and that its exceptions were not checked (a batch's undo text says it once, from what the members' undos returned, and says how many series when more than one did so, #323); `undo_history` lists the record as `Deleted event: <title> (undo recreates the series from its rules: occurrences deleted on their own earlier come back, edited ones without their edits)`, and a batch record that holds such members as `Batch (<N> operations; undo recreates <K> series from its rules: occurrences deleted on their own earlier come back, edited ones without their edits)` (`their rules` when K is more than one, `1 operation` when N is one), K counting only the members that hold no exceptions, at any depth, unless the batch also holds, at any depth, a member whose undo is refused (the scenario above), when it is listed as `Batch (<N> operations; undo not available: a member deleted an occurrence and the following ones of a recurring event)`

#### Scenario: Delete of a whole series restores its exceptions (#285)
- **WHEN** undo meets the record of a `delete_event` (or a `delete_events_batch` member) with span "future" that started at the series' first occurrence, after which the series' identifier no longer resolved, or with span "all", and the record holds the series' exceptions: the occurrences that existed, and the occurrences edited on their own, over the series' delete window (`deleteWindow`, #319: at most 1460 days, one EventKit query, starting three years (1094 days) before the delete or one day before the first occurrence, whichever is later, and moved earlier when the rule ends sooner so that it ends one day after the end of the rule, a count's end being the latest slot it can reach, which moves the window earlier but does not cut it, a count whose end cannot be shown placed as open-ended, and any count whose window around the delete starts after its first occurrence also listed over the window from its first occurrence, both windows recorded and every judgment made inside either; a record with two windows is listed as `within the checked windows (from … up to …, and from … up to …)`), listed before the delete removed anything; only the series' own occurrences are snapshotted
- **THEN** it recreates the series from the recorded snapshot, rules included; then, inside the recorded window only, it removes every occurrence of the recreated series whose slot (compared to the second) is not the slot of an occurrence that existed and was not edited on its own before the delete, using the two-pass removal and compensating delete of `excluded_occurrence_dates` (#182), so an occurrence deleted on its own earlier stays deleted; and it recreates each occurrence that was edited on its own as a one-off event at its own (edited) start, with its own fields; the slot the rule gave it (taken from the `/RID=` of its event identifier or external identifier, else from its occurrence date or, without one, its start, read as the requirement on an edited occurrence's recorded slot reads it) is what decides whether it is inside the window; the undo text names how many occurrences stayed deleted and how many edited occurrences came back as one-off events that no longer belong to the series; `undo_history` lists a single record as `Deleted event: <title> (undo recreates the series and its exceptions within the checked window (from <start> up to <end>): occurrences deleted on their own earlier stay deleted, edited ones come back as one-off events; not for a first occurrence edited or deleted on its own, one moved more than a year outside the checked window or windows, or a record that does not match the recreated series)`, and a batch record that holds such members as `Batch (<N> operations; undo recreates <K> series and their exceptions within the checked window or windows: occurrences deleted on their own earlier stay deleted, edited ones come back as one-off events; not for a first occurrence edited or deleted on its own, one moved more than a year outside the checked window or windows, or a record that does not match the recreated series)` (`its exceptions` when K is one, `1 operation` when N is one), joined with the clause of the scenario above by `; ` when the batch holds members of both kinds; a batch undo names this once, with totals over the members whose undo returned that their exceptions were applied (how many series, how many occurrences stayed deleted, how many came back as one-off events, and in how many the first occurrence was kept from the rule) and, separately, how many series' recorded exceptions did not match, built from what each member's undo returned and never from its text or its record (#323); a batch undo that stops part-way says the same for the members it restored

#### Scenario: Occurrences outside the checked window (#285)
- **WHEN** undo restores a series with recorded exceptions and the series has occurrences outside the recorded window (a series that began more than three years before the delete, an open-ended series, a rule longer than 1460 days, or an occurrence edited or deleted on its own outside it)
- **THEN** it does not remove or recreate anything outside the window or windows, so those occurrences are whatever EventKit generates from the rules, and the undo text says that exceptions outside the checked window (or windows) are not restored, names each window's start and end to the minute and how it is placed, and says whether the series has occurrences before it, after it, or both, or may have occurrences after it (a count whose end is only bounded or cannot be shown) (#319); a record with two windows (a count) says instead that the series may have occurrences outside those windows, between them where they do not meet and after them; a batch undo states how the window or windows are placed, without days

#### Scenario: Series' first occurrence is an exception (#285)
- **WHEN** undo restores a series with recorded exceptions and the series' first occurrence was deleted or edited on its own
- **THEN** it is kept from the rule, not removed and not recreated as a one-off event, because removing it would remove the series' anchor (excluding it is refused on create for that reason, #182; on iCloud the identifier stops resolving, #284); the undo text says so

#### Scenario: Edited occurrence moved across the window edge (#285)
- **WHEN** an occurrence edited on its own has its rule slot inside the checked window but was moved outside it, or the reverse
- **THEN** the exceptions are listed over the window and a year on each side of it, as separate queries (the four-year query limit is per query, so the margins do not depend on the window's length), and judged by rule slot: one whose slot is inside the window is restored as a one-off event wherever it was moved within that range, one whose slot is outside is left to the rule; one moved more than a year past the window is not seen, its slot is removed as a slot deleted on its own, and the undo text says so

#### Scenario: Restoring the exceptions fails part-way (#285)
- **WHEN** removing a surplus occurrence, or recreating an edited occurrence as a one-off event, fails after the series was recreated
- **THEN** the recreated series and every one-off event created so far, including one whose save threw after the store may have taken it, are deleted again, nothing of the restore is left behind, the error says the restore failed and nothing was written, and the record is put back for a retry; if that compensating delete itself fails, the error says that the series was recreated with some exceptions applied and to check Calendar, the record is discarded because a retry would create a second series, and the undo is never reported as successful

#### Scenario: Recorded exceptions do not match the recreated series (#285)
- **WHEN** undo has recreated a series with recorded exceptions and the recorded slots do not describe it: no occurrence of the recreated series is listed, a recorded slot is not generated, or the series' own first slot is inside the recorded window and not generated (a first slot before the window cannot be listed and is not required, #319)
- **THEN** nothing is removed and no one-off event is created, the series stands as its rules made it, and the undo text says the recorded exceptions did not match and none was applied; an empty listing at delete time is not recorded as "no exceptions" but as not listed

#### Scenario: A colliding record the recreated series does not match (#560)
- **WHEN** undo recreated a series whose record holds a plain and an edited occurrence at the series' first slot, and either the undo decided before the write to write that edited occurrence back (strategy W) and the recreated series does not generate every recorded slot, no longer collides at its first slot with exactly one edited record (its start differs from the recorded one, or two records claim it), leaves no generated slot unaccounted for by the record, or fails the premise checks of the decision (the edited occurrence starting outside the windows, or, for a record read through a stand-in, not at a generated slot the record leaves unaccounted for); or no write-back was decided and the recreated series collides at its first slot
- **THEN** the recreated series is deleted again, nothing is removed or written, and the undo is refused with the entry kept, its answer saying why and that discard_id gives the entry up; if that delete fails, the error is the one of a failed compensating delete. A decided write-back takes precedence over the check of the scenario "Recorded exceptions do not match the recreated series": once it was decided, the undo is never answered as restored from the rules alone; without it (the decision was `main`'s path) that check applies as before. In a batch whose members that ran before it were written, the answer is the partial batch undo (#282), which carries this refusal word for word as the failed item's error and keeps the entry with the items not restored

##### Example: #285 a colliding record the recreated series does not match is deleted again

- **GIVEN** a record whose kept slots are the first and third slots of a weekly series and whose one edited occurrence is recorded at the first slot and starts at the second
- **WHEN** the restore runs on a recreated series that generates four slots without a decided write-back; with it and a second edited occurrence recorded at the first slot; with it and every slot kept; with it and the only missing slot another edited occurrence's recorded slot; with it on a recreated series that lacks a kept slot; with it and the edited occurrence starting an hour past the windows; and with it, the record read through a stand-in, and the edited occurrence starting two hours after the unaccounted second slot
- **THEN** each time the recreated series is deleted again once and nothing is removed or written, and the error maps to a refusal that keeps the entry and ends with the way to give it up with discard_id

##### Example: #285 a decided write-back takes precedence over the ordinary mismatch

- **GIVEN** a record whose kept slots are the first, third and fourth slots and whose one edited occurrence is recorded at the first slot and starts at the second, its write-back decided
- **WHEN** the restore runs on a listing that lacks the second and the third slots, on one that lacks only the third, and on an empty one; and once more each without a decided write-back
- **THEN** with the decision the recreated series is deleted again and nothing is removed or written; without it the outcome is the restore from the rules alone, as on `main`

##### Example: #285 a decided write-back is refused when the recreated series starts elsewhere

- **GIVEN** the record whose edited occurrence is recorded at the first slot and starts at the second, the recreated series starting a week earlier, so the record no longer collides with its first slot
- **WHEN** the restore runs with the write-back decided, and without it
- **THEN** with it the recreated series is deleted again and nothing is written; without it the edited occurrence is written as a one-off event, as on `main`

##### Example: #560 a refusal after the write inside a batch

- **GIVEN** a batch of a one-off delete and a whole-series delete whose record is decided to be written back, the recreated series generating no slot the record does not account for
- **WHEN** the batch is undone through the production runner and the manager's delete-undo arm
- **THEN** the one-off is restored, the recreated series is deleted again, the answer is the partial batch undo whose failed item's error is the #560 refusal word for word, and the members it leaves, which the handler narrows the entry to (#248), are the series member alone

#### Scenario: Cleanup fails after restoring the exceptions fails (#285)
- **WHEN** restoring the exceptions fails and the recreated series is deleted again, but a one-off event created before the failure cannot be removed
- **THEN** the error says the series was deleted again and that an occurrence remains in the calendar (to check before a retry, which would add it again); it does not say the series exists. A one-off whose save threw and that cannot be removed is reported as possibly remaining, because it may never have been written

#### Scenario: Occurrence delete whose slot the series already holds (#285, #321)
- **WHEN** undo meets the record of a `delete_event` with span "this" (or such a member of a `delete_events_batch`), whose record names the series the occurrence belonged to and the slot its rule gave it, and the calendar of the snapshot already holds an occurrence of that series (an event with rules of its own, detached, or with a `/RID=` identifier; not a plain one-off event) whose own rule slot is that slot (to the second; listed a year on each side of the slot, so an occurrence edited and moved to another day counts) or of a series that an undo of its whole-series delete recreated in this server process, as when the series was restored from its rules before this record
- **THEN** it writes nothing, answers success with a text saying the occurrence is already restored by its series (for an occurrence edited on its own before its delete, that its slot is held as the rules give it and its edit did not come back), and the record is used up; the title is not compared, so a recurring event of another series with the same title at that time does not hold the slot, and an occurrence retitled or moved before its delete is matched by its slot; a one-off event is created only when no such occurrence holds the slot; in a batch, the batch's undo text counts such members as already restored by their series and names no `absolute_alarms` for them (#323)

#### Scenario: Occurrence record that does not name its series (#321)
- **WHEN** undo meets the record of a deleted occurrence (an occurrence delete, or the rule-less whole-series delete of an occurrence edited on its own) that holds no series identifiers or no slot (none could be read when it was deleted)
- **THEN** it writes the occurrence as a one-off event without checking whether a series holds its slot, and the undo text says the record does not say which series it belonged to and to check Calendar for a second event at that time; a batch's undo text, and a batch undo that stops part-way, count such members and say the same

#### Scenario: Edited occurrence deleted by its own identifier beside its series (#321)
- **WHEN** undo meets the rule-less record of a whole-series delete addressed by the identifier of an occurrence edited on its own (`delete_events_batch` with that identifier and the series' own, span "all"), and the series, or a series recreated from it, already holds the occurrence's slot
- **THEN** it writes nothing and answers as for an occurrence whose slot the series already holds; undo runs a batch's members newest first, so the series' member restores the series before; when the series' member failed and is retried last, the occurrence's member runs first and writes its one-off event

#### Scenario: Batch member cannot be restored (#248)
- **WHEN** undo of a batch record finds, before its first write, that a member it would recreate (a deleted event or reminder) has no calendar or list to be recreated in, looked up as the restore looks it up (by recorded identifier; a same-named calendar or list in another account does not count), or one that does not allow changes
- **THEN** a refresh of the store is requested and the calendars and lists are read once more (the refresh runs in the background, so a later retry may see what this read does not); if one is still missing, or is there but does not allow changes, nothing of the batch is written, the error counts the items this check stops, says what kind of calendar or list stops them, naming the items but no calendar, list or account, says how many have their calendar or list in place and that discard_id drops every item of the entry, and the record stays on top, whole, with the same id; when some items have their calendar or list in place, the error also says that undo with restore_available restores those and keeps the others (scenario "Partial restore on request"); a batch that also holds a delete of an occurrence and the following ones (#244) is refused by that instead, and its record is discarded

#### Scenario: Partial restore on request (#287)
- **WHEN** undo is called with restore_available set to true and the pre-check of the batch on top would refuse it because some members' calendars or lists are missing or read-only (read once more after the refusal requested a refresh)
- **THEN** the members whose every item has its calendar or list in place are restored, in the order a whole batch undo runs them (the reverse of the recorded order), each as in a whole batch undo (#236's check before each write, and the pre-check once more on them: a calendar or list gone since then refuses the whole entry, nothing written); the record is put back with only the other members, under the same id and timestamp, and the restored members leave a redo record, as a whole batch undo leaves its record; the answer is a success that says what was restored and, for the members kept, what kind of calendar or list stops them and why, naming the items and no calendar, list or account (#37), that a later undo restores them once their calendar or list is back, and that discard_id drops only them; when no member can be restored the refusal stands as in "Batch member cannot be restored", and when every destination is back by the time of the second read the whole batch runs; a batch holding a delete of an occurrence and the following ones (#244) is still refused by that first; restore_available changes nothing for any other record and cannot be combined with discard_id

#### Scenario: Partial restore stops part-way (#287, #248)
- **WHEN** a save fails part-way on the restorable members of a partial restore
- **THEN** the record is put back with the members kept for their calendar or list first (so they run last next time) and then the members not yet restored, as "Batch undo fails part-way" orders them, under the same id; the error is that scenario's, plus how many members were not attempted for their calendar or list and why; when that scenario would discard the record because none of its own members is left, or the only restorable member fails in a way no retry can restore, the record is kept for the members not attempted instead

#### Scenario: Batch undo fails part-way (#248)
- **WHEN** a batch undo fails on a member after earlier members were restored
- **THEN** the record is put back holding only the members not yet restored, under the same id and timestamp, with the failing member placed to run last, so the next undo restores the members never attempted before it retries the failing one (each member restores one new item and reads no other member's result, with one exception: the duplicate guard of a deleted occurrence's record, and of the rule-less record of an occurrence edited on its own and deleted by its own identifier, sees a series only once it is recreated, so it relies on the series running first, as it does in record order reversed; when the series' member failed and is moved to run last, the occurrence's member runs first on the retry and writes its one-off event, and a series then restored from its rules alone brings that slot back too, one visible duplicate (scenario "Edited occurrence deleted by its own identifier beside its series"); a series member whose exceptions restore failed and whose compensating delete failed too is the one member that throws a permanent error, and is dropped); if the failing member's calendar or list is by then missing or read-only, the next undo is refused whole by the pre-check instead; a member whose error is permanent would be dropped and the members never attempted kept, and with none left the record discarded (the series member described above is the one write that does); the error says how many were restored and how many remain and names what the members it restored did not restore as they were (an occurrence's absolute-date alarm, a series recreated from its rules alone, the fields a new store holds differently for a reminder whose save reported a failure but was found, #261), which the retry's text does not repeat

#### Scenario: Batch undo fails on its first write (#248)
- **WHEN** the first write of a batch undo fails and other members have not been attempted
- **THEN** no member is confirmed restored and the later members are not attempted; the error names the failing member (its recorded title, quotes replaced and capped); unless that member failed because its calendar or list was not found, which happens before anything is written (then the error says a retry adds no copy of it, #292), its restore may have left something written (an event whose save failed after the store took it, a reminder left pending when its removal after a failed save also failed, a series restore that was rolled back), so the error asks to check before running undo again; the record stays under the same id with the failing member placed to run last, so the next undo tries the others first; a permanent member error would drop that member and keep the others

#### Scenario: Batch undo restores a reminder the store holds differently (#248, #261)
- **WHEN** a batch undo recreates a reminder whose save reported a failure, and a new store finds it with compared fields differing from what was saved
- **THEN** the member counts as restored and is not recreated by a retry; the batch answer names that reminder with its own differing fields (the first five such reminders, then how many more), from the names the restore returns and never from its text; a batch that stops part-way names them in its error instead, once; a nested batch would pass its reminders' names up (no tool records one today)

#### Scenario: Batch undo of one member left fails (#248)
- **WHEN** a batch undo has one member left to run, no other member is restored by that undo, and that member's write fails
- **THEN** the record stays as it was, under the same id; as on a first write, the failing member is not confirmed restored but may still have been written or left pending, so the error says no item is confirmed restored, names the member, asks to check before running undo again (unless the member's error came before any write: its calendar or list was not found), and gives the member's own error last (#292); a permanent member error stands alone and discards the record

#### Scenario: Rule of a created series shortened
- **WHEN** undo of `create_event` finds the series' rule shortened (one rule before and after, the same pattern, a smaller count, an earlier end, or an end where there was none), as an update or delete of an occurrence and the following ones leaves it
- **THEN** nothing is written, the record is kept, and the error offers only giving up the undo with discard_id, not changing the recurrence back; any other change of the rule is an ordinary refusal that can be changed back

#### Scenario: Redo refused
- **WHEN** redo of a completion finds the reminder changed after the undo
- **THEN** nothing is written and the record stays on the redo stack

#### Scenario: Redo of a record whose redo writes nothing (#247)
- **WHEN** the top of the redo stack is a record whose redo writes nothing: a create, delete, update or move, or a batch with any such member (only completion records are written again)
- **THEN** nothing is executed or written, the undo stack does not change, no undo or redo is left in progress, and redo answers `success: false` with an instruction that names the tool that repeats the operation; the record is then removed from the redo stack, so the instruction is returned once and the next redo applies to whatever record is then on top; the next undo does not undo that record a second time

#### Scenario: Repeated discard
- **WHEN** the same id is submitted after its record was removed
- **THEN** the second request fails and the next record remains intact

#### Scenario: Concurrent history execution
- **WHEN** undo or redo has begun and not finished
- **THEN** discard and another begin request fail with a busy error

<!-- @trace
source: idd-542-archive-series-exceptions
updated: 2026-11-23
code:
  - Tests/CheICalMCPTests/SeriesExceptionsSpecDocsTests.swift
-->
<!-- @trace
source: idd-591-leftover-lows
updated: 2026-12-02
code:
  - Tests/CheICalMCPTests/UndoChangedSourceTests.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+SeriesUpdateUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Tests/CheICalMCPTests/PrintTCCPathBinaryTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsSpecDocsTests.swift
  - Sources/CheICalMCP/EventKit/ExclusionRetryTarget.swift
  - README_zh-TW.md
  - Tests/CheICalMCPTests/StdioEOFDrainTests.swift
  - CHANGELOG.md
  - Tests/CheICalMCPTests/LiveStoreGuardTests.swift
  - README.md
  - Tests/CheICalMCPTests/DeletedOccurrenceHorizonTests.swift
  - Tests/CheICalMCPTests/NoUnrequestedAllCalendarQueryWiringTests.swift
  - Sources/CheICalMCP/EventKit/CountingEventStore.swift
  - docs/UNDO_HISTORY.md
  - Tests/CheICalMCPTests/AllDayOccurrenceSlotDocsTests.swift
  - Tests/CheICalMCPTests/Helpers/LaunchedBinary.swift
  - Tests/CheICalMCPTests/OccurrenceLookupGateDocsTests.swift
  - Tests/CheICalMCPTests/SelfDisclaimBinaryTests.swift
  - Tests/CheICalMCPTests/TCCDriftDetectorBannerTests.swift
  - Sources/CheICalMCP/EventKit/UndoGuardErrors.swift
  - Tests/CheICalMCPTests/UndoChangedSourceDocsTests.swift
-->
<!-- @trace
source: idd-560-fix2
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->
<!-- @trace
source: idd-560-fix2b
updated: 2026-12-07
code:
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
-->
<!-- @trace
source: idd-560-fix3
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsUndoHandlerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-fix4
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
  - Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FakeSeriesExceptionsStore.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560StandInCells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/StandInRulesAloneTextTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-colliding-exception-yields
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
tests:
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560StandInCells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-yield-c
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - Sources/CheICalMCP/EventKit/EventKitErrorSanitizer.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-collision-one-off
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
-->
<!-- @trace
source: idd-560-one-off-b
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
-->

---
### Requirement: Records follow an identifier this server's calendar change gave

Among the writes that change an event's calendar, only the writes of this server listed here SHALL move records: an in-place move of `move_events_batch` and the undo of that move; `update_event` when all five conditions below hold; and the undo of an `update_event` on a one-off event that the update left one-off, with or without `keep_later_edits`. The undo of a delete moves records under the requirement "Records follow an item the undo of its delete recreated", and under no other rule. When one of these writes moves an event to another calendar and the store gives the event a new identifier, the server SHALL move every undo and redo record that names the event by its old identifier to the new one, so that an older record still finds the event. Any other write that gives an event a new identifier, other than the undo of a delete under that requirement, SHALL NOT move records. One such write is `update_event` with span `future` from the series' first occurrence and `calendar_name`: it fails condition 2, so no record follows, although within a Google account it moved the whole series under a new identifier and the undo of the series' creation then answered not found (#551). A removed identifier held by a delete record SHALL NOT be touched. The identifier comparison SHALL treat a series identifier and an occurrence identifier of that same series as the same identifier, and SHALL treat an empty identifier as no change.

For `update_event` the server SHALL rewrite only when all of the following hold, and SHALL NOT rewrite for a new identifier that has any other cause:

1. the call changed the calendar (it named a calendar that is not the one the event was in);
2. the call wrote the whole event (the event did not repeat, or span `all` was asked);
3. the identifier was not resolved through the stand-in of a series whose first occurrence was deleted;
4. the identifier is not the own identifier of one occurrence;
5. the identifier after the save differs from the identifier the call named.

The undo of an `update_event` on a one-off event, with or without `keep_later_edits`, SHALL compare the record's identifier with the event's identifier after its save. When they differ it SHALL move the older records as above and SHALL end its answer with the new identifier in the form ` (new ID: <id>)`. When they do not differ the answer SHALL be the text it was before this requirement.

#### Scenario: In-place move and its undo

- **WHEN** `move_events_batch` moves an event in place and the event reads back under another identifier, or the undo of that move does
- **THEN** every older record of the event names the new identifier, and the undo's answer gives the new identifier

##### Example: a move and its undo call the rewrite

- **GIVEN** the source of `EventKitManager.moveEvent` and of the `.moveEvent` undo arm
- **WHEN** the identifier after the save differs from the one before it
- **THEN** both call `CalendarUndoManager.replaceEventIdentifier` with the old and the new identifier, and the undo arm's answer ends with `(new ID: <id>)`

#### Scenario: Calendar update of a one-off event or of a whole series

- **WHEN** `update_event` with `calendar_name` moves a one-off event, or a whole series with span `all`, to another calendar and the identifier after the save differs
- **THEN** every older record of the event names the new identifier before this update's own record is added

##### Example: the five conditions of the forward rewrite

| Changed calendar | Whole event | Through the stand-in | Occurrence's own identifier | Requested → saved | Rewrite to |
|---|---|---|---|---|---|
| yes | yes | no | no | `A` → `B` | `B` |
| no | yes | no | no | `A` → `B` | none |
| yes | no | no | no | `A` → `B` | none |
| yes | yes | yes | no | `A` → `B` | none |
| yes | yes | no | yes | `S/RID=1` → `T/RID=1` | none |
| yes | yes | no | no | `A` → `A` | none |
| yes | yes | no | no | `A` → empty | none |
| yes | yes | no | no | `S` → `S/RID=1` | none |

##### Example: older create and update records follow one rewrite

- **GIVEN** an undo stack holding a create record and an update record that both name `old`, and a create record of another event that names `other`
- **WHEN** `old` is replaced by `new`
- **THEN** the two records name `new`, the third still names `other`, and the history entries keep their ids and their order

#### Scenario: A split is not followed

- **WHEN** `update_event` with span `future` starts a new series from an occurrence or, from the series' first occurrence with `calendar_name`, moves the whole series (#551), or an `update_event` write goes through an occurrence's own identifier or the stand-in
- **THEN** no record is rewritten, whatever identifier the save returns

##### Example: the saved object is picked in three branches

- **GIVEN** the source of `EventKitManager.updateEvent`
- **WHEN** it picks the object it saves
- **THEN** it assigns the resolved object for an event that does not repeat and for span `all`, and an occurrence found by `occurrence_date` otherwise, and the rewrite is asked with `wholeEvent` equal to `!hadRules || applyToAll`

#### Scenario: Undo of a calendar update reports the new identifier

- **WHEN** the undo of an `update_event` on a one-off event restores the calendar and the event reads back under another identifier
- **THEN** every older record and the redo stack name the new identifier, and the answer is `Undone: restored event '<title>' to previous state (new ID: <id>)`

##### Example: the answer of an update's undo with and without a new identifier

| Title | New identifier | Answer |
|---|---|---|
| `Standup` | none | `Undone: restored event 'Standup' to previous state` |
| `Standup` | `NEW-1` | `Undone: restored event 'Standup' to previous state (new ID: NEW-1)` |

#### Scenario: Undo with keep_later_edits reports the new identifier

- **WHEN** `undo` with `keep_later_edits` restores the calendar of a one-off event and the event reads back under another identifier
- **THEN** every older record and the redo stack name the new identifier, and the answer is the merge's text followed by ` (new ID: <id>)`

##### Example: the merge answer with a new identifier

- **GIVEN** a merge that restored `calendar` and kept the later edit to `title`, on an event titled `Standup`
- **WHEN** the event reads back as `NEW-1`
- **THEN** the answer is `Undone: restored event 'Standup' in calendar; kept the later edits to title (new ID: NEW-1)`, and without a new identifier it is the same text without the suffix

#### Scenario: A record popped to the redo stack follows

- **WHEN** an undo changes the identifier after its own record was moved to the redo stack
- **THEN** the redo stack names the new identifier too

##### Example: an update record on the redo stack follows

- **GIVEN** an update record naming `moved` that was popped to the redo stack
- **WHEN** `moved` is replaced by `restored`
- **THEN** the record on the redo stack names `restored`


<!-- @trace
source: idd-docs-verify-leftovers
updated: 2026-11-18
code:
  - README_zh-TW.md
  - README.md
  - CHANGELOG.md
-->

---
### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo

An occurrence edited on its own may carry its original time after `/RID=` in its event identifier or external identifier. If neither supplies a readable RID, the slot reader falls back to the occurrence date or start. Measured on iCloud (#539), when the occurrence was edited while its timed series had no time zone that time is wall-clock time written as UTC; otherwise it is an instant, and one series can hold both. Every undo SHALL read that time as `main` before #539 reads it (as an instant; an all-day one as its local day): the undo of a whole-series delete, with its capture, restore, consistency check, placement of one-off events, removal of surplus slots and counts, and the check of #321 whether a restored series holds the slot of a deleted occurrence, in the undo of one occurrence's delete and of a split move's source. PR #558 read the time both ways in rounds 0 to 4, in the whole-series undo and then in the check of #321, and each verify round found a shape in which that did worse than `main`. On a host not at offset 0, the record of an occurrence edited while its series had no time zone is then usually no slot of the recreated series, and the undo applies none of the series' exceptions and says the recorded exceptions did not match; in some shapes the record is a slot and is applied, and in some the calendar after the undo has two events at one start. These are `main`'s results; #539 stays open for them. One exception (#560, decided 2026-12-07; strategy W, the maintainer's decision of 2026-12-08): when the record of a whole-series delete holds, inside its windows, both an occurrence edited on its own whose recorded slot is the same instant as the series' first slot and an occurrence not edited on its own at that same instant (a plain and an edited occurrence recorded at the same first slot, a collision), the record cannot be applied as it stands. One way such a record arises: if an edited occurrence's `/RID=` stays at its old slot while the whole series is moved later by n whole periods, and the recorded instants line up, the (n+1)-th occurrence's recorded slot is the moved series' first slot (measured on iCloud for the second occurrence after a daily series was moved one day later, on `main`, 2026-11-17; other periods and stores not measured); the recorded slot can also come from an occurrence date or start where no `/RID=` is readable. `main` drops the edit at the series' anchor, removes the slot where the edited occurrence was, and counts that slot as deleted on its own earlier, losing the occurrence. Before anything is written, the undo SHALL decide from the record, with the recorded series start and the recorded rule expanded in the series' own zone (an all-day series or one with no zone in the host's), checking in this order, the first that holds deciding: (1) a record read through a stand-in (#326) SHALL be refused when any rule of the series ends by count (the stand-in's record keeps the count and the recreated series starts at the stand-in, so the rule gives as many slots past the series' end as occurrences precede the stand-in, which the record cannot tell apart from occurrences deleted on their own), or when the edited occurrence at the first slot starts before the series' start by a second or more (whether a delete through a stand-in removes occurrences before the stand-in is not measured, #662); (2) where more than one edited occurrence is recorded at the first slot, or the series has more than one rule or one the expansion does not follow (a series start the rule does not give is such a rule), the undo SHALL be refused; (3) when a kept or edited recorded slot is not a slot of the recorded rule, `main`'s path, whose check then applies none of the recorded exceptions; (4) where no slot the rule gives inside the windows is unaccounted for by the record (not kept and not an edited record's recorded slot; the first slot is kept), the undo SHALL be refused; (5) where the edited occurrence at the first slot starts outside the windows (before their start, past their end, or between a count rule's two windows), or, for a record read through a stand-in, does not start within a second of a slot the record leaves unaccounted for, the undo SHALL be refused; (6) otherwise the record SHALL be written back: the restore SHALL write the edited occurrence at the first slot as a one-off event at its start, with its edit, through the same write as every other recorded edited occurrence, keep the series' first occurrence from the rule without the flag that it was edited or deleted on its own, remove every unaccounted slot as `main` does and apply every other recorded exception as `main` does, and count as deleted on their own the unaccounted slots less one; the answer SHALL count that occurrence among the one-off events and add that it was an occurrence edited on its own whose record named the series' first slot, which came back as a separate one-off event at its start, with its edit, no longer part of the series, while the first occurrence came back from the rule, and that the count of occurrences deleted on their own is worked out from the record, which holds that occurrence's start, not the slot it left, so it can be off by one or more, and that where the slot it left is outside the windows the series can also bring back a plain occurrence at that slot, apart from this one-off at its start; where the record holds other edited occurrences, the answer SHALL add that the count can be off by one for each of them, in either direction, and that any of them whose own slot is outside the windows can come back while its series also brings back a plain occurrence at that slot. The answer names no direction for the written-back occurrence and lists no cases: the known limits below give the conditions (verify r10 row 1; what is written does not change). The write-back does not need to know which unaccounted slot was the edited occurrence's own. The record holds each edited occurrence's start and recorded slot, not its own slot (the slot its series gave it), so (5) checks the premise through the start: a start outside the windows can mean a slot outside them, where the undo leaves the rule's occurrence in place, and after a whole move earlier, read through a stand-in, the slot the occurrence left is before the stand-in, where the recreated series has none, while a later move leaves the occurrence starting at an unaccounted slot. Known limits, stated as conditions on the record, read from the code (the restore counts the unaccounted slots less one; a kept slot is never among them, and a slot two records name counts once) and not measured: (a) the count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the windows (for example an edit moved it across a window's edge, or its record is stale after a whole move); one too high for each edited occurrence recorded at a later plain occurrence's slot that starts at no slot the record leaves unaccounted for (one that starts at such a slot is not counted, #659); one too high for each further edited occurrence recorded at a slot that another record names and no plain occurrence holds (whether a store gives such a record is not measured); and one too high for each edited occurrence whose own slot is inside the windows but which the capture leaves out (one moved more than a year outside them, which the capture never lists; the undo does not bring such an occurrence back; one whose stale `/RID=` lies outside the windows is kept apart and written back only when it starts inside them at an unaccounted slot, #665); the same terms hold on `main`'s path for every recorded occurrence but the colliding one, which `main` loses and counts as deleted on its own; (b) such an occurrence whose own slot the recreated series has outside the windows comes back beside a plain occurrence at that slot that was not there before the delete, as on `main` for every one but the colliding occurrence; (c) the checks of (5) refuse even where nothing falls under (a) or (b): an edited occurrence starting outside the windows (before them, past their end, or between a count rule's two windows), or, read through a stand-in, not within a second of an unaccounted slot (for example its time was edited, or its own slot is another record's recorded slot in a chain of stale records). These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673. For example the edited occurrence moved by its edit onto a slot whose own occurrence was deleted on its own, and the edited occurrence on its own slot with another slot deleted on its own, give the same record, and each calendar comes back as before. The refusals of (1) and (2) come before (3) because a refusal writes nothing and keeps the entry, while (3) through a stand-in with a count recreates occurrences past the series' end that its answer does not name, and with two edited occurrences at the first slot drops all but one edit at the anchor. A refused undo SHALL write nothing, keep its entry on top of the history and answer with the reason, without a calendar name or an identifier, ending with the way to give the entry up with discard_id; a batch undo with such a member SHALL be refused whole before any calendar is read or any member written, before the check of the restore destinations (#248) and before `restore_available` splits the batch, which does not apply to it; its answer SHALL say that the whole batch is refused, that `restore_available` does not apply and that discard_id gives up every item of the entry, and the entry SHALL be kept (#236 D4). After the write, before the check of whether the recorded exceptions match the recreated series, the restore SHALL check a decided write-back against the recreated series as the scenario on a colliding record the recreated series does not match says, and where it fails delete the recreated series again and refuse the same way, entry kept. `undo_history` SHALL list a whole-series delete record from the same decision: a refused single record as `Deleted event: <title> (undo will be refused, writing nothing: <reason>; discard_id gives this entry up)`, a batch holding one as `Batch (<N> operations; undo will be refused, writing nothing, because in one of its series <reason>; discard_id gives up every item of this entry)`, and a record written back, single or in a batch, with `; an occurrence edited on its own whose record names the series' first slot comes back as a separate one-off event at its start, with its edit (#560)` inside its parentheses. The record SHALL say whether the delete reached the series through a stand-in (#326), from the delete's own resolution, in the single delete, both batch deletes and the delete of an occurrence and the following ones from the first, on either capture branch. The record SHALL also say whether any rule of the series ends by count, as the store reads its rules at the delete, on either capture branch; an open rule beside a count does not change that. When the undo restores a record read through a stand-in from the rules alone (path (3), or any other record that does not match), its answer SHALL say that the series was recreated from its first remaining occurrence, that an occurrence deleted on its own earlier comes back where the recreated rule gives its slot and that those before the first remaining occurrence stay deleted, in a single undo and in a batch; the answer for a record read through the series object is unchanged. The trade-off against `main`: in the refused cases `main` wrote something, in some of them the calendar as before (in the tests' matrix, 180 cells read through a stand-in, 90 in each of two passes, where the edited occurrence starts before the stand-in, which the delete may have left, so a write-back could add a second one); after a refusal the series stays deleted unless restored by hand. A record that does not also hold a plain occurrence at the first slot is not this exception and keeps `main`'s path: an edit of the series' first occurrence itself, and also a record whose plain first occurrence was deleted or edited on its own, which the record cannot tell apart from such an edit (#665). An edited occurrence whose recorded slot is outside the windows while it starts inside them SHALL be kept in the record apart from the records compared with the recreated series. Where the record is applied, not read through a stand-in, the recreated series' first slot is inside the windows, and such an occurrence's recorded slot is earlier than that first slot by more than a second (so it is no slot of the series) and it starts at an unaccounted slot that no other record has taken, the undo SHALL write it back as a one-off event at its start, with its edit, and SHALL leave that slot out of the count of occurrences deleted on their own. One that starts anywhere else (off the rule's slots, at a kept slot's time, or at the series' first slot, which is never unaccounted) SHALL be left to the rule as before, and so SHALL one recorded and starting outside the windows: its recorded slot may be a true one outside the windows, where the rule brings its own occurrence back. Such occurrences alone SHALL NOT make a record: with no kept and no recorded slot inside the windows the capture gives none, as before (#665, shape (a)). This replaces the restore of such a record from the rules alone that the changes idd-560-first-slot-claimed-twice to idd-560-fix4 specified, and the yield of idd-560-colliding-exception-yields to idd-560-yield-c.

A whole-series delete SHALL use its own recorded capture for the forecast without additional store reads. It SHALL parse the forecast anchor and expand the rule only for a recorded whole-series delete and only after any structural batch refusal has been accounted for. When it records a whole-series delete, it SHALL report an `undo_note` with the count of captured edits absent from the predicted restore listings, provided the forecast can model those listings and the count is positive. It SHALL also report an `undo_note`, with no count, when its recorded capture collides as in the exception above (#560) and the delete has a forecast anchor or went through a stand-in, saying what the undo will do: that it is refused, with the reason the refusal gives, or that the edited occurrence is expected back as a separate one-off event at its start, with its edit, no longer part of the series, while the first occurrence comes back from the rule, and that the undo deletes the recreated series again and is refused where it does not start at the recorded start or does not list the slots the record holds. That note SHALL be decided by the decision the undo makes before writing, from the record and the recorded series start, before the first-slot proof, the baseline and the projection; where that decision is `main`'s path, the count forecast is given as for any record. The note and the undo both read an all-day series or one with no time zone in the host's zone, so they agree where the host's zone is the same at the delete and at the undo. A delete through a stand-in has no forecast anchor and gives no count; it SHALL give the #560 note from its record and its recorded start, which is the stand-in's, the start the recreated series is built from, in `delete_event` and a real `delete_events_batch`. A dry run SHALL NOT give it through a stand-in: its preview capture runs only through the forecast anchor. The advance note and the undo's answer of one record SHALL agree on every route. A real `delete_events_batch` SHALL give it in `rules_alone_on_undo` and omit all forecast rows if the batch includes a recorded delete of an occurrence and the following ones that makes the batch undo refuse, or a record whose undo the exception above refuses; for the latter the call SHALL give, as its own `undo_note`, that its undo will be refused, writing nothing and restoring none of its rows, that `restore_available` does not apply and why, and a dry run SHALL do the same where a row's preview gives a refusal. `rules_alone_on_undo` keeps the name #539 gave it; its rows say what the undo will do. The forecast is computed from the recurrence rule. The store may list different slots at undo. The undo itself SHALL check the actual recreated series with the listed occurrences' occurrence dates or starts before attempting exception writes.

The forecast SHALL model each recorded window from a proven stored first slot, positive finite duration, and one simple daily or weekly rule in an unchanged recurrence time zone at undo. A weekly rule with more than one distinct weekday is outside the model. The 20,000-slot limit applies to expansion from the first slot to one second past the last recorded window, before filtering to those windows. The projection SHALL exclude a start exactly at the window end and abstain within one second of that edge when the times differ. Uncertain window starts, overlapping end times at the window start and rule starts on the local rule-end day also cause abstention. The forecast SHALL compare the in-window anchor and kept slots before counting absent edit slots. These model conditions do not apply to the #560 note in a real delete, though a failed capture or no detached record still give no note. A dry run gives it only for a row whose preview capture ran, which needs one simple daily or weekly rule, a positive finite duration, no offset change from a day before the first occurrence through the local day of the series' last slot or end date (through the end of the windows when the series runs past them, as an open rule does), no end date before the windows' end on the local day of the last expanded slot or of the rule's next slot, the first occurrence within the listing ranges, an expansion within the slot cap and room in the 16-listing budget. There, as in the forecast, a slot exactly at a window end is left out and the projection goes on, while a slot within a second of a window start, a slot within a second of a window end but not at it, or a slot's end within a second of a window start stops it. What was measured on #560 was a daily series of ten occurrences with an end date, on `main`. Read from the code, not measured: a series with an end date before the windows' end gets no note in a dry run when that end date falls on the local day of its last expanded slot or of the slot one period after it; for a series that repeats every day that is every such end date (one any later would have given another occurrence), and for a weekly series it is those two days only. Other reasons it can abstain include a stand-in or unproven first slot, failed capture or no detached record, an unfollowed rule, an offset change and a kept slot absent from the projection. A delete without the note can still come back from its rules alone.

With span `all`, a batch dry run SHALL use the existing requested-ID state to answer each ordinary preview row and separate series identities to decide whether to forecast. A forecast key keeps the identifier through the part before `/RID=`, or the whole identifier when that marker is absent. The preview SHALL skip a forecast after a successful earlier row of the same series or after a successful earlier row whose series cannot be identified. A requested ID that differs from the resolved ID without an external identifier tying the row to a series counts as unknown, as does the first-edited-occurrence deletion route. The preview SHALL decide from the event, capture windows and call state whether to admit a forecast capture, and admit at most 16 additional store listings per call for that purpose. A later delete may use a differently placed capture window. A dry run with span `future` gives no forecast.

The count of occurrences deleted on their own SHALL leave out one unaccounted slot for each recorded edited occurrence whose recorded slot a plain occurrence also keeps (a stale record) and that starts at an unaccounted slot, each slot for one record at most (#659); where such an occurrence starts at no unaccounted slot the count SHALL be left as it is. The start does not prove which slot the occurrence left: where an edit moved it onto a slot deleted on its own while the slot it left is not unaccounted (outside the windows, or named by another record), the count is one too low, a known limit.

#### Scenario: A floating edit comes back as on main

- **WHEN** a weekly timed series has no time zone, a later occurrence is retitled and another later occurrence is moved and both edits are captured using the slots as recorded, then the whole-series delete is undone
- **THEN** the undo leaves the calendar and answer `main`'s run of the same sequence leaves: if the instant reading leaves either record off the recreated rule, the series comes back from its rules and the undo text says the recorded exceptions did not match; when both records match listed slots and the capture passes the consistency check, undo attempts to restore matching edits as one-off events, skipping edits at the recreated first slot and applying the existing rollback handling if a write fails

##### Example: a floating edit comes back as on main

- **GIVEN** six weekly occurrences at 10:00 in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, the third retitled and the fourth moved an hour while the series had no time zone
- **WHEN** the whole series is deleted and the delete is undone, through this server and through `main`
- **THEN** both leave the same calendar and answer: at `Asia/Taipei` and `America/Los_Angeles` the outcome is not applied and the six slots are back; at `UTC` it is restored with exceptions, 0 stayed deleted and 2 one-off events

##### Example: H1

- **GIVEN** a host at `+08:00`, a daily series at 06:00 with no time zone, its second occurrence retitled, the whole series then moved one day later, and the new first occurrence deleted on its own, the series object refreshing
- **WHEN** the whole series is deleted and the delete is undone
- **THEN** the calendar and the answer are `main`'s

#### Scenario: A series with a time zone is read as before

- **WHEN** a series has a time zone, one occurrence is retitled, the whole series is moved later the same day, and the series is deleted whole and the delete undone, or the retitled occurrence is deleted through its own identifier and that delete undone
- **THEN** the identifier is read as an instant only, and the undo does what it does on `main`

##### Example: S1

- **GIVEN** a host at `Asia/Taipei` and a daily series at 06:00 with time zone `Asia/Taipei`, its second occurrence retitled, then the whole series moved to 22:00 the same day
- **WHEN** the whole series is deleted and the delete undone
- **THEN** the series comes back from its rules alone with all six occurrences, and the undo text says the recorded exceptions did not match

#### Scenario: A plain and an edited occurrence recorded at the first slot

- **WHEN** a record of a whole-series delete that holds a plain and exactly one edited occurrence at the series' first slot is undone, its series having one rule the undo follows and every recorded slot a slot of that rule, at least one slot the rule gives inside the windows not accounted for by the record, the edited occurrence starting inside the windows, and the record read either through the series object, or through a stand-in of a series none of whose rules ends by count, the edited occurrence starting neither before the stand-in nor elsewhere than within a second of an unaccounted slot
- **THEN** the series comes back with that occurrence as a separate one-off event at its start, with its edit, the first occurrence from the rule, every unaccounted slot removed and every other recorded exception applied as on `main`; the answer counts the occurrence among the one-off events, says what it was, and counts one slot fewer as deleted on its own than `main`; where no occurrence falls under known limit (a) or (b) of the requirement, every slot inside the windows is as it was before the delete (an edited occurrence whose own slot is outside them comes back from the rule there, as exceptions outside the windows do) and that count is true; the answer gives that count and says it can be off by one or more, and, where the record holds other edited occurrences, that it can be off by one for each of them, in either direction

##### Example: #560 known limit, a second stale record past the window

- **GIVEN** a weekly series with no end in each zone, its 111th occurrence (C) and 221st (D) retitled before a whole move 110 weeks later, so C's stale `/RID=` names the moved first slot and D's names C's own slot, D starting past the window; the 50th deleted on its own
- **WHEN** its record is undone on a fresh in-memory store
- **THEN** it is written back, and as the known limits (a) and (b) say: the count of occurrences deleted on their own is 0 where one stayed deleted, the 50th stays deleted, and D comes back beside the rule's plain occurrence at its own slot; the answer gives the hedge on the other edited occurrences (the record holds D); recorded as current behaviour (the limits' cause and the issue that tracks recording the slot are in the requirement)

##### Example: #560 known limit, a record at a later plain slot

- **GIVEN** a weekly series of eight in each zone, its 2nd (C) and 4th (D) occurrences retitled, then the whole series moved one week later, nothing deleted, so D's stale `/RID=` names the moved third slot, which a plain occurrence keeps
- **WHEN** its record is undone on a fresh in-memory store
- **THEN** it is written back and the calendar is the calendar before the delete, and the count of occurrences deleted on their own is 0, as none was: D's record is stale (its slot is also kept) and D starts at an unaccounted slot, so that slot is not counted (#659; until then the count read 1); the answer gives the hedge on the other edited occurrences, which names no direction

##### Example: #659 a stale record at a later plain slot is not counted as deleted

- **GIVEN** a daily and a weekly series of six in each zone, one occurrence retitled on its own and the whole series then moved by one whole period, so that occurrence's stale `/RID=` names another slot of the moved series that a plain occurrence keeps and not the first slot: moved later with the third or the fifth occurrence retitled, or moved earlier with the second retitled; in two further records one other occurrence was deleted on its own
- **WHEN** each record is undone on a fresh in-memory store
- **THEN** the decision is not a write-back, the retitled occurrence comes back as a one-off at its start, the calendar is the calendar before the delete, and the count of occurrences deleted on their own is 0, or 1 in the two records with an occurrence deleted on its own: the slot the retitled occurrence left is unaccounted for and the occurrence starts at it, so it is not counted

##### Example: #659 the count is left where the edited occurrence starts at no unaccounted slot

- **GIVEN** a weekly series of six in each zone, its third occurrence retitled and moved two hours later by its own edit, then the whole series moved one week later, so its stale `/RID=` names the moved second slot, which a plain occurrence keeps, and it starts at no slot of the series
- **WHEN** its record is undone on a fresh in-memory store
- **THEN** the calendar is the calendar before the delete and the count of occurrences deleted on their own is 1 where none was: the record cannot show that the removed slot is the one the occurrence left

##### Example: #659 an unaccounted slot is left out for one record at most

- **GIVEN** a record of six weekly slots, the first, second, third and fifth kept, with two edited occurrences recorded at the second and the third slot that both start at the fourth
- **WHEN** it is restored
- **THEN** the fourth and the sixth slot are removed, both occurrences are written back as one-offs, and the count of occurrences deleted on their own is 1: one unaccounted slot is left out, for one record

##### Example: #659 the written-back record's start is set aside first

- **GIVEN** a written-back record of six weekly slots, the first, third, fourth and sixth kept: C recorded at the first slot and starting at the second; D recorded at the third slot and starting at the second too
- **WHEN** it is restored
- **THEN** the count of occurrences deleted on their own is 1: of the two unaccounted slots one is left out for C, and D, whose start is taken already, leaves none out

##### Example: #659 known limit, an edit moved onto a slot deleted on its own

- **GIVEN** a record of five weekly slots in the window, the third deleted on its own, and an edited occurrence whose own slot is past the window, moved by its own edit onto the third slot's time, its stale `/RID=` naming the fifth slot, which a plain occurrence keeps
- **WHEN** it is restored
- **THEN** the third slot is removed and the occurrence written back as before, and the count of occurrences deleted on their own is 0 where one stayed deleted: the occurrence starts at the only unaccounted slot, so that slot is left out although it is not the slot the occurrence left (recorded as current behaviour; before #659 the count read 1)

##### Example: #665 a stale record outside the windows is written back

- **GIVEN** a weekly series of six moved two weeks later, and a daily series of six moved three days later, in each zone, the second occurrence retitled before the move, so its stale `/RID=` names a slot before the window the delete checks; in a second record of each the fifth occurrence was also deleted on its own
- **WHEN** each record is undone on a fresh in-memory store
- **THEN** the capture holds the retitled occurrence apart (no record compared with the series), the decision is not a write-back of #560, the occurrence comes back as a one-off at its start with its edit, the calendar is the calendar before the delete, and the count of occurrences deleted on their own is 0, or 1 in the records with the fifth deleted

##### Example: #665 a stray that starts at an unaccounted slot is written back

- **GIVEN** a record of six weekly slots with the second not kept, and an edited occurrence recorded two weeks before the window that starts at the second slot
- **WHEN** it is restored
- **THEN** the second slot is removed, the occurrence is written back as a one-off, and the count of occurrences deleted on their own is 0

##### Example: #665 a stray that starts at no unaccounted slot is left to the rule

- **GIVEN** the same record with the edited occurrence recorded after the window, starting in turn off the rule's slots, at a kept slot's time, and at the series' first slot
- **WHEN** each is restored
- **THEN** no one-off is written, the second slot is removed and counted as 1 deleted on its own, as before #665, and the answer does not say the first occurrence was edited or deleted

##### Example: #665 a stray recorded at or after the first slot is left to the rule

- **GIVEN** a record of six weekly slots with the second not kept, and an edited occurrence recorded the week after the window that starts at the second slot; and the same record with the occurrence recorded before the series' first slot, read through a stand-in
- **WHEN** each is restored
- **THEN** no one-off is written and the second slot is counted as 1 deleted on its own: the first may be an occurrence of a later week moved onto a slot deleted on its own, which the rule brings back at its own slot, and a delete through a stand-in may have left the occurrence in place

##### Example: #560 known limit, two records name one slot

- **GIVEN** a written-back record of four weekly slots, the first kept: C recorded at the first slot, starting at the second; E1 recorded at the third, starting at the fourth (its own); E2 recorded at the third, starting there (its own); nothing deleted on its own
- **WHEN** the restore runs
- **THEN** the second, third and fourth slots are removed and C, E1 and E2 are written back, the calendar as it was, but the count is 1 deleted on its own where none was (the further term of known limit (a)); the answer gives the hedge on the other edited occurrences

##### Example: #560 known limit, a stale record whose own slot is past the window

- **GIVEN** a weekly series with no end in each zone, moved one week later after its 2nd occurrence (C) and others were retitled, so each retitled occurrence's stale `/RID=` names the moved slot one before its own; three records: D (the 210th) naming the 209th moved slot, which was deleted on its own, D's own slot past the window; a chain, E (the 209th) naming the 208th moved slot, deleted on its own, and D naming E's own slot, D's own slot past the window; and D (the 101st) naming the 100th moved slot, deleted on its own, D's own slot inside the window
- **WHEN** each record is undone on a fresh in-memory store
- **THEN** each is written back, C at its own slot with its edit and the deleted slot still deleted; the first two count 0 deleted on their own where one stayed deleted and have two events at D's own slot (known limits (a) and (b)), the third counts 1 and has D alone at its own slot; each answer gives the hedge on the other edited occurrences

##### Example: #560 moved one period later

- **GIVEN** a daily series of six occurrences at 06:00 and a weekly one of six, each with a time zone, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, the second occurrence retitled, then the whole series moved later by one day (daily) or seven days (weekly), the edited occurrence keeping its `/RID=` at its old slot
- **WHEN** its record, captured as a whole-series delete through the series object, is undone on a fresh in-memory store
- **THEN** the calendar is the calendar before the delete, event for event, the second occurrence a one-off with its edit; the outcome counts 0 stayed deleted and 1 one-off event, and the answer ends with the #560 sentence; `main`'s restore of the same record leaves five occurrences, none at the second moved slot

##### Example: #560 edited occurrence moved before the first slot

- **GIVEN** the same series with the second occurrence edited to start an hour before the first, then moved one period later, so it starts before the moved first slot while its recorded slot is that slot
- **WHEN** its record, captured through the series object, is undone on a fresh in-memory store
- **THEN** the calendar is the calendar before the delete: the edited occurrence a one-off an hour before the first, the second slot empty

##### Example: #560 later move read through a stand-in

- **GIVEN** the same series in each zone, daily and weekly, ending by an end date on its last occurrence's day, with its first occurrence deleted on its own and its third retitled, then moved one period later, so the third occurrence's recorded slot is the stand-in's slot and it starts after the stand-in
- **WHEN** its record, captured through the stand-in, is undone on a fresh in-memory store
- **THEN** the calendar is the calendar before the delete, the third a one-off with its edit; `main`'s restore of the same record leaves nothing at the third occurrence's slot

##### Example: #560 restorer writes the colliding record back

- **GIVEN** a record whose kept slot is the first of four weekly slots, with one edited occurrence C recorded at the first slot that starts at the second and another, B, edited at the third, the fourth deleted on its own, the write-back decided
- **WHEN** the restore runs on a recreated series that generates the four slots
- **THEN** the second, third and fourth slots are removed, C and B are written as one-off events (C's record passed to the write as recorded), nothing is rolled back, and the answer counts 1 stayed deleted and 2 one-off events and ends with the #560 sentence and, the record holding B, the hedge on the other edited occurrences, with no sentence that the first occurrence was kept from the rule

##### Example: #560 record with other exceptions

- **GIVEN** a daily series of six whose second occurrence is retitled, then moved one day later, and its third retitled after the move; once more with its fifth also deleted on its own; and once with the third retitled before the move too, its `/RID=` stale at the second slot
- **WHEN** its record, captured through the series object, is undone on a fresh in-memory store
- **THEN** in each the calendar is the calendar before the delete, event for event, the second and the third as one-offs with their edits; the counts are 0, 1 and 0 stayed deleted with 2 one-off events each, and each answer, the record holding the third, gives the hedge on the other edited occurrences; `main`'s restore loses the second

##### Example: #560 shapes the record cannot tell apart come back as before

- **GIVEN** a weekly series in each zone: the second occurrence retitled and moved by its own edit onto the third's slot, the third deleted on its own, then the series moved a week later; the series moved two weeks with the third retitled on its own slot and the second deleted on its own (the same record); and the second retitled and moved an hour off its slot, then the series moved a week later
- **WHEN** each record is undone on a fresh in-memory store
- **THEN** each calendar is the calendar before the delete, the edited occurrence a one-off with its edit, and the counts of occurrences deleted on their own are 1, 1 and 0; and Y's record from a history where the second occurrence was retitled, not deleted, its stale `/RID=` before the window: both are written back with their edits, nothing is counted as deleted on its own and the calendar is the calendar before the delete (#665; `main` loses both, counting 2)

##### Example: #560 the colliding edited occurrence written back and its own delete undone

- **GIVEN** a weekly series of six with a time zone, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its second occurrence C retitled, the whole series moved one week later, then its fourth occurrence B retitled and deleted through its own identifier, then the whole series deleted
- **WHEN** the series' delete is undone and then B's
- **THEN** the series' answer counts 1 stayed deleted and 1 one-off event (C), B's undo writes B back as a one-off with its edit, and the calendar is the calendar before B's delete with both edits; `main` leaves no occurrence at C's slot and counts 2 stayed deleted

##### Example: #560 a refused series undo and the occurrence's own undo

- **GIVEN** the same series and sequence with a weekly rule the undo does not follow (on the first Monday of the month)
- **WHEN** the series' delete is undone and then B's
- **THEN** the series' undo is refused for the rule, nothing written; B's undo writes B back as a one-off with its edit, the series still deleted

##### Example: #560 the colliding record written back beside another edited occurrence

- **GIVEN** the same series with B retitled and not deleted
- **WHEN** the series' delete is undone
- **THEN** C and B come back as one-off events with their edits, nothing counted as deleted, the calendar as before the delete; the answer gives the hedge on B, though the count is right here

##### Example: #560 several unaccounted slots are written back

- **GIVEN** a weekly series of six in each zone, its record colliding at the first slot with the edited occurrence starting at the second slot; once with every other slot kept, and once with the second and third both missing and the edited occurrence starting at the third
- **WHEN** the decision runs
- **THEN** both are written back; the unaccounted slots of the second are the second and the third

##### Example: #560 another edited occurrence's slot is not unaccounted

- **GIVEN** the colliding record of that weekly series with another edited occurrence recorded at the third slot and starting at the second; with another recorded at the second and starting at the third; and with another recorded and starting at the fourth
- **WHEN** the decision runs
- **THEN** another record's recorded slot is not unaccounted, where it starts does not matter, and each leaves a slot unaccounted and is written back

##### Example: #560 the answer hedges its count where the record holds other edited occurrences

- **GIVEN** a written-back record of four weekly slots holding C alone (the third kept, the second and fourth unaccounted for); the same with B edited at the third; and a record on `main`'s path holding B alone
- **WHEN** the restore runs and the answer is built
- **THEN** C alone: no hedge, and the answer says the count is worked out from the record and can be off by one or more, and that where the slot C left is outside the window the series can also bring back a plain occurrence at that slot, apart from C at its start; with B: the hedge, that the count can be off by one for each other edited occurrence, in either direction, and that any of them can come back beside a plain occurrence at its own slot outside the window; on `main`'s path: neither

##### Example: #560 a batch answer hedges where a written-back record holds other edited occurrences

- **GIVEN** batch answers over two written-back series: neither record holding another edited occurrence; one holding one; both; and over one written-back series whose record holds one
- **WHEN** the batch answer is built
- **THEN** the first gives no hedge; the second the hedge beginning "The record of one of those series"; the third the hedge beginning "The records of 2 of those series"; the last the hedge beginning "That record"; every batch answer says the count above is worked out from the records of those series

#### Scenario: A colliding record that cannot be restored as it stands is refused

- **WHEN** a record that holds a plain and an edited occurrence at the series' first slot leaves no slot unaccounted for, holds more than one edited occurrence at the first slot, belongs to a series with more than one rule or one the expansion does not follow, has its edited occurrence starting outside the windows, or, read through a stand-in, has it starting at no slot the record leaves unaccounted for; or a batch holds such a record
- **THEN** the undo is refused before anything is written, the entry stays on top of the history, the answer gives the reason without a calendar name or identifier and ends with the way to give it up with discard_id, and discard_id then removes it; a batch is refused whole before any calendar is read, `restore_available` included, and `undo_history` lists the entry as one whose undo will be refused

##### Example: #560 no unaccounted slot is refused

- **GIVEN** a weekly series of six in each zone, its record colliding at the first slot with every slot kept; and with the only slot missing from the kept ones another edited occurrence's recorded slot; and, through the `undo` tool on a store, a record with every slot kept, single and in a batch above an older entry
- **WHEN** the decision runs, and the record is undone
- **THEN** each is refused for no unaccounted slot; through the tool nothing is written and the entry stays on top

##### Example: #560 an edited occurrence that starts outside the windows refuses

- **GIVEN** a weekly series of 215 in each zone, moved 209 weeks later, so the 210th occurrence's stale `/RID=` names the moved first slot while it starts 1,463 days after it, past the window; the fourth deleted on its own; and, for the decision, records whose colliding occurrence starts an hour past the window or between a count rule's two windows
- **WHEN** the record is undone on a fresh in-memory store, and the decision runs
- **THEN** the undo is refused because the edited occurrence starts outside the windows and nothing is written

##### Example: #560 an earlier move read through a stand-in refuses

- **GIVEN** a daily and a weekly series ending on a date, in each zone, its second occurrence moved by its own edit to two hours after the third's slot, then the whole series moved one period earlier, the first and the fourth deleted on their own, the series deleted through the stand-in (the moved third)
- **WHEN** the record is undone on a fresh in-memory store
- **THEN** the undo is refused because, read through a stand-in, the edited occurrence does not start at a slot the record leaves unaccounted for, and nothing is written

##### Example: #560 the refusals come before main's path

- **GIVEN** the colliding record of that weekly series with another edited occurrence recorded half an hour after the third slot, read through a stand-in with a rule ending by count; with the colliding edit an hour before the stand-in; and with two edited occurrences at the first slot
- **WHEN** the decision runs
- **THEN** each is refused, for the count, the edit before the stand-in and the two records at the first slot, though through the series object the first record takes `main`'s path


##### Example: #560 a recorded slot off the rule takes main's path

- **GIVEN** a weekly series of six at 10:00 in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its record colliding at the first slot, with another edited occurrence recorded half an hour after the third slot; and the colliding record with a weekly rule on a weekday the first occurrence is not on
- **WHEN** the decision runs
- **THEN** the first is `main`'s path; the second is refused, its rule not followed


##### Example: #560 a refused member refuses the batch before any calendar read and restore_available

- **GIVEN** a batch of a one-off delete and a refused whole-series delete, in each of the three zones, on a manager whose access gate refuses every calendar read
- **WHEN** the batch is undone through the `undo` tool, plainly and with `restore_available`
- **THEN** both answers are the batch refusal, not the access refusal a calendar read (the restore destinations, or the split of `restore_available`) would have given; the store logs no read, save or remove, and the entry stays on top


##### Example: #560 undo_history says what the undo will do

- **GIVEN** a refused and a written-back whole-series delete record of a weekly series, each alone and in a batch with another record, and a record without a collision
- **WHEN** `undo_history` lists them
- **THEN** the refused ones say the undo will be refused and that discard_id gives the entry up, the written-back ones say the edited occurrence comes back as a one-off with its edit, and the record without a collision is listed word for word as `main` lists it


##### Example: #560 a refused undo keeps its entry and discard_id removes it

- **GIVEN** each refused shape (no unaccounted slot; a stand-in with a rule ending by count; a stand-in with the edit an hour before it; the colliding occurrence starting two days past the window; a stand-in with the colliding occurrence starting an hour after the only unaccounted slot), in each of the three zones, recorded as a single delete and as a member of a batch above an older entry
- **WHEN** the delete's advance note is built, `undo_history` lists the entry, `undo` is called and then `undo` with discard_id set to the top entry
- **THEN** the advance note says the undo is refused for that reason; `undo_history` lists the entry as one whose undo will be refused for it; the undo writes nothing, the entry stays on top and its answer is the refusal for that reason (in a batch, the whole batch's), without the calendar name or the series identifier, ending with the way on; discard_id then removes it and the older entry is on top


#### Scenario: An edited first occurrence keeps the earlier path

- **WHEN** the record's edited occurrence at the first slot is the first occurrence itself, so the first slot is not also kept
- **THEN** the restore takes `main`'s path: the first occurrence is kept from the rule, without its edit, and the answer says so

##### Example: #560 genuinely edited first occurrence

- **GIVEN** a record whose kept slots are the second to fourth slots and whose one edited occurrence is at the series' first slot
- **WHEN** the restore runs on a recreated series that generates the four slots and the undo's answer is rendered
- **THEN** nothing is removed, no one-off event is written, and the answer reports the first occurrence as kept from the rule, without its edit, as on `main`


#### Scenario: A colliding record read through a stand-in with an edit before the stand-in is refused

- **WHEN** the record of a whole-series delete was read through a stand-in and its edited occurrence recorded at the first slot starts before the series' start by a second or more
- **THEN** the undo is refused, writing nothing and keeping its entry

##### Example: #560 an edit before the start read through a stand-in refuses

- **GIVEN** the daily series in each zone with its second occurrence edited to start an hour before the first and moved one day later, its record captured as read through a stand-in; and the decision for edits one hour and one second before, at and one second after the start, at the unaccounted second slot, half a second after it and an hour after it
- **WHEN** the record is undone on a fresh in-memory store, and the decision runs
- **THEN** the undo is refused for the edit before the stand-in and nothing is written; the decision refuses an hour and a second before for the edit before the stand-in, refuses at and a second after the start and an hour after the second slot because the edited occurrence does not start at an unaccounted slot, and writes back at the second slot and half a second after it; through the series object it writes back in every case


#### Scenario: A count-ended series read through a stand-in is refused

- **WHEN** the record of a whole-series delete, colliding at its first slot, was read through a stand-in and a rule of the series ends by count, an open rule beside it included
- **THEN** the undo is refused, writing nothing and keeping its entry; through the series object a count does not refuse

##### Example: #560 a count read through a stand-in refuses

- **GIVEN** a daily series and a weekly one, each of six occurrences at 06:00 ending by count, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, once alone and once with an open rule beside the count, its first occurrence deleted on its own and its third retitled, then moved one period later, its record captured through the stand-in
- **WHEN** the record is undone on a fresh in-memory store
- **THEN** the undo is refused for the count and nothing is written


#### Scenario: An edit made while the series had its zone

- **WHEN** a later occurrence is retitled while its series has a time zone, the zone is then cleared without changing the generated slots, another later occurrence is deleted on its own, and the whole-series delete is undone with both slots within the recorded window and the capture passing the consistency check
- **THEN** the edit comes back as a one-off event and the deleted occurrence stays deleted, as on `main`

#### Scenario: The undo of an occurrence's delete after its series was restored

- **WHEN** an occurrence edited on its own was deleted, the whole series was deleted and restored, and the occurrence's delete is undone
- **THEN** the calendar and both answers, outcomes and texts, are those of `main`'s run of the same sequence, except where the series' record holds a plain and an edited occurrence at its first slot (#560): then the series' undo is decided as that exception says: where it writes the colliding occurrence back, the occurrence's own undo finds its slot free (#321) and writes it back as a one-off event with its edit, and the calendar ends as it was before the occurrence's delete; where it is refused, writing nothing, the occurrence's undo writes it back as a one-off event with the series still deleted

##### Example: C1 the older record writes its edit as on main

- **GIVEN** a weekly series with a time zone, its second and fourth occurrences retitled, its zone then cleared at the same times, the second deleted through its own identifier, then the whole series deleted, on a host at `+08:00`, `-08:00`, `+05:45` or UTC
- **WHEN** the series' delete is undone and then the second occurrence's delete
- **THEN** the calendar and both answers are `main`'s: the series comes back with the fourth as a one-off and the second's slot empty, and the second undo writes the second occurrence once with its edit

##### Example: C1 no second event after a move

- **GIVEN** the same series moved three hours later after the second occurrence was edited and before the fourth was, then given no time zone, the second deleted through its own identifier, then the whole series deleted
- **WHEN** the series' delete is undone and then the second occurrence's delete
- **THEN** the calendar and both answers are `main`'s, with no two events at one start

##### Example: MA is as on main

- **GIVEN** the second and fourth occurrences of a weekly series edited while it had no time zone, the second deleted through its own identifier, then the whole series deleted, on a host at `+08:00`, `-08:00`, `+05:45` or UTC
- **WHEN** the series' delete is undone and then the second occurrence's delete
- **THEN** the calendar and both answers are `main`'s: away from offset 0 two events at the second occurrence's start, `main`'s own; at UTC one

#### Scenario: The delete forecasts a restore from the rules alone

- **WHEN** the delete records a whole series and its captured edit has a slot absent from the eligible model of the restore listings, with in-window anchor and kept slots accounted for
- **THEN** the answer forecasts that undo applies none of the recorded exceptions, with the count, and a real batch lists the series row in `rules_alone_on_undo` unless a recorded structural refusal suppresses the batch's forecast
- **AND** an eligible span `all` preview shows the note in the series row and in returned date-range rows that inherit its answer

##### Example: the delete forecasts a floating edit

- **GIVEN** six weekly occurrences at 10:00 before any offset change, its first slot proven, the third retitled and the fourth moved while the series had no time zone, both edits captured inside the modelled window
- **WHEN** the whole series is deleted
- **THEN** the forecast counts both edits at `Asia/Taipei` and `America/Los_Angeles`, and gives no note at UTC

##### Example: the dry run skips a series after deleting its edited first occurrence

- **GIVEN** a batch preview names the first edited occurrence and its series, and the requested ID for the occurrence resolves to a different ID
- **WHEN** the first row previews a deletion and the ordinary series preview picks a stand-in as on main
- **THEN** the series row keeps the ordinary preview answer and the forecast reads no capture for it

##### Example: the dry run identifies an opaque occurrence by its external identifier

- **GIVEN** a preview's earlier deleting row has an opaque occurrence ID and an external identifier shared with the series through its RID suffix
- **WHEN** the preview reaches the series and an unrelated series
- **THEN** it skips the earlier row's series and can forecast the unrelated one

##### Example: the dry run skips later forecasts after an unidentified earlier row

- **GIVEN** a preview's earlier deleting row was requested by a RID from an old series identifier but resolved to a different identifier without an external series key
- **WHEN** the preview reaches later rows
- **THEN** those rows still have their ordinary preview answers and no forecast is attempted

##### Example: the daily rule starts exactly at the window end

- **GIVEN** a simple open daily rule with a stable offset and a projected start exactly at the end of the delete window
- **WHEN** the forecast checks the projected listing
- **THEN** it excludes that start and can count the missing slot of an edited occurrence within the window

#### Scenario: The delete forecasts what the undo does with a collision

- **WHEN** the delete records, with a forecast anchor or through a stand-in, a whole series whose capture collides at its first slot
- **THEN** the forecast is the undo's own decision, given as an `undo_note` with no count: the write-back of the edited occurrence as a one-off with its edit, saying the undo is refused after the write where the recreated series does not start at the recorded start or lacks a recorded slot, or the refusal with its reason; a dry run through a stand-in gives none; the note and the undo's answer agree; in a batch, a refused row clears every row's forecast and the call's own `undo_note` says its undo will be refused, real and dry run

##### Example: the delete forecasts the colliding record written back

- **GIVEN** a weekly series with a time zone in `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its second occurrence retitled and the whole series then moved seven days later, captured at its whole-series delete with its first slot observed
- **WHEN** the anchor forecasts its record, the call's forecast records it as a whole-series delete row, and the record is undone
- **THEN** each gives the write-back, though the projection places every recorded slot, and the note says the occurrence is expected back as a one-off with its edit where the undo's answer says it came back so

##### Example: a delete through a stand-in forecasts what the undo does with the collision

- **GIVEN** a weekly series in `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its third occurrence retitled, the whole series moved seven days later, its first occurrence deleted on its own, captured through the stand-in with no forecast anchor, ending by an end date
- **WHEN** the single delete and a real batch row forecast its record, and the record is undone; then with a rule ending by count, and with the edit an hour before the stand-in, each alone and in a batch with the written-back record; and a dry run reaches the series through the stand-in
- **THEN** the write-back, then the refusal for the count and for the edit before the stand-in, each agreeing with the undo; a batch holding a refused record gives no row forecast and keeps the refusal for the call's note; with neither a stand-in nor an anchor none is given, a batch whose undo would refuse for a span future delete gives none, and the dry run has no anchor through the stand-in and gives none

##### Example: the delete forecasts a refused undo

- **GIVEN** the weekly series in each zone with its second occurrence retitled, moved seven days later, and its fourth retitled with an identifier that also names the moved first slot (two records claim it)
- **WHEN** the anchor forecasts its record and the record is undone
- **THEN** the forecast is the refusal for two records at the first slot, and the undo refuses with the same reason

##### Example: the rules-alone answer names a stand-in

- **GIVEN** an undo outcome that applied none of the recorded exceptions, once for a record read through the series object and once for one read through a stand-in
- **WHEN** the single undo's answer and a batch's answer are rendered
- **THEN** the series-object answer is `main`'s sentence word for word; the stand-in answer says the series was recreated from its first remaining occurrence, that an occurrence deleted on its own earlier comes back where the recreated rule gives its slot and that those before the first remaining occurrence stay deleted; a batch with both names them in separate sentences

##### Example: the dry run forecasts the colliding record written back

- **GIVEN** the same series in `Asia/Taipei`
- **WHEN** the dry run's preview capture (`SeriesDeleteAnchor.preview`) runs on it
- **THEN** the preview lists the series and gives the write-back, in the dry run's words, agreeing with the undo

##### Example: no collision forecast for an edited first occurrence or a later slot

- **GIVEN** two records of a weekly series in `Asia/Taipei`: its first occurrence retitled and not moved; its third occurrence retitled and the series moved seven days later (#659)
- **WHEN** the anchor forecasts each record
- **THEN** neither gives a collision forecast

##### Example: the collision note has no count

- **GIVEN** the forecast of a write-back and of a refusal
- **WHEN** `delete_event` returns each, and a real `delete_events_batch` and its dry run return the write-back
- **THEN** each note is the builder's sentence for it, with no count, naming the occurrence recorded at the series' first slot

##### Example: a refused row clears the batch's forecasts

- **GIVEN** a batch with a written-back row, a refused row and a row with a count forecast
- **WHEN** the real call (span all and span future) and the dry run (in two orders) return their notes, and the forecast queue records them in either order
- **THEN** no row has a forecast and the call's `undo_note` says its undo will be refused, restoring none of its rows, `restore_available` not applying, with the reason


<!-- @trace
source: idd-539-fix7
updated: 2026-11-22
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventBatchDeletionSource.swift
  - Sources/CheICalMCP/EventDeletionSource.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/DeletedOccurrenceCheck.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/DeleteUndoFollowWiringTests.swift
  - Tests/CheICalMCPTests/DetachedOccurrenceSpanTests.swift
  - Tests/CheICalMCPTests/EventRangeQueryTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FakeSeriesExceptionsStore.swift
  - Tests/CheICalMCPTests/Helpers/SeriesUndoOnMain.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/OccurrenceOriginWiringTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/UndoBatchWiringTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/WholeSeriesUndoChainOnMainTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->
<!-- @trace
source: idd-560-first-slot-claimed-twice
updated: 2026-12-06
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoBatchRestoreTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->
<!-- @trace
source: idd-560-fix1
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/EventKitManager+SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/DeleteUndoTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->
<!-- @trace
source: idd-560-fix2
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->
<!-- @trace
source: idd-560-fix3
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsUndoHandlerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-fix4
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
  - Tests/CheICalMCPTests/AccessGateOrderDispatchTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FakeSeriesExceptionsStore.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560StandInCells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/StandInRulesAloneTextTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-colliding-exception-yields
updated: 2026-12-07
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsStoreSource.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
tests:
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560Cells.swift
  - Tests/CheICalMCPTests/Helpers/FloatingSeriesUndoMatrix560StandInCells.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastWiringTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-yield-b
updated: 2026-12-07
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
-->
<!-- @trace
source: idd-560-yield-c
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - Sources/CheICalMCP/EventKit/EventKitErrorSanitizer.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastHandlerTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
-->
<!-- @trace
source: idd-560-collision-one-off
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Sources/CheICalMCP/EventKit/UndoManager.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
-->
<!-- @trace
source: idd-560-one-off-b
updated: 2026-12-08
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+UndoGuard.swift
  - Sources/CheICalMCP/Server.swift
tests:
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - Tests/CheICalMCPTests/CollisionChainUndoTests.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
-->
<!-- @trace
source: idd-560-one-off-c
updated: 2026-12-09
code:
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
tests:
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Tests/CheICalMCPTests/CollisionYieldTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
-->
<!-- @trace
source: idd-560-limits-as-conditions
updated: 2026-12-10
code:
  - mcpb/manifest.json
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/SeriesDeleteForecastTests.swift
  - README.md
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - README_zh-TW.md
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - CHANGELOG.md
  - Sources/CheICalMCP/Server.swift
-->
<!-- @trace
source: idd-560-answer-off-by-one
updated: 2026-12-10
code:
  - CHANGELOG.md
  - mcpb/manifest.json
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/Server.swift
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Tests/CheICalMCPTests/CollisionRefusalHandlerTests.swift
-->
<!-- @trace
source: idd-560-drop-673-forecast
updated: 2026-12-10
code:
  - mcpb/manifest.json
  - Sources/CheICalMCP/EventKit/UndoEventOutcome.swift
  - Tests/CheICalMCPTests/UndoBatchRestoreTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/Server.swift
  - README.md
  - Tests/CheICalMCPTests/SeriesExceptionsRestorerTests.swift
  - CHANGELOG.md
  - Sources/CheICalMCP/EventKit/DeleteUndo.swift
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Tests/CheICalMCPTests/UndoForecastDocsTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
-->
---
<!-- @trace
source: idd-659-stale-record-count
updated: 2026-12-10
code:
  - Tests/CheICalMCPTests/UndoSlotComparisonScalingTests.swift
  - CHANGELOG.md
  - mcpb/manifest.json
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - README.md
  - Tests/CheICalMCPTests/UndoSlotComparisonWiringTests.swift
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - Sources/CheICalMCP/Server.swift
  - README_zh-TW.md
-->
<!-- @trace
source: idd-665-stray-records
updated: 2026-12-11
code:
  - .claude/rules/mcp-binary-version-testing.md
  - CHANGELOG.md
  - README.md
  - README_zh-TW.md
  - Sources/CheICalMCP/EventKit/CollisionYield.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptions.swift
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift
  - Tests/CheICalMCPTests/FloatingSeriesUndoMatrixTests.swift
  - Tests/CheICalMCPTests/ZonedSeriesUndoOnMainTests.swift
  - mcpb/manifest.json
-->


### Requirement: Records follow an item the undo of its delete recreated

The undo of a delete writes a new item from the record's snapshot; on iCloud the store gave it a new identifier (measured for a one-off event, a reminder and a series), and the rule below does not assume it. The `.deleteEvent` and `.deleteReminder` records SHALL hold the identifier the removed item had (for an event with rules, the series' identifier without a `/RID=` part), read before the removal, in a single delete and in every row of a batch delete. After the undo of such a record wrote the new item, the server SHALL move every undo and redo record that names the removed identifier to the new identifier, in the cases of this closed list and in no other:

1. the undo of a one-off event's delete, when the event was written;
2. the undo of a whole series' delete, when the series was recreated from its rules alone, or with its recorded exceptions and no occurrence edited on its own came back as a separate event;
3. the undo of a reminder's delete, when the save returned (a save that threw but that a new store finds counts as returned);
4. each member of a batch undo, by the three cases above, right after that member was written.

In every case both identifiers SHALL be non-empty and differ. The undo of one occurrence's delete, of a move that split one occurrence out, of the rule-less record of one occurrence, and of a move that fell back to copy and delete SHALL NOT move records. A failed undo, a series whose exceptions failed and was rolled back, and an occurrence whose slot its series already holds SHALL NOT move records. The record of a whole-series update that undo could restore (#263) SHALL NOT be moved: it was recorded against the series as it was, with its occurrences, so its undo looks up the removed identifier and, while that identifier no longer resolves (as on iCloud, measured), answers not found and keeps the record, which `discard_id` gives up; where the records follow, the delete's undo does not mention it; it is flagged only in the case below, where it alone can bring the delete's sentence. A record that names the series by the own identifier of one of its occurrences (`<series>/RID=…`), which is the record of a whole-series move made through that identifier (#426), is neither moved nor flagged, and its undo, once the calendar it moves the series back to is found (a missing one is refused first, as for every move), answers the generic not-found while the removed identifier no longer resolves (as on iCloud) (a stated limit). An update made through an occurrence's own identifier (#428) is recorded as the marker of an update that touched the series, whose undo is refused and the record discarded before any lookup. The identifier a delete record holds names an item that no longer exists and SHALL never be rewritten. Event records and reminder records SHALL be rewritten separately: an event identifier never rewrites a reminder record, nor the reverse. The undo of a reminder's delete SHALL give the new identifier, ` (new ID: <id>)`, after the title and before any note on fields the store holds differently; when the identifier reads back empty the answer has no such part. A record that follows is checked like any undo; it can be refused for fields that the recreate or this server's own later operations changed, with the comparison's text, which names this server's own later operations among the possible sources (#540).

When the undo of a whole series' delete brought at least one occurrence edited on its own back as a separate event, no record SHALL follow. When the recreated series reads back under the removed identifier, nothing SHALL be flagged either: the older records still name the series that exists. Otherwise the server SHALL flag every undo and redo record that names the removed series and whose undo looks the series up: a create, an update of a one-off event, an in-place move, and a whole-series update that undo could restore. A delete record, a batch, the record of an update that touched the series and that undo does not restore (its undo is refused and the record discarded before any lookup), and the record of a move by copy SHALL NOT be flagged or counted: a move by copy names its copy, and its undo restores the original first and only then looks the copy up, reporting a copy it does not find under its recorded identifier as not found (for a split move whose occurrence's slot its series already holds it writes nothing and does not look the copy up, and a restore that fails stops before the copy is looked up), so it never answers the not-followed text (#559). The flag SHALL belong to the record, survive every operation that keeps the record, and go when the record goes. Limits, stated and not changed: when the store gives the recreated series the removed identifier and occurrences edited on their own came back as separate events, nothing is flagged, and the undo of the series' create, when its checks pass (#236), then deletes the recreated series and leaves those events, as before this requirement (not seen on iCloud, where the recreated series had a new identifier); and the undo of a flagged update or move whose calendar to restore is also missing answers the calendar-missing refusal first, not the not-followed text. When at least one record was flagged, the answer of a single delete's undo SHALL end with: `Older undo entries of this series were not moved to the recreated series, because <n> of its occurrences that had been edited on their own came back as separate events. An undo of such an entry that is not found will answer that, and the entry can only be given up with discard_id.` For the members of a batch undo that flagged records, the batch's answer SHALL carry the batch form, with `<n>` summed over those members: at its end when the batch was restored whole, followed by what was kept when a partial restore (#287) kept items; the text of a batch undo that stops part-way SHALL carry it for the members it restored, before the failed item's own error. The batch form is for one member `Older undo entries of a recurring event this batch recreated were not moved to its recreated series, because <n> of its occurrences that had been edited on their own came back as separate events.`, for `<k>` members `Older undo entries of <k> recurring events this batch recreated were not moved to their recreated series, because <n> of their occurrences that had been edited on their own came back as separate events.`, each followed by ` An undo of such an entry that is not found will answer that, and the entry can only be given up with discard_id.` A batch whose members flagged nothing SHALL answer the text it answered before. The undo of a flagged record that is not found SHALL answer, in place of the generic not-found: `Cannot undo: the recurring event '<title>' was deleted and then recreated by an undo as a new series, and occurrences of it that had been edited on their own came back as separate events, so the series this entry names no longer exists. This entry was not moved to the new series. Nothing was written and this history entry was kept. To go on, ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id.` None of these texts SHALL hold an identifier, a calendar or account name, a date, or any title but the entry's own recorded title, shown as undo texts show titles.

#### Scenario: A one-off event's create record follows its delete's undo

- **WHEN** `create_event`, `delete_event` and `undo` ran, and the event reads back under a new identifier
- **THEN** the create record names the new identifier, and the next undo removes the recreated event

##### Example: the closed list of the follow rule

| Removed | New | Occurrence record | Outcome | Follow to |
|---|---|---|---|---|
| `A` | `B` | no | none (one-off) | `B` |
| `S` | `T` | no | series from rules | `T` |
| `S` | `T` | no | series with exceptions, 0 separate events | `T` |
| `S` | `T` | no | series with exceptions, 1 separate event | none (flagged) |
| `S` | `S` | no | series with exceptions, 1 separate event | none (not flagged) |
| `A` | `B` | yes | occurrence one-off | none |
| `A` | none | no | slot already held | none |
| empty | `B` | no | none | none |
| `A` | `A` | no | none | none |

#### Scenario: A series whose edited occurrences came back as separate events is not followed

- **WHEN** a series created in this session was deleted whole, and the delete's undo brought at least one occurrence edited on its own back as a separate event and recreated the series under another identifier
- **THEN** the create record keeps its identifier and is flagged, the delete's undo ends with the sentence above, and the create record's undo, not found, answers the flagged text, writes nothing and stays on top

##### Example: the flag goes with its entry

- **GIVEN** a flagged create record on top of the undo stack
- **WHEN** it is discarded with `discard_id` and undo runs again
- **THEN** the record under it, which carries no flag, answers the generic not-found when it is not found

##### Example: what is flagged

- **GIVEN** an undo stack holding, for series `S`, a create record, a whole-series move record, a #263 whole-series update record and the marker of an update that touched the series, with a create record of another event among them, and a redo stack holding a delete record of `S`
- **WHEN** the records of `S` are flagged
- **THEN** the create, the move and the #263 update are flagged and counted (3); the marker, the delete record and the other event's record are not

#### Scenario: A batch says it for its members

- **WHEN** the undo of a batch delete restored a series member that flagged older records
- **THEN** the batch's answer ends with the batch form of the sentence (a partial restore adds what it kept after it), and a part-way text carries it before the failed item's own error, the separate events summed over those members; without such a member the text is the one of before

##### Example: the batch form

| Members that flagged | Their separate events | End of the batch's answer |
|---|---|---|
| none | — | no sentence |
| 1 | 2 | `Older undo entries of a recurring event this batch recreated were not moved to its recreated series, because 2 of its occurrences …` |
| 2 | 1 and 3 | `Older undo entries of 2 recurring events this batch recreated were not moved to their recreated series, because 4 of their occurrences …` |

#### Scenario: A whole-series update record is not moved

- **WHEN** a series was updated whole in the shape undo restores (#263), deleted whole, and the delete was undone with no occurrence coming back as a separate event
- **THEN** the create record follows the recreated series, the #263 update record keeps the removed identifier, and its undo, while the removed identifier no longer resolves, answers not found and keeps the record

##### Example: the rewrite after a recreate leaves the #263 record

- **GIVEN** an undo stack holding a create record that names `S`, and a redo stack holding a #263 update record and a create record that name `S`
- **WHEN** `S` is replaced by `T` as a recreate
- **THEN** the create records name `T` and the #263 update record still names `S`, inside a batch too; replaced as the same event (#435, #484), a #263 update record names `T`

#### Scenario: An occurrence's delete is not followed

- **WHEN** the undo of `.deleteOccurrence` or of a split move writes the occurrence as a one-off event
- **THEN** no record is rewritten: the series' records keep naming the series

#### Scenario: A reminder's create record follows its delete's undo

- **WHEN** `create_reminder`, `delete_reminder` and `undo` ran
- **THEN** the undo's answer gives ` (new ID: <id>)` after the title, the create record names that identifier, and the next undo removes the recreated reminder

##### Example: the reminder rewrite and the event rewrite stay apart

- **GIVEN** a create-reminder record and a create-event record that both name `X`, and a delete-reminder record that holds `X`
- **WHEN** the reminder identifier `X` is replaced by `Y`
- **THEN** the create-reminder record names `Y`, the create-event record and the delete-reminder record still hold `X`

#### Scenario: A batch follows member by member

- **WHEN** the undo of a batch delete restores its members, or stops part-way
- **THEN** each restored member's older records name its new identifier right after that member was written, and the members not restored keep their records and identifiers


<!-- @trace
source: idd-540-fix1
updated: 2026-11-23
code:
  - Tests/CheICalMCPTests/UndoChangedSourceTests.swift
  - Sources/CheICalMCP/EventKit/UndoGuardErrors.swift
  - README.md
  - CHANGELOG.md
  - README_zh-TW.md
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/UndoChangedSourceDocsTests.swift
  - docs/UNDO_HISTORY.md
  - mcpb/manifest.json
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
### Requirement: Changed-after refusal names the sources it cannot tell apart

When an undo or a redo is refused because a field the write would overwrite or delete was changed after the recorded operation (for a redo, after the undo), and the change can be changed back, the error SHALL NOT claim one source of the change: the post-state check compares the item with the recorded state and does not know who changed it. The undo error SHALL name, as possible sources, another app, the calendar server, and a later operation of this server that has no entry in the undo history now (for example one whose entry was given up with `discard_id`); for a reminder it SHALL also name a failed write of this server that landed later (#274). The redo error SHALL name no source: whether this server can change a completion between an undo and its redo was neither shown nor ruled out. Neither error SHALL tell the reader that whoever made the change decides; each SHALL ask the user whether to change the field back (for an undo, or to give up the undo), as before. A change made back through this server is recorded as an entry of its own above the refused one, and the next undo takes that entry first: the undo error SHALL say so and SHALL say to give that entry up with `discard_id` before running undo again (a change made back in another app records nothing here). A change recorded through this server clears the redo history, so the redo error SHALL ask for the change-back in another app and SHALL name `complete_reminder` for setting the completion through this server (#540 verify round 1). Nothing else about the refusal changes: nothing is written and the record is kept.

#### Scenario: Older record refused after the later record was discarded

- **WHEN** an event is created, then moved to another calendar with `move_events_batch`, the move's entry is given up with `discard_id`, and undo then meets the create record
- **THEN** the undo is refused naming `calendar`, nothing is written, the record is kept, and the error names another app, the calendar server and a later operation of this server without an entry in the undo history as possible sources, and does not say "Whoever made the change"

#### Scenario: Reminder refusal keeps the failed-write source

- **WHEN** the undo of a reminder record is refused because its title was changed after the operation
- **THEN** the error names another app, the calendar server, a later operation of this server without an entry in the undo history, and a failed write of this server that landed later

#### Scenario: Redo refusal names no source

- **WHEN** the redo of a completion is refused because the reminder's completion was changed after the undo
- **THEN** the error names the changed field and no source of the change, asks for the change-back in another app, names `complete_reminder`, nothing is written, and the redo entry is kept

#### Scenario: Change-back through this server before the undo

- **WHEN** the undo of a create record is refused naming `calendar`, and the event is then moved back to its calendar with `move_events_batch`
- **THEN** the move back is a new entry above the create record; the refusal said to give that entry up with `discard_id` before running undo again, and the undo after that removes the event

<!-- @trace
source: idd-540-fix1
updated: 2026-11-23
code:
  - Tests/CheICalMCPTests/UndoChangedSourceTests.swift
  - Sources/CheICalMCP/EventKit/UndoGuardErrors.swift
  - README.md
  - CHANGELOG.md
  - README_zh-TW.md
  - Sources/CheICalMCP/Server.swift
  - Tests/CheICalMCPTests/UndoChangedSourceDocsTests.swift
  - docs/UNDO_HISTORY.md
  - mcpb/manifest.json
-->

---
### Requirement: The occurrence slot check follows a series this server renamed

When one of the writes that move undo records under the requirement "Records follow an identifier this server's calendar change gave" gives a series a new identifier (an in-place move of `move_events_batch`, the undo of that move, and `update_event` under the five conditions of that requirement; the undo of an `update_event`, with or without `keep_later_edits`, also calls the note, but runs on one-off events only and so notes nothing), the server SHALL note, in this process and under the same condition under which it moves the records, a rename from the old event identifier to the event identifier and external identifier after the save, each without a `/RID=` part, with the calendar the series is in after the save. It SHALL note a rename only for a series (an event with rules, detached, or whose new identifier carries `/RID=`), only for an identifier it counts as changed (not empty, not equal, not the same series read through an occurrence of itself), and only once for the same rename; it SHALL keep at most 512 distinct renames, of all series together, dropping the one noted first when another comes (a rename noted again keeps its first place; a chain of renames through a dropped one is cut there); it SHALL NOT change any undo record for this.

The check of whether a series holds the slot of a deleted occurrence (#285, #321) SHALL compare the holders first with the names `main` compares (the recorded series and the series an undo of a whole-series delete recreated from it, found as `main` finds them), unchanged, and then with the names the noted renames give: from the recorded series' own event identifier, the server SHALL move on only by event identifier, along a rename from that identifier and along a recreation link whose recorded event identifier is that identifier, never by external identifier (so a series `main` reaches only through a shared external identifier does not start or join this walk); it SHALL return only names reached through at least one rename: every rename met, also one back to an event identifier already walked, with its own external identifier and calendar, and a series recreated after a rename, by its event identifier. A renamed name SHALL tie a holder to the series by its event identifier in any calendar, and by its external identifier only when the holders are listed in the calendar the rename was noted in and, at the check, as the store this server holds reads it (the read of the recorded calendar just before the check asks for a refresh only when a call of this server marked the store stale since a refresh was last asked for, as a write does and as some failed writes and some reads do, the mark being cleared when the refresh is asked for and not when it finishes; when that read missed the calendar, it marks the store stale and reads again, and that read asks for a refresh; the refresh runs in the background, so a change another app made may not be seen yet), the renamed series' event identifier is found in that calendar and reads back with that external identifier without its `/RID=` part (not found, another external identifier, or a failed lookup, counts as not there); a series recreated from a renamed one ties a holder by its event identifier only. The check SHALL never compare fewer names than `main` compares, so a slot `main` reads as held is held.

Not covered: `update_event` with span `future` from a series' first occurrence and `calendar_name`, which within a Google account moved the whole series under a new identifier (#551), and a whole-series calendar change made through the stand-in of a series whose first occurrence was deleted: neither moves a record nor notes a rename; a series moved to another calendar and left there, since the holders are listed in the occurrence's recorded calendar only (#653); a record that ties its occurrence to the series by the external identifier alone, whether the rename came before or after the whole-series delete and its undo, since the walk starts at the record's own event identifier and follows event identifiers only; and a series in the occurrence's calendar A under an external identifier no rename noted in A, where the occurrence holding the slot can be told only by that external identifier: one back from calendar B under the external identifier a rename noted in B, by any path that keeps it (the undo of the move to B is the path read from the code; another move of this server or a move in another app that keeps it is the same), since that identifier counts only in B, or one whose external identifier alone changed, since a rename is noted only for a new event identifier (a return to A under a new event identifier through one of the writes above notes a rename in A, which is covered while that rename is still kept, not dropped at the cap, the walk from the record's own event identifier reaches it, and, at the check, the renamed series is found in A and reads back with that external identifier; through another app it notes nothing). These get `main`'s result. Redo is out of scope: every event record's redo writes nothing (`redoInstruction`), so no redo gives a series a new identifier.

#### Scenario: A recreated series renamed by a move holds the slot

- **WHEN** one occurrence of a series was deleted, the series was then deleted whole and its undo recreated it from its rules with that slot, a move gave the recreated series new identifiers, and the occurrence delete is undone
- **THEN** the undo writes nothing and says the occurrence is already restored by its series, as it does when no rename happened

##### Example: A recreated series renamed by a move holds the slot

- **GIVEN** an in-memory store where the series `S` was recreated as `E1` and then renamed `G7` (external `X-G7`)
- **WHEN** the delete of its occurrence at the second slot is undone
- **THEN** the outcome is already held and only the series was saved; without the noted rename (`main`), a one-off is written and the slot has two events

##### Example: A rename is noted as a name of the same series

- **GIVEN** `S` recreated as `E1`, then renamed `G7` in calendar `A`, then `G9` in calendar `B`
- **WHEN** the names of `S` are listed
- **THEN** the renamed names are `G7` (A) and `G9` (B) in that order, each with its external identifier, and the names `main` compares are still `E1` alone

##### Example: A rename that keeps the UID still leads to the next one

- **GIVEN** `S` recreated as `E1`/`X1`, renamed `G7`/`X1`, then `G9`/`X9`
- **WHEN** a holder `G9` is at the slot
- **THEN** the slot is held; on `main` it is not

##### Example: A rename never hides a name main reaches

- **GIVEN** a rename `S` → `G7`/`U2`, then the recreations `S` → `E1`/`U1` → `E2`/`U2`
- **WHEN** a holder known as `E2` alone is at the slot
- **THEN** the slot is held, as on `main`

##### Example: No name is noted for an unchanged identifier

- **GIVEN** a rename with no new identifier, an empty one, the same one, the series read through an occurrence of itself (either way), or no old identifier
- **WHEN** it is noted
- **THEN** no rename is in the table

##### Example: A rename noted again keeps its first place

- **GIVEN** the renames `A` and `B` noted in that order, then `A` noted again, then distinct renames up to the cap of 512
- **WHEN** one more distinct rename is noted
- **THEN** `A` is the one dropped and `B` is then the first kept

##### Example: A renamed name does not reach an unrelated series through a shared UID

- **GIVEN** the rename `S` → `G7` (B), the recreation `G7` → `E1`/`V`, and an unrelated recreation `T`/`V` → `T2`
- **WHEN** a `T2` occurrence is at the slot in the occurrence's calendar and the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A rename back to a known event identifier keeps its new UID

- **GIVEN** `S` recreated as `E1`/`X1`, renamed `G7` (B), then back to `E1`/`X9` in the occurrence's calendar, where `E1` is
- **WHEN** an occurrence known there by `X9` with a `/RID=` part alone is at the slot
- **THEN** the slot is held; on `main` it is not

#### Scenario: A renamed UID ties occurrences only in its calendar

- **WHEN** a rename was noted in calendar `B` with the external identifier `U`, and the occurrence is restored into calendar `A`, where an unrelated series with the external identifier `U` has an occurrence at the slot
- **THEN** the occurrence is written, as on `main`; in `B`, while the renamed series is there, an occurrence whose external identifier is `U` with a `/RID=` part holds the slot

##### Example: A renamed UID stops counting once the series left the calendar

- **GIVEN** the rename `S` → `G9`/`U` noted in the occurrence's calendar, after which `G9` moved to another calendar, and an unrelated series with the external identifier `U` in the occurrence's calendar at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A series in another calendar sharing the UID does not hold the slot

- **GIVEN** the rename `S` → `G7`/`U` noted in calendar `B`
- **WHEN** the holder `T`/`U` is listed in calendar `A`, and the holder `Z`/`U/RID=1` in calendar `B`
- **THEN** the first does not hold the slot and the second does; the holder `G7` holds it in either calendar

##### Example: An occurrence known by its external identifier only holds the slot in the renamed calendar

- **GIVEN** a holder at the slot with an unrelated identifier and the external identifier `X-G7/RID=…`, listed in calendar `A`
- **WHEN** the check runs before and after the rename `E1` → `G7` is noted in `A`
- **THEN** it is not held before and held after; at another slot it is not held

##### Example: A renamed UID stops counting once the series reads back with another UID

- **GIVEN** the rename `S` → `E1`/`U` noted in the occurrence's calendar, after which `E1` reads back there as `E1`/`V`, and an unrelated series with the external identifier `U` in that calendar at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

##### Example: A series main reaches only by UID does not start the rename walk

- **GIVEN** a record of `S`/`U`, an unrelated recreation `T`/`U` → `T2`/`V`, and the rename `T2` → `T3`/`W` into the occurrence's calendar, where a `T3` occurrence is at the slot
- **WHEN** the occurrence delete is undone
- **THEN** the occurrence is written, as on `main`

#### Scenario: The renaming writes note the rename before they move the records

- **WHEN** one of the five writes moves the undo records to a new identifier
- **THEN** it notes the rename first, under the condition under which it moves the records, on the table the production store reads

##### Example: The renaming writes note the name before they move the records

- **GIVEN** the source of `updateEvent`, `moveEvent`, the `.updateEvent` and `.moveEvent` undo arms and the `keep_later_edits` event arm
- **WHEN** it is read
- **THEN** each calls `noteSeriesRename` right before `CalendarUndoManager.shared.replaceEventIdentifier`, inside the same condition (the in-place move and its undo with a condition the helper repeats through `identifierChanged`), and no other place calls it

##### Example: The check compares main's names first and scopes a renamed UID to its calendar

- **GIVEN** the source of `seriesHoldsSlot` and of the production store
- **WHEN** it is read
- **THEN** the check compares `store.recreations(of:)` followed by `store.renamedAliases(of:in:)`, and the production store maps each renamed name through `idsForCheck(listedIn:)` with the listing calendar's identifier

---
### Requirement: An occurrence's own delete is refused where the slot check cannot decide

Where the check of whether a series holds the slot of a deleted occurrence (#285, #321) finds the slot held, the undo SHALL refuse instead of answering that the occurrence is already restored when both of these hold, and only then (a closed list; no third condition is inferred from it): (1) the record is of an occurrence edited on its own (detached, or an identifier with `/RID=`); (2) no plain occurrence (one whose identifiers carry no `/RID=`, that is, one that follows the series' rule) of the recorded series, of a series an undo of a whole-series delete recreated from it, or of a name a rename of this server gave it starts within one second of the record's start. The shape of the record's start (its day, its wall-clock time, its distance from the recorded slot) SHALL NOT be read (the maintainer's decision 2026-12-10, after verify round 3). The holder at the recorded slot SHALL NOT decide the answer by its name: a series recreated or renamed from the recorded one is the same series for this check. The refusal SHALL write nothing, SHALL keep the entry (it is not discarded), SHALL name the record's start and its recorded slot, both in the record's zone, each in its own place, SHALL say the slot is the one its record names (the slot may come from the occurrence date) and that it is held by an occurrence of its series which may show elsewhere if it was moved, SHALL say that the check cannot decide whether the occurrence is back and why in one sentence (the recorded slot may be stale after a whole-series move, measured once, or it may be the occurrence's slot come back; the record cannot tell which), SHALL say that no occurrence that follows the series' rule starts at that start and SHALL NOT say that no occurrence of the series starts there, SHALL say to look at the calendar at the start and at the recorded slot and judge, SHALL say that to recreate the occurrence by hand the entry is first given up with `discard_id` and the occurrence then created (a create made first would sit on top of the entry), SHALL NOT advise case by case whether to recreate the occurrence (the maintainer's decision 2026-12-10, comment 7575190858), and SHALL end with the way on that asks the user whether to give the undo up and names `discard_id`. It SHALL apply to the undo of a span `this` delete of one occurrence, to the source of a split move (worded as the move's undo; it SHALL say, as facts and without an instruction, that the copy was not looked up and that, if the copy is still in the calendar it was moved to, it is the only version with the occurrence's edit), and to an occurrence edited on its own deleted by its own identifier as an event. In a batch, the members undone before it SHALL stay undone, the entry SHALL keep the members not yet undone, this one included, and the batch text SHALL say that this member failed before anything of it was written. The accepted cost SHALL be stated by its property, which follows from the rule kept by the maintainer's decision of 2026-12-10 (comment 7573437633), its two examples accepted by comments 7573910288 and 7575190858: every record the rule refuses although its slot really came back, where the held answer was right; with examples, among them an occurrence moved on its own whose slot the series brought back, and an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. It SHALL be stated on these surfaces and only these are required to: the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the #660 section of the release-gate rules. Where the batch undo is described (the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules), the batch case SHALL be stated by its property and SHALL NOT be stated as a closed list of causes: a batch undo undoes its members in turn, and an occurrence's member is decided by this rule when its turn comes, after its series' member was undone when the batch has one: written back when its recorded slot is not held then; refused (nothing written, the members undone before it staying undone, the entry keeping the members not yet undone, this one included, and `discard_id` giving up that whole entry with every member it still holds) when that slot is held and both conditions hold; given the held answer as before when that slot is held and an occurrence that follows the rule starts at its start; examples marked as examples MAY follow: with no series move the series' record normally has that occurrence's slot as deleted on its own (rows of identifiers with `/RID=` run before the series' row), so it is written back; after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused although its real slot stayed deleted. Nothing is written twice, on the first run or on a retry. The shapes not refused, a closed list answered as before, SHALL be the ones the texts list: (a) a plain occurrence of the series, under any of its names, starts at the record's start (the held answer, though it may be another occurrence: one a later whole-series move put there, or one on a store whose occurrences moved on their own carry no `/RID=`); (b) a record that is not of an occurrence edited on its own; (c) a recorded slot that is not held, where the occurrence is written back as a one-off event; (d) a record without an origin, written back with the note that the slot was not checked.

#### Scenario: The own delete of an occurrence edited before a whole-series move

- **WHEN** an occurrence of a daily series was edited on its own, the series was then moved 24 hours later, the occurrence was deleted through its own identifier, and that delete is undone, with or without a whole-series delete and its undo in between
- **THEN** the undo writes nothing, keeps the entry and says that the check cannot decide whether the occurrence is back

##### Example: #660 the own delete of a stale occurrence is refused

- **GIVEN** in-memory stores in Asia/Taipei, America/Los_Angeles and UTC, a daily and a weekly series of six moved by one period, its second occurrence edited before the move and then deleted, the record in the store's zone
- **WHEN** the record is undone through `undoDeleteOccurrence`
- **THEN** it throws an error that keeps the entry and says the check cannot decide, and nothing is saved or removed

##### Example: #660 an edited occurrence deleted as an event in the same shape is refused

- **GIVEN** the daily shape in each of the three zones, recorded as a `.deleteEvent` that carries the occurrence's origin
- **WHEN** it is undone through `recreateDeletedEvent`
- **THEN** the same refusal, nothing written

##### Example: #660 a stale record on a later slot is refused too

- **GIVEN** the weekly shape with the third occurrence edited, its recorded slot the moved series' second slot
- **WHEN** its own delete is undone
- **THEN** the same refusal in each of the three zones

##### Example: #660 a recreated series at the stale slot does not show the occurrence back

- **GIVEN** in each of the three zones the stale daily shape, then the whole-series delete of the moved series whose exceptions keep every slot but the deleted one, undone (the series recreated under a new identifier, the deleted slot still empty)
- **WHEN** the occurrence's own delete is undone, through `undoDeleteOccurrence` and as an event record through `recreateDeletedEvent`
- **THEN** both are refused, nothing written

##### Example: #660 a renamed series at the stale slot does not show the occurrence back

- **GIVEN** in each of the three zones the moved series under a name a rename gave it (`S` → `G7`), the deleted occurrence's start empty
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written; after a plain occurrence under that name is added at the start, the answer is the edited occurrence's held answer

##### Example: #660 an occurrence of the series at the deleted one's start keeps the held answer

- **GIVEN** in each of the three zones the moved series recreated from its rules alone, so a plain occurrence starts at the deleted occurrence's start
- **WHEN** its own delete is undone
- **THEN** the answer is the edited occurrence's held answer

##### Example: #660 shapes outside the two conditions keep the held answer

- **GIVEN** in each of the three zones an occurrence edited in place at its held slot (a plain occurrence at its start), and a record not edited on its own whose slot is held and whose start is empty
- **WHEN** each delete is undone
- **THEN** the edited one answers the edited held answer and the other the held answer

##### Example: #660 a recreation under the same identifier is told by the start

- **GIVEN** the stale shape where the store noted a recreation of the series under its own identifier
- **WHEN** the delete is undone, then undone again after a plain occurrence of the series is added at the deleted occurrence's start
- **THEN** no recreation is listed for the series; the first undo is refused writing nothing, the second answers the edited held answer

##### Example: #660 the refusal reaches the caller and the entry is kept

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape above an older entry
- **WHEN** `undo` is called, then `undo` with `discard_id` set to the top entry's id
- **THEN** the first answer is an error that names the event, says the check cannot decide, says nothing was written and the entry was kept, and ends with the way on, without "already restored"; nothing is saved; the entry is still on top under the same id; the second removes it, leaving the older entry

##### Example: #660 a split move's source in the same shape is refused

- **GIVEN** a `.moveByCopy` split record whose source is the stale occurrence
- **WHEN** `undo` is called
- **THEN** the error is worded as the move's undo, says the copy was not looked up and, if still in the calendar it was moved to, is the only version with the edit, gives no instruction about it, does not say where the copy is, and ends with the way on; nothing is saved; the entry is kept and `discard_id` removes it

##### Example: #660 a batch member in the same shape is refused after the members before it

- **GIVEN** a batch of the stale member and a free member, the free member undone first
- **WHEN** the batch is undone, then undone again
- **THEN** the free member is saved once, the error keeps only the stale member, which is the only one not yet undone, its member error says the check cannot decide, and the second undo is refused again without saving anything

##### Example: #660 a batch keeps the members not yet undone, the refused one included

- **GIVEN** a batch of three members, the stale one in the middle
- **WHEN** the batch is undone three times
- **THEN** the first run saves the last member and keeps the first and the stale one; the second saves the first and keeps the stale one; the third is refused and saves nothing

#### Scenario: The refusal's text lets the reader tell the two readings apart

- **WHEN** the refusal is shown, for an occurrence's own delete, for a split move's source, and for a batch member
- **THEN** it prints the record's start and its recorded slot in the record's zone, each in its own place, says no occurrence that follows the series' rule starts at the start, says the record cannot tell a stale slot from the occurrence's slot come back, says to look at both places, and says to give the entry up with `discard_id` before recreating the occurrence by hand

##### Example: #660 the refusal names the start and the recorded slot in the record's zone

- **GIVEN** the `undo` handler with a `.deleteOccurrence` record of the stale shape in Asia/Kolkata (+05:30, a zone none of the suites runs in), its start 2027-01-17 and its recorded slot 2027-01-16, both at 08:00 UTC
- **WHEN** `undo` is called
- **THEN** the text says it started at `2027-01-17T13:30:00+05:30` and that its record names the slot `2027-01-16T13:30:00+05:30`, held by an occurrence of its series which may show elsewhere, and that no occurrence that follows the series' rule starts at the start; that the recorded slot may be stale after a whole-series move or the occurrence's slot come back, which the record cannot tell; to look at the calendar at the start and at the slot; and that to recreate the occurrence by hand the entry is first given up with `discard_id`. It carries neither time as the host's zone, UTC or Los Angeles would print it (computed on the host that runs it), nor the withdrawn wording, the case-by-case advice included

##### Example: #660 the split-move refusal names the start and the recorded slot in the record's zone

- **GIVEN** a `.moveByCopy` split record of the same shape in Asia/Kolkata
- **WHEN** `undo` is called
- **THEN** the same, and it says to look at the calendar the occurrence was moved from, at the start and at the slot, and does not tell the reader to keep the copy or not to create the occurrence

##### Example: #660 a batch member's refusal names the start and the recorded slot in the record's zone

- **GIVEN** a batch whose member of the same shape in Asia/Kolkata is refused by the store-level undo, its text built by `batchUndoFailure` with the production `describe`
- **WHEN** the batch text is read
- **THEN** the same, with the look and discard-first sentences of the own delete

#### Scenario: The shape of the start is not read

- **WHEN** a record of an occurrence edited on its own has its recorded slot held and no occurrence that follows the rule at its start, whatever its start's day or wall-clock time
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence retitled, carried by a whole-series move and then moved within its day is refused

- **GIVEN** in each of the three zones a daily series moved one day later whose second occurrence had been retitled before the move and then moved two hours within its day through its own identifier, deleted by its own identifier, its recorded slot the moved series' first slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence moved within its day before a whole-series move is refused

- **GIVEN** in each of the three zones a daily series moved two days later whose fourth occurrence had been moved two hours within its day before the move, deleted by its own identifier, its recorded slot a slot of the moved series
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a move by one day into a spring-forward gap is refused

- **GIVEN** a daily 02:30 Los Angeles series moved one day, the deleted occurrence recorded on 2027-03-13 at 02:30 and starting on 2027-03-14 at 03:30, where 02:30 does not exist
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an all-day move from a day with no midnight is refused

- **GIVEN** an all-day daily America/Havana series moved one day, the deleted occurrence recorded on 2028-03-12, a day that starts at 01:00, and starting on 2028-03-13 at 00:00
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a move by one day across a daylight-saving change is refused

- **GIVEN** in America/Los_Angeles across 2027-03-14 and in Pacific/Auckland across 2027-09-26, a daily series moved one day later, the deleted occurrence's start 23 hours after its recorded slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 a fixed-seconds shift across a daylight-saving change is refused

- **GIVEN** in America/Los_Angeles the same shape across 2027-03-14, the deleted occurrence's start 86,400 seconds after its recorded slot
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an all-day stale shape is refused

- **GIVEN** in the zone the suite runs in an all-day record of the stale shape (no zone of its own), its start and its recorded slot both at the host's midnight
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an in-day move in the repeated hour of a fall-back change is refused

- **GIVEN** in America/Los_Angeles an occurrence edited on its own moved from 2027-11-07 01:30 PDT to 01:30 PST, its slot held by a plain occurrence and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

#### Scenario: The accepted cost and the common path

- **WHEN** an occurrence moved on its own has its slot brought back by the series, an occurrence has its slot brought back from the rules alone and the occurrence at that slot is then edited again, or there was no series move at all
- **THEN** the first two are refused (examples of the accepted cost), and the third is written back as before, its slot not held

##### Example: #660 an occurrence moved within its day whose slot is back is refused, the accepted cost

- **GIVEN** in each of the three zones an occurrence edited on its own and moved two hours later, deleted by its own identifier, a plain occurrence of its series at its recorded slot and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence moved by days on its own whose slot is back is refused, the accepted cost

- **GIVEN** an occurrence edited on its own and moved two days later, deleted by its own identifier, a plain occurrence of its series at its recorded slot and none at its start
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written

##### Example: #660 an occurrence edited in place whose slot came back and was edited again is refused, the accepted cost

- **GIVEN** in each of the three zones an occurrence edited in place (its start on its slot) and deleted on its own, its series recreated (a recreation noted) with the occurrence at that slot edited again, so it carries `/RID=`
- **WHEN** its own delete is undone
- **THEN** it is refused, nothing written, the entry kept

##### Example: #660 a delete_events_batch whose series recorded the occurrence's slot as deleted writes the occurrence back

- **GIVEN** a batch of an occurrence edited on its own and moved 30 minutes, recorded as a rule-less `.deleteEvent` (its row first), and its series recorded with exceptions that keep that slot deleted, with no series move
- **WHEN** the batch is undone
- **THEN** the series is restored with the slot deleted, and the occurrence is written back once as a one-off event

##### Example: #660 a delete_events_batch of an occurrence moved on its own beside its series stops at that member, the accepted cost

- **GIVEN** a batch of an occurrence edited on its own and moved 30 minutes, recorded as a rule-less `.deleteEvent` (its row first), and its series recorded without exceptions (its exceptions not captured), with no series move
- **WHEN** the batch is undone, then undone again
- **THEN** the series is restored once, the run stops at the occurrence's member, which is refused (the member error says the check cannot decide) and is the only member kept, no copy of the occurrence is written, and the retry is refused again without writing anything

##### Example: #660 an undo with no series move writes the occurrence back

- **GIVEN** in each of the three zones a series with no move, an occurrence edited on its own in place, moved two hours or moved two days, deleted by its own identifier, so its recorded slot is empty
- **WHEN** its own delete is undone
- **THEN** it is written back as a one-off event, as before

##### Example: #660 the texts say the undo is refused where the check cannot decide

- **GIVEN** a closed table of surfaces: the `undo`, `delete_event`, `delete_events_batch` and `move_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the release-gate rules
- **WHEN** they are read
- **THEN** each states the refusal and its two conditions once; the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the rules also state the accepted cost by its property and both examples, the property and each example pinned; the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules also state the batch case by its property, its opening and each deciding half (written back, refused, the held answer) and what `discard_id` gives up pinned; the `undo` and `delete_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the rules each state once that a batch entry keeps the members not yet undone; the CHANGELOG states the discard-first order; the `delete_event` and `move_events_batch` descriptions, which describe no batch undo, carry no batch-entry clause and no batch sentence; and none carries the withdrawn wording, condition 2's day-grid wording, round 2's stated limits, round 4's case-by-case advice, round 5's closed list of batch causes and round 6's batch wording that presupposed a series' member included

<!-- @trace
source: idd-660-fix6
updated: 2026-12-10
code:
  - Sources/CheICalMCP/EventKit/StaleSlotCheck.swift
  - Sources/CheICalMCP/EventKit/SeriesExceptionsUndo.swift
  - Sources/CheICalMCP/EventKit/EventKitManager+SeriesExceptions.swift
  - Sources/CheICalMCP/EventKit/EventKitManager.swift
  - Sources/CheICalMCP/EventKit/UndoBatchRestore.swift
  - Sources/CheICalMCP/Server.swift
  - mcpb/manifest.json
  - README.md
  - README_zh-TW.md
  - CHANGELOG.md
  - .claude/rules/mcp-binary-version-testing.md
  - Tests/CheICalMCPTests/StaleSlotUndoTests.swift
  - Tests/CheICalMCPTests/StaleSlotRecreatedTests.swift
  - Tests/CheICalMCPTests/StaleSlotUndoHandlerTests.swift
  - Tests/CheICalMCPTests/StaleSlotLimitsTests.swift
  - Tests/CheICalMCPTests/StaleSlotDocsTests.swift
  - Tests/CheICalMCPTests/SeriesExceptionsUndoTests.swift
  - Tests/CheICalMCPTests/SeriesRenameTests.swift
  - Tests/CheICalMCPTests/UndoBatchRestoreTests.swift
  - Tests/CheICalMCPTests/ManifestParityTests.swift
  - Tests/CheICalMCPTests/UndoCalendarMissingTests.swift
  - Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift
-->