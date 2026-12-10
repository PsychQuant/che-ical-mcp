import Foundation

/// #660: when #321's slot check cannot tell whether a deleted occurrence is back.
///
/// An occurrence edited on its own carries its original slot in its identifier (`/RID=`), and that
/// slot did not move when the whole series was moved (measured once, on iCloud, for a retitled
/// occurrence of a daily series moved 24 hours, #560): after a move by whole periods the recorded slot of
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
/// Rounds 1 to 3 of #660's verify each found another stale shape that a guess at the record's shape let
/// through (a start a whole number of days from the slot at the same wall-clock time: an in-day move after
/// or before a whole-series move, a spring-forward gap, a day with no midnight, a store shifting by fixed
/// seconds). The maintainer's decision of 2026-12-10 removed that guess: the shape of the start is not read.
///
/// The accepted cost: an occurrence moved on its own (within its day or by days) whose slot the series
/// really brought back is refused where `main`'s held answer was right. Its text prints the start and the
/// recorded slot, says to look first, and says that if the occurrence was moved on its own and the series
/// was not moved after that, the occurrence at the recorded slot is it, back, and nothing should be created.
///
/// Not refused, answered as on `main` (a closed list, read from the code):
/// (a) a plain occurrence of the series, under any of its names, starts at the record's start: the held
///     answer, though that occurrence may not be the deleted one (one a later whole-series move put there,
///     or one on a store whose occurrences moved on their own carry no `/RID=`);
/// (b) a record that is not of an occurrence edited on its own: as on `main`;
/// (c) the recorded slot not held: #321's check writes the occurrence back as a one-off event, as on `main`.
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
    /// zone, each in its own place (verify round 2: printing only the start left the reader unable to
    /// apply the caveat for an occurrence moved on its own). Condition 2 rules out only an occurrence that
    /// follows the series' rule at the start, so the text says that much and no more. Ends with the
    /// repo's way on (`SeriesUpdateUndo.wayOn`).
    static func reason(event: String, start: Date, slot: Date, zone: TimeZone, kind: EventRestoreKind) -> String {
        let shown = undoShownTitle(event)
        let named = shown.isEmpty ? "" : " (event '\(shown)')"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        let when = formatter.string(from: start)
        let recorded = formatter.string(from: slot)
        let atSlot = "the occurrence at \(recorded) is its rule slot come back, and nothing should be created again."
        let there = "an occurrence there that follows the series' rule is it, back; one edited on its own there is a different occurrence."
        let which: String
        let look: String
        switch kind {
        case .undoMoveByCopy:
            which = "the move of an occurrence of an event\(named)"
            look = "The copy the move made was not looked up: if it is still in the calendar it was moved to, it is the only version that has the occurrence's edit, so keep it and do not create the occurrence again. If it is not there, before creating anything, look at the calendar the occurrence was moved from, at \(when): \(there) If the occurrence had been moved on its own before the split move and the whole series was not moved after that, \(atSlot) If neither holds, the occurrence can be created again by hand; once it has been, a retried undo is refused again with this text, so give it up then."
        case .recreateDeleted, .recreateDeletedOccurrence, .revertUpdate, .moveBack:
            which = "the deletion of an occurrence of an event\(named)"
            look = "Before creating anything, look at the calendar at \(when), where the deleted occurrence started: \(there) If the occurrence had been moved on its own and the whole series was not moved after that, \(atSlot) If neither holds, it can be created again by hand; once it has been, a retried undo is refused again with this text, so give it up then."
        }
        return "Cannot undo \(which): the check cannot decide whether it is already back. The occurrence had been edited on its own and started at \(when); its identifier records the slot \(recorded), which an occurrence of its series holds, and none that follows the series' rule starts at \(when). If the whole series was moved after the edit, the identifier may still record the original slot (#660; measured once, on iCloud), and the occurrence holding it is then another one, which the check cannot tell from an occurrence moved on its own whose slot came back. Nothing was written and this history entry was kept; older undo entries stay blocked until it is undone or given up. \(look) \(SeriesUpdateUndo.wayOn)"
    }
}
