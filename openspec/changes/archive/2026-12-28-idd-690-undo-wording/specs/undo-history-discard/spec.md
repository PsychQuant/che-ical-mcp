## MODIFIED Requirements

### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo

An occurrence edited on its own may carry its original time after `/RID=` in its event identifier or external identifier. If neither supplies a readable RID, the slot reader falls back to the occurrence date or start. Measured on iCloud (#539), when the occurrence was edited while its timed series had no time zone that time is wall-clock time written as UTC; otherwise it is an instant, and one series can hold both. Every undo SHALL read that time as `main` before #539 reads it (as an instant; an all-day one as its local day): the undo of a whole-series delete, with its capture, restore, consistency check, placement of one-off events, removal of surplus slots and counts, and the check of #321 whether a restored series holds the slot of a deleted occurrence, in the undo of one occurrence's delete and of a split move's source. PR #558 read the time both ways in rounds 0 to 4, in the whole-series undo and then in the check of #321, and each verify round found a shape in which that did worse than `main`. On a host not at offset 0, the record of an occurrence edited while its series had no time zone is then usually no slot of the recreated series, and the undo applies none of the series' exceptions and says the recorded exceptions did not match; in some shapes the record is a slot and is applied, and in some the calendar after the undo has two events at one start. These are `main`'s results; #539 stays open for them. One exception (#560, decided 2026-12-07; strategy W, the maintainer's decision of 2026-12-08): when the record of a whole-series delete holds, inside its windows, both an occurrence edited on its own whose recorded slot is the same instant as the series' first slot and an occurrence not edited on its own at that same instant (a plain and an edited occurrence recorded at the same first slot, a collision), the record cannot be applied as it stands. One way such a record arises: if an edited occurrence's `/RID=` stays at its old slot while the whole series is moved later by n whole periods, and the recorded instants line up, the (n+1)-th occurrence's recorded slot is the moved series' first slot (measured on iCloud for the second occurrence after a daily series was moved one day later, on `main`, 2026-11-17; other periods and stores not measured); the recorded slot can also come from an occurrence date or start where no `/RID=` is readable. `main` drops the edit at the series' anchor, removes the slot where the edited occurrence was, and counts that slot as deleted on its own earlier, losing the occurrence. Before anything is written, the undo SHALL decide from the record, with the recorded series start and the recorded rule expanded in the series' own zone (an all-day series or one with no zone in the host's), checking in this order, the first that holds deciding: (1) a record read through a stand-in (#326) SHALL be refused when any rule of the series ends by count (the stand-in's record keeps the count and the recreated series starts at the stand-in, so the rule gives as many slots past the series' end as occurrences precede the stand-in, which the record cannot tell apart from occurrences deleted on their own), or when the edited occurrence at the first slot starts before the series' start by a second or more (whether a delete through a stand-in removes occurrences before the stand-in is not measured, #662); (2) where more than one edited occurrence is recorded at the first slot, or the series has more than one rule or one the expansion does not follow (a series start the rule does not give is such a rule), the undo SHALL be refused; (3) when a kept or edited recorded slot is not a slot of the recorded rule, `main`'s path, whose check then applies none of the recorded exceptions; (4) where no slot the rule gives inside the windows is unaccounted for by the record (not kept and not an edited record's recorded slot; the first slot is kept), the undo SHALL be refused; (5) where the edited occurrence at the first slot starts outside the windows (before their start, past their end, or between a count rule's two windows), or, for a record read through a stand-in, does not start within a second of a slot the record leaves unaccounted for, the undo SHALL be refused; (6) otherwise the record SHALL be written back: the restore SHALL write the edited occurrence at the first slot as a one-off event at its start, with its edit, through the same write as every other recorded edited occurrence, keep the series' first occurrence from the rule without the flag that it was edited or deleted on its own, remove every unaccounted slot as `main` does and apply every other recorded exception as `main` does, and count as deleted on their own the unaccounted slots less one; the answer SHALL count that occurrence among the one-off events and add that it was an occurrence edited on its own whose record named the series' first slot, which came back as a separate one-off event at its start, with its edit, no longer part of the series, while the first occurrence came back from the rule, and that the count of occurrences deleted on their own is worked out from the record, which holds that occurrence's start, not the slot it left, so it can be off by one or more, and that where the slot it left is outside the windows the series can also bring back a plain occurrence at that slot, apart from this one-off at its start; where the record holds other edited occurrences, the answer SHALL add that the count can be off by one for each of them, in either direction, and that any of them whose own slot is outside the windows can come back while its series also brings back a plain occurrence at that slot. The answer names no direction for the written-back occurrence and lists no cases: the known limits below give the conditions (verify r10 row 1; what is written does not change). The write-back does not need to know which unaccounted slot was the edited occurrence's own. The record holds each edited occurrence's start and recorded slot, not its own slot (the slot its series gave it), so (5) checks the premise through the start: a start outside the windows can mean a slot outside them, where the undo leaves the rule's occurrence in place, and after a whole move earlier, read through a stand-in, the slot the occurrence left is before the stand-in, where the recreated series has none, while a later move leaves the occurrence starting at an unaccounted slot. Known limits, stated as conditions on the record, read from the code (the restore counts the unaccounted slots less one; a kept slot is never among them, and a slot two records name counts once) and not measured: (a) the count is one too low for each recorded edited occurrence, the written-back one included, whose own slot is not a slot of the recreated series inside the windows (for example an edit moved it across a window's edge, or its record is stale after a whole move); one too high for each edited occurrence recorded at a later plain occurrence's slot, except that one slot the record leaves unaccounted for is left out of the count for one such record that starts at it (each slot once, and the written-back record's start takes its slot first, #659); one too high for each further edited occurrence recorded at a slot that another record names and no plain occurrence holds (whether a store gives such a record is not measured); and one too high for each edited occurrence whose own slot is inside the windows but which the capture leaves out (one moved more than a year outside them, which the capture never lists; the undo does not bring such an occurrence back; one whose stale `/RID=` lies outside the windows is kept apart and written back only when it starts inside them at an unaccounted slot, #665); the same terms hold on `main`'s path for every recorded occurrence but the colliding one, which `main` loses and counts as deleted on its own; (b) such an occurrence whose own slot the recreated series has outside the windows comes back beside a plain occurrence at that slot that was not there before the delete, as on `main` for every one but the colliding occurrence; (c) the checks of (5) refuse even where nothing falls under (a) or (b): an edited occurrence starting outside the windows (before them, past their end, or between a count rule's two windows), or, read through a stand-in, not within a second of an unaccounted slot (for example its time was edited, or its own slot is another record's recorded slot in a chain of stale records). These limits exist because the record holds each edited occurrence's start, not the slot it left; recording that slot is tracked in #673. For example the edited occurrence moved by its edit onto a slot whose own occurrence was deleted on its own, and the edited occurrence on its own slot with another slot deleted on its own, give the same record, and each calendar comes back as before. The refusals of (1) and (2) come before (3) because a refusal writes nothing and keeps the entry, while (3) through a stand-in with a count recreates occurrences past the series' end that its answer does not name, and with two edited occurrences at the first slot drops all but one edit at the anchor. A refused undo SHALL write nothing, keep its entry on top of the history and answer with the reason, without a calendar name or an identifier, ending with the way to give the entry up with discard_id; a batch undo with such a member SHALL be refused whole before any calendar is read or any member written, before the check of the restore destinations (#248) and before `restore_available` splits the batch, which does not apply to it; its answer SHALL say that the whole batch is refused, that `restore_available` does not apply and that discard_id gives up every item of the entry, and the entry SHALL be kept (#236 D4). After the write, before the check of whether the recorded exceptions match the recreated series, the restore SHALL check a decided write-back against the recreated series as the scenario on a colliding record the recreated series does not match says, and where it fails delete the recreated series again and refuse the same way, entry kept. `undo_history` SHALL list a whole-series delete record from the same decision: a refused single record as `Deleted event: <title> (undo will be refused, writing nothing: <reason>; discard_id gives this entry up)`, a batch holding one as `Batch (<N> operations; undo will be refused, writing nothing, because in one of its series <reason>; discard_id gives up every item of this entry)`, and a record written back, single or in a batch, with `; an occurrence edited on its own whose record names the series' first slot comes back as a separate one-off event at its start, with its edit (#560)` inside its parentheses. The record SHALL say whether the delete reached the series through a stand-in (#326), from the delete's own resolution, in the single delete, both batch deletes and the delete of an occurrence and the following ones from the first, on either capture branch. The record SHALL also say whether any rule of the series ends by count, as the store reads its rules at the delete, on either capture branch; an open rule beside a count does not change that. When the undo restores a record read through a stand-in from the rules alone (path (3), or any other record that does not match), its answer SHALL say that the series was recreated from its first remaining occurrence, that an occurrence deleted on its own earlier comes back where the recreated rule gives its slot and that those before the first remaining occurrence stay deleted, in a single undo and in a batch; the answer for a record read through the series object is unchanged. The `undo_history` line of any other record with exceptions SHALL name an occurrence recorded outside the checked windows among what may not come back (a clause it has since #695). The trade-off against `main`: in the refused cases `main` wrote something, in some of them the calendar as before (in the tests' matrix, 180 cells read through a stand-in, 90 in each of two passes, where the edited occurrence starts before the stand-in, which the delete may have left, so a write-back could add a second one); after a refusal the series stays deleted unless restored by hand. A record that does not also hold a plain occurrence at the first slot is not this exception and keeps `main`'s path: an edit of the series' first occurrence itself, and also a record whose plain first occurrence was deleted or edited on its own, which the record cannot tell apart from such an edit (#665). An edited occurrence whose recorded slot is outside the windows while it starts inside them SHALL be kept in the record apart from the records compared with the recreated series. Where the record is applied, not read through a stand-in, the recreated series' first slot is inside the windows, and such an occurrence's recorded slot is earlier than that first slot by a second or more (so it is no slot of the series) and it starts at an unaccounted slot that no other record has taken, the undo SHALL write it back as a one-off event at its start, with its edit, and SHALL leave that slot out of the count of occurrences deleted on their own. One that starts anywhere else (off the rule's slots, at a kept slot's time, or at the series' first slot, which is never unaccounted) SHALL be left to the rule as before, and so SHALL one recorded and starting outside the windows: its recorded slot may be a true one outside the windows, where the rule brings its own occurrence back. Such occurrences alone SHALL NOT make a record: with no kept and no recorded slot inside the windows the capture gives none, as before (#665, shape (a)). Known limits of the slots taken, read from the code and not measured (#695): where the record has two windows with time between them, the slots in between were not judged, so an occurrence of such a slot moved by its own edit onto a vacated slot inside a window, whose stale `/RID=` names a slot before the series' first one, is written back while the rule brings its own occurrence back in between, one event more than before the delete (one whose `/RID=` still names its own slot in between is left to the rule, and nothing is written at the vacated slot; leaving such a record's occurrences to the rule would remove an occurrence that was only retitled, which the record cannot tell apart); one set of taken slots serves the count and the choice of which such occurrence is written, so a record that takes a slot (#560's colliding record, or a stale record of #659) and starts at the same instant takes it first and the occurrence kept apart is not written; of two kept apart that start at one instant the first in the record's order that meets the conditions above is written, so an earlier one that does not is passed over; and where another edited occurrence's stale `/RID=` names a slot that was deleted on its own and so hides that deletion, leaving out the slot a retitled occurrence left makes the count one too low where it read right before #659. This replaces the restore of such a record from the rules alone that the changes idd-560-first-slot-claimed-twice to idd-560-fix4 specified, and the yield of idd-560-colliding-exception-yields to idd-560-yield-c.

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

##### Example: #695 known limit, a stray of a record whose windows leave a gap is written

- **GIVEN** a record with two windows, the first holding the first three of six weekly slots and the second holding the sixth, the second slot not kept, and an edited occurrence recorded before the series' first slot that starts at the second slot
- **WHEN** it is restored
- **THEN** the occurrence is written back as a one-off and the second slot is removed; if it was the occurrence of the fourth slot, the rule also brings its own occurrence back there, which the record cannot show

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

### Requirement: An occurrence's own delete is refused where the slot check cannot decide

Where the check of whether a series holds the slot of a deleted occurrence (#285, #321) finds the slot held, the undo SHALL refuse instead of answering that the occurrence is already restored when both of these hold, and only then (a closed list; no third condition is inferred from it): (1) the record is of an occurrence edited on its own (detached, or an identifier with `/RID=`); (2) no plain occurrence (one whose identifiers carry no `/RID=`, that is, one that follows the series' rule) of the recorded series, of a series an undo of a whole-series delete recreated from it, or of a name a rename of this server gave it starts within one second of the record's start. The shape of the record's start (its day, its wall-clock time, its distance from the recorded slot) SHALL NOT be read (the maintainer's decision 2026-12-10, after verify round 3). The holder at the recorded slot SHALL NOT decide the answer by its name: a series recreated or renamed from the recorded one is the same series for this check. The refusal SHALL write nothing, SHALL keep the entry (it is not discarded), SHALL name the record's start and its recorded slot, both in the record's zone, each in its own place, SHALL say the slot is the one its record names (the slot may come from the occurrence date) and that it is held by an occurrence of its series which may show elsewhere if it was moved, SHALL say that the check cannot decide whether the occurrence is back and why in one sentence (the recorded slot may be stale after a whole-series move, measured once, or it may be the occurrence's slot come back; the record cannot tell which), SHALL say that no occurrence that follows the series' rule starts at that start and SHALL NOT say that no occurrence of the series starts there, SHALL say to look at the calendar at the start and at the recorded slot and judge, SHALL say that to recreate the occurrence by hand the entry is first given up with `discard_id` and the occurrence then created (a create made first would sit on top of the entry), SHALL NOT advise case by case whether to recreate the occurrence (the maintainer's decision 2026-12-10, comment 7575190858), and SHALL end with the way on that asks the user whether to give the undo up and names `discard_id`. It SHALL apply to the undo of a span `this` delete of one occurrence, to the source of a split move (worded as the move's undo; it SHALL say, as facts and without an instruction, that the copy was not looked up and that, if the copy is still in the calendar it was moved to, it is the only version with the occurrence's edit), and to an occurrence edited on its own deleted by its own identifier as an event. In a batch, the members undone before it SHALL stay undone, the entry SHALL keep the members not yet undone, this one included, and the batch text SHALL say that this member failed before anything of it was written. The accepted cost SHALL be stated by its property, which follows from the rule kept by the maintainer's decision of 2026-12-10 (comment 7573437633), its two examples accepted by comments 7573910288 and 7575190858, which name a move within the day and a slot whose occurrence was edited again; that a move by days is refused too follows from the rule, and no comment names it: every record the rule refuses although its slot really came back, where the held answer was right; with examples, among them an occurrence moved on its own whose slot the series brought back, and an occurrence whose slot the series brought back from its rules alone and whose occurrence at that slot was then edited again. It SHALL be stated on these surfaces and only these are required to: the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the #660 section of the release-gate rules. Where the batch undo is described (the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules), the batch case SHALL be stated by its property and SHALL NOT be stated as a closed list of causes: a batch undo undoes its members in turn, and an occurrence's member is decided by this rule when its turn comes, after its series' member was undone when the batch has one: written back when its recorded slot is not held then; refused (nothing written, the members undone before it staying undone, the entry keeping the members not yet undone, this one included, and `discard_id` giving up that whole entry with every member it still holds) when that slot is held and both conditions hold; given the held answer as before when that slot is held and an occurrence that follows the rule starts at its start, or when it had not been edited on its own; examples marked as examples MAY follow: with no series move the series' record normally has that occurrence's slot as deleted on its own (rows of identifiers with `/RID=` run before the series' row), so it is written back; after a whole-series move the record may name a stale slot that the recreated series holds, and the member is refused although its real slot stayed deleted. Nothing is written twice, on the first run or on a retry. The shapes not refused, a closed list answered as before, SHALL be the ones the texts list: (a) a plain occurrence of the series, under any of its names, starts at the record's start (the held answer, though it may be another occurrence: one a later whole-series move put there, or one on a store whose occurrences moved on their own carry no `/RID=`); (b) a record that is not of an occurrence edited on its own; (c) a recorded slot that is not held, where the occurrence is written back as a one-off event; (d) a record without an origin, written back with the note that the slot was not checked.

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

- **WHEN** an occurrence moved on its own has its slot brought back by the series and nothing that follows the rule starts at its start, an occurrence has its slot brought back from the rules alone and the occurrence at that slot is then edited again, or nothing holds the recorded slot (as when the series was neither moved nor recreated)
- **THEN** the first two are refused (examples of the accepted cost), and the third is written back as before; a series that was not moved is no reason of its own: recreated from its rules alone it can hold the slot, as in the batch example below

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

##### Example: #700 of two that start at one instant the first that meets the conditions is written

- **GIVEN** a record with two windows and, in this order, an occurrence recorded at a slot between them and one recorded before the series' first slot, both starting at one unaccounted slot inside the first window
- **WHEN** the series is recreated
- **THEN** the second is written back at that slot, and the first is left to the rule

##### Example: #690 the held answer of an edited occurrence calls it no duplicate

- **GIVEN** a deleted occurrence that had been edited on its own, whose slot the series holds with an occurrence that is not the edited one
- **WHEN** its undo answers that nothing was written
- **THEN** the answer is, whole, that the series already has an occurrence at the slot, which is not the edited one, so the edit did not come back, and it does not call a one-off event a duplicate: what holds the slot now does not carry the edit; it does not say that the series was restored, since the series may never have been deleted

##### Example: #660 the texts say the undo is refused where the check cannot decide

- **GIVEN** a closed table of surfaces: the `undo`, `delete_event`, `delete_events_batch` and `move_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the release-gate rules
- **WHEN** they are read
- **THEN** each states the refusal and its two conditions once; the `undo` and `delete_event` descriptions, both READMEs, the CHANGELOG and the rules also state the accepted cost by its property and both examples, the property and each example pinned; the `undo` and `delete_events_batch` descriptions, both READMEs, the CHANGELOG and the rules also state the batch case by its property, its opening and each deciding half (written back, refused, the held answer) and what `discard_id` gives up pinned; the `undo` and `delete_events_batch` descriptions, the manifest, both READMEs, the CHANGELOG and the rules each state once that a batch entry keeps the members not yet undone; the CHANGELOG states the discard-first order; the `delete_event` and `move_events_batch` descriptions, which describe no batch undo, carry nothing of what #660 says about a batch: neither that the entry keeps the members not yet undone nor any half of the batch case; and none carries the withdrawn wording, condition 2's day-grid wording, round 2's stated limits, round 4's case-by-case advice, round 5's closed list of batch causes and round 6's batch wording that presupposed a series' member included

### Requirement: Reminder records follow the identifier a list change gave

When a save of `update_reminder`, or of the undo of an `update_reminder` with or without `keep_later_edits`, leaves the reminder under an identifier that is not empty and differs from the one the call or the undone record named, which is not empty either, the server SHALL move every undo and redo record that names the reminder by the old identifier to the new one. `update_reminder` SHALL do so and add its own record in one step of the history, also when the saved reminder cannot be read back; an identifier that reads empty SHALL NOT be given as a new one in that error, nor in the same error of `complete_reminder`; one that is not empty and differs from the identifier passed SHALL be given there, whatever was passed. This is for calls that do not overlap: a second `update_reminder` of the same reminder that starts before the first has answered can leave an entry under an older identifier, and an undo of that entry then answers that the reminder was not found and keeps the entry. Records that name another reminder, records of events, and delete records SHALL keep their identifiers. When the identifier did not change, no record SHALL be rewritten.

The undo SHALL then end its sentence with the new identifier in the form ` (new ID: <id>)`, before any note that the saved reminder could not be read back. When the identifier did not change the answer SHALL be the text it was before this requirement.

#### Scenario: A reminder moved to a list in another account

- **WHEN** `create_reminder`, an `update_reminder` that gives the reminder a new identifier, and two `undo` calls ran
- **THEN** the first undo restores the list, and the second finds the reminder and removes it

##### Example: the records after a move and after its undo

- **GIVEN** a history with a create record of the reminder `other` and, above it, one of the reminder `A`
- **WHEN** the history is given the record of an update that changed `A` to `B`, that record is taken off the stack as an undo takes it, and the history is given the change from `B` to `C`
- **THEN** the next record the history hands out names `C`, and the one below it still names `other`

#### Scenario: The undo of a list change gives the new identifier

- **WHEN** the undo of an `update_reminder` saves the reminder under another identifier
- **THEN** its answer gives that identifier after the text of what was restored, before a note that the saved reminder could not be read back where there is one

##### Example: the text both undos return

The text is made by one function for each undo; that the undo returns it, after the save, is pinned in source and was measured.

| Undo | New identifier | Answer |
|---|---|---|
| plain | none | `Undone: restored reminder 'Rent' to previous state` |
| plain | `NEW-1` | `Undone: restored reminder 'Rent' to previous state (new ID: NEW-1)` |
| `keep_later_edits`, restored `list`, kept `title` | `NEW-1` | `Undone: restored reminder 'Rent' in list; kept the later edits to title (new ID: NEW-1)` |

#### Scenario: A reminder update that keeps the identifier

- **WHEN** the save leaves the reminder under the same identifier, or the identifier reads empty
- **THEN** no record is rewritten and no new identifier is given

##### Example: the same and an empty identifier

| Old | After the save | Records name |
|---|---|---|
| `A` | `A` | `A` |
| `A` | (empty) | `A` |
| (empty) | `B` | `A` |
