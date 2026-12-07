## MODIFIED Requirements

### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo

An occurrence edited on its own may carry its original time after `/RID=` in its event identifier or external identifier. If neither supplies a readable RID, the slot reader falls back to the occurrence date or start. Measured on iCloud (#539), when the occurrence was edited while its timed series had no time zone that time is wall-clock time written as UTC; otherwise it is an instant, and one series can hold both. Every undo SHALL read that time as `main` before #539 reads it (as an instant; an all-day one as its local day): the undo of a whole-series delete, with its capture, restore, consistency check, placement of one-off events, removal of surplus slots and counts, and the check of #321 whether a restored series holds the slot of a deleted occurrence, in the undo of one occurrence's delete and of a split move's source. PR #558 read the time both ways in rounds 0 to 4, in the whole-series undo and then in the check of #321, and each verify round found a shape in which that did worse than `main`. On a host not at offset 0, the record of an occurrence edited while its series had no time zone is then usually no slot of the recreated series, and the undo applies none of the series' exceptions and says the recorded exceptions did not match; in some shapes the record is a slot and is applied, and in some the calendar after the undo has two events at one start. These are `main`'s results; #539 stays open for them. One exception (#560, decided 2026-12-07): when the record of a whole-series delete holds, inside its windows, both an occurrence edited on its own whose recorded slot is the same instant as the series' first slot and an occurrence not edited on its own at that same instant (a plain and an edited occurrence recorded at the same first slot, a collision), the record cannot be applied as it stands. One way such a record arises: if an edited occurrence's `/RID=` stays at its old slot while the whole series is moved later by n whole periods, and the recorded instants line up, the (n+1)-th occurrence's recorded slot is the moved series' first slot (measured on iCloud for the second occurrence after a daily series was moved one day later, on `main`, 2026-11-17; other periods and stores not measured); the recorded slot can also come from an occurrence date or start where no `/RID=` is readable. `main` drops the edit at the series' anchor, removes the slot where the edited occurrence was, and counts that slot as deleted on its own earlier, losing the occurrence. Before anything is written, the undo SHALL decide from the record, with the recorded series start and the recorded rule expanded in the series' own zone (an all-day series or one with no zone in the host's): (a) when a kept or edited recorded slot is not a slot of the recorded rule, `main`'s path, whose check then applies none of the recorded exceptions (a series start the rule does not give is a rule the expansion does not follow, under (c)); (b) otherwise, when exactly one edited occurrence is recorded at the first slot and the series has one rule the expansion follows, the candidates are the slots the rule gives inside the windows that the record does not keep and where no other recorded edited occurrence starts, and the edited occurrence's slot is the candidate it starts at (to within a second), or else the only candidate; with such a slot, only that record SHALL yield: the restore SHALL leave that slot as the rule makes it, write no one-off event for that record and not count it, and apply every other recorded exception as `main` does, and the answer SHALL add that one occurrence edited on its own came back from the rule as a plain occurrence at its own slot, without its edit, without the sentence that the first occurrence was kept from the rule; (c) otherwise the undo SHALL be refused. A record read through a stand-in (#326) SHALL be refused, before (b), when any rule of the series ends by count (the stand-in's record keeps the count and the recreated series starts at the stand-in, so the rule gives as many slots past the series' end as occurrences precede the stand-in, which the record cannot tell apart from occurrences deleted on their own), or when the edited occurrence at the first slot starts before the series' start by a second or more (whether a delete through a stand-in removes occurrences before the stand-in is not measured, #662, #673). A refused undo SHALL write nothing, keep its entry on top of the history and answer with the reason, without a calendar name or an identifier, ending with the way to give the entry up with discard_id; a batch undo with such a member SHALL be refused whole before any member writes, its entry kept (#236 D4). After the write the restore SHALL check the collision again with the recreated series' start: where it collides and the decided slot is not a slot the recreated series generates other than its first, is kept, is where another edited occurrence starts, or none was decided, the recreated series SHALL be deleted again and the undo refused the same way, entry kept. The record SHALL say whether the delete reached the series through a stand-in (#326), from the delete's own resolution, in the single delete, both batch deletes and the delete of an occurrence and the following ones from the first, on either capture branch. The record SHALL also say whether any rule of the series ends by count, as the store reads its rules at the delete, on either capture branch; an open rule beside a count does not change that. When the undo restores a record read through a stand-in from the rules alone (path (a), or any other record that does not match), its answer SHALL say that the series was recreated from its first remaining occurrence, that an occurrence deleted on its own earlier comes back where the recreated rule gives its slot and that those before the first remaining occurrence stay deleted, in a single undo and in a batch; the answer for a record read through the series object is unchanged. The trade-off against `main`: in the refused cases `main` wrote something, in some of them the calendar as before; the count of occurrences deleted on their own stays `main`'s where another edited occurrence's `/RID=` is stale too (#659). A record that does not also hold a plain occurrence at the first slot is not this exception and keeps `main`'s path: an edit of the series' first occurrence itself, and also a record whose plain first occurrence was deleted or edited on its own, which the record cannot tell apart from such an edit (#665). A stale `/RID=` recorded outside the windows is not reached either (#665). This replaces the restore of such a record from the rules alone that the changes idd-560-first-slot-claimed-twice to idd-560-fix4 specified.

A whole-series delete SHALL use its own recorded capture for the forecast without additional store reads. It SHALL parse the forecast anchor and expand the rule only for a recorded whole-series delete and only after any structural batch refusal has been accounted for. When it records a whole-series delete, it SHALL report an `undo_note` with the count of captured edits absent from the predicted restore listings, provided the forecast can model those listings and the count is positive. It SHALL also report an `undo_note`, with no count, when its recorded capture collides as in the exception above (#560) and the delete has a forecast anchor or went through a stand-in, saying what the undo will do: that it is refused, with the reason the refusal gives, or that the edited occurrence is expected back as a plain occurrence at its own slot, without its edit, if the recreated series starts at the recorded start. That note SHALL be decided by the decision the undo makes before writing, from the record and the recorded series start, before the first-slot proof, the baseline and the projection; where that decision is `main`'s path, the count forecast is given as for any record. A delete through a stand-in has no forecast anchor and gives no count; it SHALL give the #560 note from its record and its recorded start, which is the stand-in's, the start the recreated series is built from, in `delete_event` and a real `delete_events_batch`. A dry run SHALL NOT give it through a stand-in: its preview capture runs only through the forecast anchor. The advance note and the undo's answer of one record SHALL agree on every route. A real `delete_events_batch` SHALL give it in `rules_alone_on_undo` and omit all forecast rows if the batch includes a recorded delete of an occurrence and the following ones that makes the batch undo refuse. The forecast is computed from the recurrence rule. The store may list different slots at undo. The undo itself SHALL check the actual recreated series with the listed occurrences' occurrence dates or starts before attempting exception writes.

The forecast SHALL model each recorded window from a proven stored first slot, positive finite duration, and one simple daily or weekly rule in an unchanged recurrence time zone at undo. A weekly rule with more than one distinct weekday is outside the model. The 20,000-slot limit applies to expansion from the first slot to one second past the last recorded window, before filtering to those windows. The projection SHALL exclude a start exactly at the window end and abstain within one second of that edge when the times differ. Uncertain window starts, overlapping end times at the window start and rule starts on the local rule-end day also cause abstention. The forecast SHALL compare the in-window anchor and kept slots before counting absent edit slots. These model conditions do not apply to the #560 note in a real delete, though a failed capture or no detached record still give no note. A dry run gives it only for a row whose preview capture ran, which needs one simple daily or weekly rule, a positive finite duration, no offset change from a day before the first occurrence through the local day of the series' last slot or end date (through the end of the windows when the series runs past them, as an open rule does), no end date before the windows' end on the local day of the last expanded slot or of the rule's next slot, the first occurrence within the listing ranges, an expansion within the slot cap and room in the 16-listing budget. There, as in the forecast, a slot exactly at a window end is left out and the projection goes on, while a slot within a second of a window start, a slot within a second of a window end but not at it, or a slot's end within a second of a window start stops it. What was measured on #560 was a daily series of ten occurrences with an end date, on `main`. Read from the code, not measured: a series with an end date before the windows' end gets no note in a dry run when that end date falls on the local day of its last expanded slot or of the slot one period after it; for a series that repeats every day that is every such end date (one any later would have given another occurrence), and for a weekly series it is those two days only. Other reasons it can abstain include a stand-in or unproven first slot, failed capture or no detached record, an unfollowed rule, an offset change and a kept slot absent from the projection. A delete without the note can still come back from its rules alone.

With span `all`, a batch dry run SHALL use the existing requested-ID state to answer each ordinary preview row and separate series identities to decide whether to forecast. A forecast key keeps the identifier through the part before `/RID=`, or the whole identifier when that marker is absent. The preview SHALL skip a forecast after a successful earlier row of the same series or after a successful earlier row whose series cannot be identified. A requested ID that differs from the resolved ID without an external identifier tying the row to a series counts as unknown, as does the first-edited-occurrence deletion route. The preview SHALL decide from the event, capture windows and call state whether to admit a forecast capture, and admit at most 16 additional store listings per call for that purpose. A later delete may use a differently placed capture window. A dry run with span `future` gives no forecast.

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

- **WHEN** a record of a whole-series delete that holds a plain and an edited occurrence at the series' first slot, whose slot for that edited occurrence the record identifies, is undone, read through the series object, or through a stand-in of a series none of whose rules ends by count and that the edited occurrence does not start before
- **THEN** the series comes back with that occurrence plain at its own slot, without its edit, every other recorded exception applied as on `main`, and the answer says one occurrence edited on its own came back so

##### Example: #560 moved one period later

- **GIVEN** a daily series of six occurrences at 06:00 and a weekly one of six, each with a time zone, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, the second occurrence retitled, then the whole series moved later by one day (daily) or seven days (weekly), the edited occurrence keeping its `/RID=` at its old slot
- **WHEN** its record, captured as a whole-series delete through the series object, is undone on a fresh in-memory store
- **THEN** the record yields to the second moved slot: the outcome is restored with exceptions, 0 stayed deleted, 0 one-off events and one occurrence back without its edit, all six moved slots are back, and the answer ends with that sentence; `main`'s restore of the same record leaves five occurrences, none at the second moved slot

##### Example: #560 edited occurrence moved before the first slot

- **GIVEN** the same series with the second occurrence edited to start an hour before the first, then moved one period later, so it starts before the moved first slot while its recorded slot is that slot
- **WHEN** its record, captured through the series object, is undone on a fresh in-memory store
- **THEN** it yields to the second moved slot, the only candidate, and all six moved slots are back

##### Example: #560 later move read through a stand-in

- **GIVEN** the same series in each zone, daily and weekly, ending by an end date on its last occurrence's day, with its first occurrence deleted on its own and its third retitled, then moved one period later, so the third occurrence's recorded slot is the stand-in's slot and it starts after the stand-in
- **WHEN** its record, captured through the stand-in, is undone on a fresh in-memory store
- **THEN** it yields to the third moved slot and every slot from the stand-in on is back; `main`'s restore of the same record leaves no occurrence at the third occurrence's slot

##### Example: #560 restorer yields only the colliding record

- **GIVEN** a record whose kept slot is the first of four weekly slots, with one edited occurrence recorded at the first slot that starts at the second and another edited at the third, the fourth deleted on its own, and the second slot decided for the first edited occurrence
- **WHEN** the restore runs on a recreated series that generates the four slots
- **THEN** the third and fourth slots are removed, the third's edited occurrence is written as a one-off event, nothing is rolled back, and the answer counts 1 stayed deleted, 1 one-off event and one occurrence back without its edit, with no sentence that the first occurrence was kept from the rule

##### Example: #560 record with other exceptions

- **GIVEN** a daily series whose second and third occurrences are retitled and whose fifth is deleted on its own (and once with nothing deleted), then moved one day later, both edited occurrences keeping stale `/RID=`s, the second's at the first slot and the third's at the second
- **WHEN** its record, captured through the series object, is undone on a fresh in-memory store
- **THEN** only the second yields: the first, second, fourth and sixth slots plain, the third as a one-off event with its edit at its start, the fifth still deleted, no duplicate; `main`'s restore leaves the same calendar without the second slot

##### Example: #560 the colliding edited occurrence restored and its own delete undone

- **GIVEN** a weekly series of six with a time zone, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its second occurrence C retitled, the whole series moved one week later, then its fourth occurrence B retitled and deleted through its own identifier, then the whole series deleted
- **WHEN** the series' delete is undone and then B's
- **THEN** all six moved slots are back, C plain at its own slot, B written back with its edit by its own undo; the series' answer counts 1 stayed deleted, 0 one-off events and C back without its edit; `main` leaves the same calendar without C's slot

#### Scenario: A colliding record whose slot cannot be identified is refused

- **WHEN** a record that holds a plain and an edited occurrence at the series' first slot leaves more than one candidate slot and the edited occurrence starts at none, holds more than one edited occurrence at the first slot, or belongs to a series with more than one rule or one the expansion does not follow
- **THEN** the undo is refused before anything is written, the entry stays on top of the history, the answer gives the reason without a calendar name or identifier and ends with the way to give it up with discard_id, and discard_id then removes it

##### Example: #560 a recorded slot off the rule takes main's path

- **GIVEN** a weekly series of six at 10:00 in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its record colliding at the first slot, with another edited occurrence recorded half an hour after the third slot; and the colliding record with a weekly rule on a weekday the first occurrence is not on
- **WHEN** the decision runs
- **THEN** the first is `main`'s path; the second is refused, the slot not identified

##### Example: #560 the colliding occurrence's slot cannot be identified

- **GIVEN** a weekly series of six at 10:00 in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its record keeping the first, third, fifth and sixth slots, its edited occurrence recorded at the first slot and starting an hour after the second
- **WHEN** the decision runs
- **THEN** it refuses, the slot not identified

##### Example: #560 a refused undo keeps its entry and discard_id removes it

- **GIVEN** each refused shape (the slot not identified; a stand-in with a rule ending by count; a stand-in with the edit an hour before it), in each of the three zones, recorded as a single delete and as a member of a batch above an older entry
- **WHEN** `undo` is called and then `undo` with discard_id set to the top entry
- **THEN** the undo writes nothing, the entry stays on top and its answer is the refusal for that reason, without the calendar name or the series identifier, ending with the way on; discard_id then removes it and the older entry is on top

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

- **GIVEN** the daily series in each zone with its second occurrence edited to start an hour before the first and moved one day later, its record captured as read through a stand-in; and the decision for edits one hour and one second before, at and one second after the start
- **WHEN** the record is undone on a fresh in-memory store, and the decision runs
- **THEN** the undo is refused for the edit before the stand-in and nothing is written; the decision refuses an hour and a second before and yields at and after the start, and through the series object it yields in every case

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
- **THEN** the calendar and both answers, outcomes and texts, are those of `main`'s run of the same sequence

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
- **THEN** the forecast is the undo's own decision, given as an `undo_note` with no count: the yield, with the condition that the recreated series starts at the recorded start, or the refusal with its reason; a dry run through a stand-in gives none; the note and the undo's answer agree

##### Example: the delete forecasts the colliding record yielding

- **GIVEN** a weekly series with a time zone in `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its second occurrence retitled and the whole series then moved seven days later, captured at its whole-series delete with its first slot observed
- **WHEN** the anchor forecasts its record, the call's forecast records it as a whole-series delete row, and the record is undone
- **THEN** each gives the yield to the second moved slot, though the projection places every recorded slot, and the note says the occurrence is expected back plain where the undo's answer says it came back so

##### Example: a delete through a stand-in forecasts what the undo does with the collision

- **GIVEN** a weekly series in `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its third occurrence retitled, the whole series moved seven days later, its first occurrence deleted on its own, captured through the stand-in with no forecast anchor, ending by an end date
- **WHEN** the single delete and a real batch row forecast its record, and the record is undone; then with a rule ending by count, and with the edit an hour before the stand-in
- **THEN** the yield to the third moved slot, then the refusal for the count and for the edit before the stand-in, each agreeing with the undo; with neither a stand-in nor an anchor none is given, and a batch whose undo would refuse for a span future delete gives none

##### Example: the delete forecasts a refused undo

- **GIVEN** the weekly series in each zone with its second occurrence retitled and moved half an hour, moved seven days later, its fourth deleted on its own
- **WHEN** the anchor forecasts its record and the record is undone
- **THEN** the forecast is the refusal, the slot not identified, and the undo refuses with the same reason

##### Example: the rules-alone answer names a stand-in

- **GIVEN** an undo outcome that applied none of the recorded exceptions, once for a record read through the series object and once for one read through a stand-in
- **WHEN** the single undo's answer and a batch's answer are rendered
- **THEN** the series-object answer is `main`'s sentence word for word; the stand-in answer says the series was recreated from its first remaining occurrence, that an occurrence deleted on its own earlier comes back where the recreated rule gives its slot and that those before the first remaining occurrence stay deleted; a batch with both names them in separate sentences

##### Example: the dry run forecasts the colliding record yielding

- **GIVEN** the same series in `Asia/Taipei`
- **WHEN** the dry run's preview capture (`SeriesDeleteAnchor.preview`) runs on it
- **THEN** the preview lists the series and gives the yield to the second moved slot, in the dry run's words, agreeing with the undo

##### Example: no collision forecast for an edited first occurrence or a later slot

- **GIVEN** two records of a weekly series in `Asia/Taipei`: its first occurrence retitled and not moved; its third occurrence retitled and the series moved seven days later (#659)
- **WHEN** the anchor forecasts each record
- **THEN** neither gives a collision forecast

##### Example: the collision note has no count

- **GIVEN** the forecast of a yield and of a refusal
- **WHEN** `delete_event`, a real `delete_events_batch` and its dry run return it
- **THEN** each note is the builder's sentence for it, with no count, naming the occurrence recorded at the series' first slot
