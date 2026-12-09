import Foundation

/// #660: when #321's slot check cannot tell whether the series holds a deleted occurrence.
///
/// An occurrence edited on its own carries its original slot in its identifier (`/RID=`), and that
/// slot does not move when the whole series is moved: after a move by whole periods (measured on
/// iCloud for a daily +24 h move, #560) the recorded slot of an occurrence edited before the move is
/// another slot of the moved series, held by that series' own occurrence there. `main` read that
/// occurrence as the deleted one already back ("already restored by its series") and wrote nothing,
/// while the deleted occurrence's own day stayed empty.
///
/// The check cannot tell this case from a true hold by the identifiers it reads, so where it could be
/// this case the undo is refused instead: nothing is written, the entry is kept, and the answer says
/// why. "Could be this case" is a closed list of three conditions, all of them:
/// 1. the record is of an occurrence edited on its own (`OccurrenceOrigin.edited`);
/// 2. its recorded start is not at its recorded slot (`UndoPostState.sameInstant`): the occurrence
///    did not start where its identifier says it began;
/// 3. every holder at the slot is an occurrence of the recorded series itself, none of a series this
///    server recreated or renamed from it (`store.recreations`, `store.renamedAliases`).
/// Anything else is answered as on `main`: a holder of a recreated or renamed series is #321's own
/// case (an undo of the whole-series delete brought every slot back), and an occurrence edited in
/// place starts at its slot.
///
/// Limit: a store that gives a recreated series the identifier of the removed one. `SeriesRecreations`
/// keeps no link from a series to itself, so its occurrences read as the recorded series' own: a record
/// meeting 1 and 2 is refused there even where an undo of the whole-series delete brought its slot back
/// (`main` answered "held"; both write nothing). iCloud gives a recreated series a new identifier (#538,
/// measured 2026-11-16 and 2026-11-17); other stores are not measured.
enum StaleSlotCheck {
    /// Conditions 1 and 2: whether the record could carry a slot its occurrence never started at.
    /// Checked before the holders are listed again, so no other record lists them twice.
    static func mayBeStale(_ origin: OccurrenceOrigin, recordedStart: Date) -> Bool {
        origin.edited && !UndoPostState.sameInstant(recordedStart, origin.slot)
    }

    /// Condition 3: some holder at the slot is an occurrence of the recorded series, and none is one
    /// of a series recreated or renamed from it.
    static func heldOnlyByTheRecordedSeries(_ origin: OccurrenceOrigin,
                                            recreatedAs recreated: [UndoPostState.OccurrenceIDs],
                                            by holders: [OccurrenceSlotGuard.SeriesHolder]) -> Bool {
        let atSlot = holders.filter { UndoPostState.sameInstant($0.slot, origin.slot) }
        guard !atSlot.contains(where: { holder in recreated.contains { UndoPostState.isOccurrence(holder.ids, of: $0) } }) else {
            return false
        }
        return atSlot.contains { UndoPostState.isOccurrence($0.ids, of: origin.series) }
    }

    /// Called where #321's check found the slot held, before the held answer: throws the refusal when
    /// all three conditions hold. The holders are listed again (only for a record that meets 1 and 2),
    /// as `SeriesExceptionsUndo.seriesHoldsSlot` lists them.
    static func refuseIfUndecidable<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, origin: OccurrenceOrigin,
                                                                        kind: EventRestoreKind, length: TimeInterval,
                                                                        calendar: Store.Calendar, in store: Store) throws {
        guard mayBeStale(origin, recordedStart: snapshot.startDate) else { return }
        let holders = store.slotHolders(at: origin.slot, length: length, in: calendar)
        let recreated = store.recreations(of: origin.series) + store.renamedAliases(of: origin.series, in: calendar)
        guard heldOnlyByTheRecordedSeries(origin, recreatedAs: recreated, by: holders) else { return }
        throw EventKitError.undoSlotUndecidable(event: snapshot.title, kind: kind)
    }

    /// The refusal's text (`EventKitError.undoSlotUndecidable`). The title is shown through
    /// `undoShownTitle`; no date or identifier is named. Ends with the repo's way on
    /// (`SeriesUpdateUndo.wayOn`).
    static func reason(event: String, kind: EventRestoreKind) -> String {
        let shown = undoShownTitle(event)
        let named = shown.isEmpty ? "" : " (event '\(shown)')"
        let which: String
        let after: String
        switch kind {
        case .undoMoveByCopy:
            which = "the move of an occurrence of an event\(named)"
            after = " The copy the move made was not looked up and stays where it was moved to."
        case .recreateDeleted, .recreateDeletedOccurrence, .revertUpdate, .moveBack:
            which = "the deletion of an occurrence of an event\(named)"
            after = ""
        }
        return "Cannot undo \(which): the check cannot decide whether its series already holds it. The occurrence had been edited on its own, and the slot its identifier records is held by an occurrence of the series that does not start where the deleted one did; after the whole series was moved, an occurrence edited before the move keeps its original slot in its identifier, so the series' occurrence there may be another one (#660). Nothing was written and this history entry was kept; older undo entries stay blocked until it is undone or given up.\(after) To bring the occurrence back, create it again by hand. \(SeriesUpdateUndo.wayOn)"
    }
}
