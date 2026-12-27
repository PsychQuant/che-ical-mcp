import Foundation

/// #660: when #321's slot check cannot tell whether a deleted occurrence is back.
///
/// An occurrence edited on its own carries its original slot in its identifier (`/RID=`), and that
/// slot did not move when the whole series was moved (measured on iCloud for a retitled
/// occurrence of a daily series moved 24 hours, #560, and for moved ones of a weekly series, #679): after a move by whole periods the recorded slot of
/// an occurrence edited before the move is another slot of the moved series, held by that series' own
/// occurrence there. `main` read that occurrence as the deleted one already back and wrote nothing, while
/// the deleted occurrence's own day stayed empty. The holder proves nothing whichever name the series has
/// now: the recorded one, one an undo recreated from it (its whole-series undo keeps a slot deleted on its
/// own deleted, #285), or one a rename of this server gave it.
///
/// Where #321's check finds the recorded slot held, the undo is refused when both of these hold (a closed
/// list; no third condition is inferred from it):
/// 1. the record is of an occurrence edited on its own (`OccurrenceOrigin.edited`);
/// 2. no plain occurrence (one without `/RID=` in either identifier), that is, none that follows the
///    series' rule, of the recorded series, of one an undo recreated from it, or of one a rename gave it,
///    starts at the record's start: had the occurrence come back at its own slot, it would be there.
/// Otherwise the answer is `main`'s.
///
/// History (until the maintainer's decision of 2026-12-10, comment 7573437633): the rule also read the shape
/// of the start, and rounds 1 to 3 of #660's verify each found a stale shape that guess let through (an
/// in-day move after or before a whole-series move, a spring-forward gap, a day with no midnight, a store
/// shifting by fixed seconds). The shape of the start is not read now.
///
/// The accepted cost, by its property (it follows from the rule kept by the decision of 2026-12-10, comment
/// 7573437633; the examples were accepted by comments 7573910288 and 7575190858): every
/// record the rule refuses although its slot really came back, where `main`'s held answer was right. For
/// example: an occurrence moved on its own whose slot the series brought back; an occurrence whose slot the
/// series brought back from its rules alone and whose occurrence at that slot was then edited again (it
/// carries `/RID=`, so it is not plain); the same histories reached through a split move. Nothing is written.
/// The text says only what the server knows (the start, the slot the record names, that the check cannot
/// decide) and a safe procedure: look at both places, and to recreate by hand, give the entry up with
/// `discard_id` first (decision 7575190858). The holder of the recorded slot is matched by its rule slot, so
/// it may show elsewhere if it was moved; the text says so.
///
/// The batch case, by its property: a batch undo undoes its members in turn (newest first), and an
/// occurrence's member is decided by this rule when its turn comes, after its series' member was undone when
/// the batch has one: written back when its recorded slot is not held then; refused when the slot is held
/// and both conditions hold (nothing written; the members undone before it stay undone; the entry keeps the
/// members not yet undone, this one included, and `discard_id` gives up that whole entry); the held answer
/// as before when the slot is held and an occurrence that follows the rule starts at its start. For example: with no series move, `delete_events_batch` with span `all`
/// runs rows of identifiers with `/RID=` before the others (`DetachedOccurrenceSpan.occurrenceRowsFirst`)
/// and the series' row captures before its delete (`recordingSeriesDelete`), so the series' record
/// normally has that occurrence's slot as deleted on its own and the occurrence is written back; after a
/// whole-series move the record may name a stale slot that the recreated series holds, and the member is
/// refused although its real slot stayed deleted (`StaleSlotRecreatedTests`).
///
/// Not refused, answered as on `main` (a closed list, read from the code):
/// (a) a plain occurrence of the series, under any of its names, starts at the record's start: the held
///     answer, though that occurrence may not be the deleted one (one a later whole-series move put there,
///     or one on a store whose occurrences moved on their own carry no `/RID=`);
/// (b) a record that is not of an occurrence edited on its own: as on `main`;
/// (c) the recorded slot not held: #321's check writes the occurrence back as a one-off event, as on `main`;
/// (d) a record without an origin: written back with the note that the slot was not checked, as on `main`.
///
/// Two shapes next to the refusal (#679); the move was measured on iCloud (2026-12-28), the undo after it was not. An
/// occurrence that had not been edited on its own, deleted on its own, and the whole series then moved by one period
/// (weekly and daily): the deletion does not go with the series and does not stay, every occurrence is there after the
/// move, so the held answer of (b) is right where one of them is at the recorded slot (the first one's slot is before
/// the moved series: (c)). An occurrence moved back by one period on its own and the whole series then moved one
/// period later: the occurrence stays where it was, and the day it belongs to is empty. Where its recorded slot is held
/// and a plain occurrence starts at its start, the held answer of (a) is wrong. That is a known limit: nothing in the
/// record tells it from an occurrence that came back.
enum StaleSlotCheck {
    /// Condition 2, negated: a plain occurrence of the series, under any of its names, starts at the
    /// record's start.
    static func seriesHoldsTheStart(recordedStart: Date, names: [UndoPostState.OccurrenceIDs],
                                    holders: [OccurrenceSlotGuard.SeriesHolder]) -> Bool {
        holders.contains { holder in
            UndoPostState.sameInstant(holder.slot, recordedStart)
                && DetachedOccurrenceSpan.seriesIdentifier(of: holder.ids.eventIdentifier ?? "") == nil
                && DetachedOccurrenceSpan.seriesIdentifier(of: holder.ids.externalIdentifier ?? "") == nil
                && names.contains { UndoPostState.isOccurrence(holder.ids, of: $0) }
        }
    }

    /// Called where #321's check found the recorded slot held, before the held answer: throws the
    /// refusal when both conditions hold. The holders at the record's start are listed only for a record of
    /// an occurrence edited on its own.
    static func refuseIfUndecidable<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, origin: OccurrenceOrigin,
                                                                        kind: EventRestoreKind, length: TimeInterval,
                                                                        calendar: Store.Calendar, in store: Store) throws {
        guard origin.edited else { return }
        let names = [origin.series] + store.recreations(of: origin.series) + store.renamedAliases(of: origin.series, in: calendar)
        let holders = store.slotHolders(at: snapshot.startDate, length: length, in: calendar)
        guard !seriesHoldsTheStart(recordedStart: snapshot.startDate, names: names, holders: holders) else { return }
        throw EventKitError.undoSlotUndecidable(event: snapshot.title, start: snapshot.startDate, slot: origin.slot,
                                                zone: snapshot.timeZone ?? .current, kind: kind)
    }

    /// The refusal's text (`EventKitError.undoSlotUndecidable`). The title is shown through
    /// `undoShownTitle`; the start and the recorded slot are the server's own dates, both in the record's
    /// zone, each in its own place. It says only what the server knows and a safe procedure (verify round 4:
    /// the case-by-case advice on whether to recreate rested on history the server does not have, and
    /// "create, then give up" was the wrong order with this server's `create_event`). "Its record names the
    /// slot": the slot may come from the occurrence date where the identifier carries no `/RID=`. Ends with
    /// the repo's way on (`SeriesUpdateUndo.wayOn`).
    static func reason(event: String, start: Date, slot: Date, zone: TimeZone, kind: EventRestoreKind) -> String {
        let shown = undoShownTitle(event)
        let named = shown.isEmpty ? "" : " (event '\(shown)')"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        let when = formatter.string(from: start)
        let recorded = formatter.string(from: slot)
        let discardFirst = "To recreate the occurrence by hand, first give this entry up with discard_id, then create it: a create made first would sit on top of this entry in the undo history."
        let which: String
        let look: String
        switch kind {
        case .undoMoveByCopy:
            which = "the move of an occurrence of an event\(named)"
            look = "The copy the move made was not looked up; if it is still in the calendar it was moved to, it is the only version that has the occurrence's edit. Look at the calendar the occurrence was moved from, at \(when) and at \(recorded), and judge. \(discardFirst)"
        case .recreateDeleted, .recreateDeletedOccurrence, .revertUpdate, .moveBack:
            which = "the deletion of an occurrence of an event\(named)"
            look = "Look at the calendar at \(when) and at \(recorded) and judge. \(discardFirst)"
        }
        return "Cannot undo \(which): the check cannot decide whether it is already back. Nothing was written and this history entry was kept; older undo entries stay blocked until it is undone or given up. The occurrence had been edited on its own and started at \(when); its record names the slot \(recorded), held by an occurrence of its series (which may show elsewhere if it was moved), and no occurrence that follows the series' rule starts at \(when). The recorded slot may be stale after a whole-series move (#660; measured on iCloud), or it may be the occurrence's true slot come back; the record cannot tell which. \(look) \(SeriesUpdateUndo.wayOn)"
    }
}
