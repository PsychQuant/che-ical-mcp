import Foundation

/// #660: when #321's slot check cannot tell whether a deleted occurrence is back.
///
/// An occurrence edited on its own carries its original slot in its identifier (`/RID=`), and that
/// slot does not move when the whole series is moved: after a move by whole periods (measured on
/// iCloud for a daily +24 h move, #560) the recorded slot of an occurrence edited before the move is
/// another slot of the moved series, held by that series' own occurrence there. `main` read that
/// occurrence as the deleted one already back and wrote nothing, while the deleted occurrence's own
/// day stayed empty. The holder proves nothing whichever name the series has now: the recorded one,
/// one an undo recreated from it (its whole-series undo keeps a slot deleted on its own deleted,
/// #285), or one a rename of this server gave it (the same series under another name). Verify round 1
/// of #660 showed the first version, which kept the held answer for recreated and renamed holders,
/// left the false answer there.
///
/// Where #321's check finds the recorded slot held, the undo is refused when all three of these hold
/// (a closed list; no fourth condition is inferred from it):
/// 1. the record is of an occurrence edited on its own (`OccurrenceOrigin.edited`);
/// 2. its recorded start is not at its recorded slot but a whole number of days from it, at the same
///    wall-clock time in the record's time zone (the host's for a record without one): the shape a
///    whole-period move leaves. A start moved within its day (#321's tests move it 30 minutes) is
///    off that grid, and its `/RID=` is its true slot;
/// 3. no plain occurrence (one without `/RID=`) of the recorded series, of one an undo recreated from
///    it, or of one a rename gave it, starts at the record's start: had the occurrence come back at its
///    own slot (a series recreated from its rules alone), it would be there.
/// Otherwise the answer is `main`'s.
///
/// Not told apart, so refused: an occurrence moved by whole days on its own whose true slot a later
/// write brought back (its record reads as the stale shape; `main`'s held answer was right there). The
/// refusal's text therefore says to look at the calendar before creating anything. Answered as on `main`
/// (not refused) though possibly stale: a record whose start sits on its recorded slot again (moved
/// back by whole periods, then the series moved), and one whose start a plain occurrence holds that is
/// not the deleted one (an occurrence edited on its own and then moved off its slot before the
/// whole-series move starts off the day grid; see condition 2).
enum StaleSlotCheck {
    /// Conditions 1 and 2: whether the record has the shape a whole-period move leaves. Checked before
    /// anything is listed again, so no other record lists the store twice.
    static func mayBeStale(_ origin: OccurrenceOrigin, recordedStart: Date, zone: TimeZone) -> Bool {
        guard origin.edited, !UndoPostState.sameInstant(recordedStart, origin.slot) else { return false }
        let calendar = Foundation.Calendar.gregorian(in: zone)
        let clock: Set<Foundation.Calendar.Component> = [.hour, .minute, .second]
        return calendar.dateComponents(clock, from: recordedStart) == calendar.dateComponents(clock, from: origin.slot)
    }

    /// Condition 3, negated: a plain occurrence of the series, under any of its names, starts at the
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
    /// refusal when all three conditions hold. The holders at the record's start are listed only for a
    /// record that meets 1 and 2.
    static func refuseIfUndecidable<Store: SeriesExceptionsStoreSource>(_ snapshot: EventSnapshot, origin: OccurrenceOrigin,
                                                                        kind: EventRestoreKind, length: TimeInterval,
                                                                        calendar: Store.Calendar, in store: Store) throws {
        let zone = snapshot.timeZone ?? .current
        guard mayBeStale(origin, recordedStart: snapshot.startDate, zone: zone) else { return }
        let names = [origin.series] + store.recreations(of: origin.series) + store.renamedAliases(of: origin.series, in: calendar)
        let holders = store.slotHolders(at: snapshot.startDate, length: length, in: calendar)
        guard !seriesHoldsTheStart(recordedStart: snapshot.startDate, names: names, holders: holders) else { return }
        throw EventKitError.undoSlotUndecidable(event: snapshot.title, start: snapshot.startDate, zone: zone, kind: kind)
    }

    /// The refusal's text (`EventKitError.undoSlotUndecidable`). The title is shown through
    /// `undoShownTitle`; the start is the server's own date in the record's zone. Ends with the repo's
    /// way on (`SeriesUpdateUndo.wayOn`).
    static func reason(event: String, start: Date, zone: TimeZone, kind: EventRestoreKind) -> String {
        let shown = undoShownTitle(event)
        let named = shown.isEmpty ? "" : " (event '\(shown)')"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        let when = formatter.string(from: start)
        let which: String
        let look: String
        switch kind {
        case .undoMoveByCopy:
            which = "the move of an occurrence of an event\(named)"
            look = "The copy the move made was not looked up: if it is still in the calendar it was moved to, it is the only version that has the occurrence's edit, so keep it and do not create the occurrence again. If it is not there, look at the calendar the occurrence was moved from, at \(when): if no occurrence of the series is there, the occurrence can be created again by hand."
        case .recreateDeleted, .recreateDeletedOccurrence, .revertUpdate, .moveBack:
            which = "the deletion of an occurrence of an event\(named)"
            look = "Before creating anything, look at the calendar at \(when), where the deleted occurrence started: if an occurrence of the series is there, it is back; if not, it can be created again by hand."
        }
        return "Cannot undo \(which): the check cannot decide whether it is already back. The occurrence had been edited on its own and started at \(when), a whole number of days from the slot its identifier records; an occurrence of its series holds that recorded slot, and none starts at \(when). If the whole series was moved after the edit, the identifier still records the original slot (#660), and the occurrence holding it is another one; an occurrence moved by whole days on its own reads the same. Nothing was written and this history entry was kept; older undo entries stay blocked until it is undone or given up. \(look) \(SeriesUpdateUndo.wayOn)"
    }
}
