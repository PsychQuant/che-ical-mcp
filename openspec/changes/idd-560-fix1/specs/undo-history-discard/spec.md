## MODIFIED Requirements

### Requirement: An edited occurrence's recorded slot is read as an instant, and a whole-series delete forecasts its undo

An occurrence edited on its own may carry its original time after `/RID=` in its event identifier or external identifier. If neither supplies a readable RID, the slot reader falls back to the occurrence date or start. Measured on iCloud (#539), when the occurrence was edited while its timed series had no time zone that time is wall-clock time written as UTC; otherwise it is an instant, and one series can hold both. Every undo SHALL read that time as `main` before #539 reads it (as an instant; an all-day one as its local day): the undo of a whole-series delete, with its capture, restore, consistency check, placement of one-off events, removal of surplus slots and counts, and the check of #321 whether a restored series holds the slot of a deleted occurrence, in the undo of one occurrence's delete and of a split move's source. PR #558 read the time both ways in rounds 0 to 4, in the whole-series undo and then in the check of #321, and each verify round found a shape in which that did worse than `main`. On a host not at offset 0, the record of an occurrence edited while its series had no time zone is then usually no slot of the recreated series, and the undo applies none of the series' exceptions and says the recorded exceptions did not match; in some shapes the record is a slot and is applied, and in some the calendar after the undo has two events at one start. These are `main`'s results; #539 stays open for them. One exception (#560): when the record of a whole-series delete that was not read through a stand-in holds, inside its windows, both an occurrence edited on its own whose recorded slot is the same instant as the series' first slot and an occurrence not edited on its own at that same instant (a plain and an edited occurrence recorded at the same first slot), the record SHALL count as not matching the recreated series: the undo SHALL apply none of the recorded exceptions, remove no occurrence and write no one-off event, and SHALL answer that the series was restored from its rules alone. The record SHALL say whether the delete reached the series through a stand-in (#326), from the delete's own resolution, in the single delete, both batch deletes and the delete of an occurrence and the following ones from the first. One way such a record arises: if an edited occurrence's `/RID=` stays at its old slot while the whole series is moved later by n whole periods, the (n+1)-th occurrence's recorded slot is the moved series' first slot (measured on iCloud for the second occurrence after a daily series was moved one day later, on `main`, 2026-11-17; other periods and stores not measured); the recorded slot can also come from an occurrence date or start where no `/RID=` is readable. `main` instead drops the edit at the series' anchor, removes the slot where the edited occurrence was, and counts that slot as deleted on its own earlier. Restoring from the rules alone also gives up the record's other exceptions: an occurrence deleted on its own earlier comes back and one edited on its own comes back without its edit, where `main`'s path would have kept them. A record whose edited first occurrence is not also recorded as kept at that instant (an edit of the series' first occurrence itself) is not this exception and keeps `main`'s path. A record read through a stand-in keeps `main`'s path whatever it holds; what a delete through a stand-in removes is not measured (#662). Shapes of the same loss that this exception does not reach, a stale `/RID=` recorded outside the windows and a record whose plain first occurrence was deleted on its own, keep `main`'s path (#665).

A whole-series delete SHALL use its own recorded capture for the forecast without additional store reads. It SHALL parse the forecast anchor and expand the rule only for a recorded whole-series delete and only after any structural batch refusal has been accounted for. When it records a whole-series delete, it SHALL report an `undo_note` with the count of captured edits absent from the predicted restore listings, provided the forecast can model those listings and the count is positive. It SHALL also report an `undo_note`, with a sentence of its own and no count, when its recorded capture meets the exception above (#560); that reason is decided from the record and the recorded series start, before the first-slot proof, the baseline and the projection. The undo decides the same exception with the recreated series' start, so the two agree when the recreated series reads back with the recorded start, which is not measured on a device. A real `delete_events_batch` SHALL give it in `rules_alone_on_undo` and omit all forecast rows if the batch includes a recorded delete of an occurrence and the following ones that makes the batch undo refuse. The forecast is computed from the recurrence rule. The store may list different slots at undo. The undo itself SHALL check the actual recreated series with the listed occurrences' occurrence dates or starts before attempting exception writes.

The forecast SHALL model each recorded window from a proven stored first slot, positive finite duration, and one simple daily or weekly rule in an unchanged recurrence time zone at undo. A weekly rule with more than one distinct weekday is outside the model. The 20,000-slot limit applies to expansion from the first slot to one second past the last recorded window, before filtering to those windows. The projection SHALL exclude a start exactly at the window end and abstain within one second of that edge when the times differ. Uncertain window starts, overlapping end times at the window start and rule starts on the local rule-end day also cause abstention. The forecast SHALL compare the in-window anchor and kept slots before counting absent edit slots. These model conditions do not apply to the reason of #560 in a real delete, though a delete through a stand-in, a failed capture or no detached record still give no note; a dry run gives it only for a row whose preview capture ran, which needs a simple daily or weekly rule, no offset change inside the windows and room in the 16-listing budget. Other reasons it can abstain include a stand-in or unproven first slot, failed capture or no detached record, an unfollowed rule, an offset change and a kept slot absent from the projection. A delete without the note can still come back from its rules alone.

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

- **WHEN** the record of a whole-series delete read through the series object holds a plain and an edited occurrence at the series' first slot, and the delete is undone
- **THEN** the series comes back from its rules alone with every occurrence, the undo text says the recorded exceptions did not match, and no count of occurrences deleted or edited on their own is given

##### Example: #560 moved one period later

- **GIVEN** a daily series of six occurrences at 06:00 and a weekly one of six, each with a time zone, in each of `Asia/Taipei`, `America/Los_Angeles` and `UTC`, the second occurrence retitled, then the whole series moved later by one day (daily) or seven days (weekly), the edited occurrence keeping its `/RID=` at its old slot
- **WHEN** the whole series is deleted and the delete undone on the in-memory store
- **THEN** the outcome is not applied, with 0 stayed deleted and 0 one-off events, all six moved slots are back, and the text says the series was restored from its rules alone; `main`'s restore of the same record leaves five occurrences

##### Example: #560 edited occurrence moved before the first slot

- **GIVEN** the same series with the second occurrence edited to start an hour before the first, then moved one period later through the series object, so it starts before the moved first slot while its recorded slot is that slot
- **WHEN** the whole series is deleted and the delete undone on the in-memory store
- **THEN** the outcome is not applied and all six moved slots are back; the round-0 head of #560 kept this record on `main`'s path and lost the occurrence

##### Example: #560 restorer record at the first slot

- **GIVEN** a record whose kept slots are the first, third and fourth slots and whose one edited occurrence is recorded at the first slot and starts at the second
- **WHEN** the restore runs on a recreated series that generates the four slots
- **THEN** the outcome is not applied, nothing is removed and no one-off event is written

##### Example: #560 record with other exceptions

- **GIVEN** a daily series whose second and third occurrences are retitled and whose fifth is deleted on its own, then moved one day later
- **WHEN** the whole series is deleted and the delete undone on the in-memory store
- **THEN** every moved slot is back, the fifth among them, the third without its edit, and the text says so; `main`'s restore keeps the fifth deleted and writes the third as a one-off event but loses the second

#### Scenario: An edited first occurrence keeps the earlier path

- **WHEN** the record's edited occurrence at the first slot is the first occurrence itself, so the first slot is not also kept
- **THEN** the restore takes `main`'s path: the first occurrence is kept from the rule, without its edit, and the answer says so

##### Example: #560 genuinely edited first occurrence

- **GIVEN** a record whose kept slots are the second to fourth slots and whose one edited occurrence is at the series' first slot
- **WHEN** the restore runs on a recreated series that generates the four slots
- **THEN** nothing is removed, no one-off event is written, and the first occurrence is reported as kept from the rule, without its edit, as on `main`

#### Scenario: A record read through a stand-in keeps the earlier path

- **WHEN** the record of a whole-series delete was read through a stand-in and holds a plain and an edited occurrence at the series' first slot
- **THEN** the restore takes `main`'s path and the delete gives no note for #560

##### Example: #560 a record read through a stand-in keeps main's path

- **GIVEN** the record of the daily series moved one day later, marked as read through a stand-in
- **WHEN** the restore runs, through the restorer and on the in-memory store in `Asia/Taipei`, `America/Los_Angeles` and `UTC`
- **THEN** the second slot is removed and counted as deleted on its own, the first occurrence is reported as kept from the rule, and five occurrences are left, as on `main`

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

#### Scenario: The delete forecasts a first slot claimed twice

- **WHEN** the delete records, through the series object, a whole series whose capture holds a plain and an edited occurrence at its first slot
- **THEN** the delete gives an `undo_note` for #560, with its own sentence and no count, as a single delete, as a row of `rules_alone_on_undo` in a real batch, and in a span `all` dry run whose preview capture ran

##### Example: the delete forecasts a first slot claimed twice

- **GIVEN** a weekly series with a time zone in `Asia/Taipei`, `America/Los_Angeles` and `UTC`, its second occurrence retitled and the whole series then moved seven days later, captured at its whole-series delete with its first slot observed
- **WHEN** the delete forecasts its undo, as a single delete and as a row of a real batch
- **THEN** each forecasts the first slot claimed twice, though the projection places every recorded slot

##### Example: the dry run forecasts a first slot claimed twice

- **GIVEN** the same series in `Asia/Taipei`
- **WHEN** a span `all` dry run previews its delete
- **THEN** the preview capture runs and the row forecasts the first slot claimed twice

##### Example: no first-slot forecast for an edited first occurrence, a later slot or a stand-in

- **GIVEN** the series with its first occurrence edited itself and not moved, the series with its third occurrence edited and moved seven days later (#659), and the record of the second shape marked as read through a stand-in
- **WHEN** the delete forecasts its undo
- **THEN** none gives a forecast

##### Example: the first-slot note has no count

- **GIVEN** the forecast of a first slot claimed twice
- **WHEN** `delete_event`, a real `delete_events_batch` and its dry run give the note
- **THEN** each note is the #560 sentence, word for word, with no count
