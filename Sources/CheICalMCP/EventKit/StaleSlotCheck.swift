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
///    off that grid; its `/RID=` is its true slot unless the whole series was moved after that edit
///    (limit (b) below);
/// 3. no plain occurrence (one without `/RID=`) of the recorded series, of one an undo recreated from
///    it, or of one a rename gave it, starts at the record's start: had the occurrence come back at its
///    own slot (a series recreated from its rules alone), it would be there.
/// Otherwise the answer is `main`'s.
///
/// Not told apart, so refused: an occurrence moved by whole days on its own whose true slot a later
/// write brought back (its record reads as the stale shape; `main`'s held answer was right there). The
/// refusal's text therefore prints the start and the recorded slot, says to look at the calendar before
/// creating anything, and says that for an occurrence moved on its own the occurrence at the recorded
/// slot is its rule slot come back.
///
/// Answered as on `main` (not refused) though the recorded slot may be stale, a closed list of the
/// stated limits (#660 verify round 2, the maintainer's decision 2026-12-10; #679):
/// (a) a record whose start sits on its recorded slot again (moved back on its own by whole periods,
///     then the series moved): condition 2 is false;
/// (b) an occurrence moved within its day on its own whose whole series was then moved by one period:
///     if the occurrence follows the move, its recorded slot is another slot of the moved series, held,
///     and its start is off that slot's day grid, so condition 2 is false and `main`'s held answer
///     stands (the entry is used up, the occurrence's day stays empty and its edit is lost). This rests
///     on an occurrence with an edited time following a whole-series move, which is unmeasured (#560
///     measured a retitled one only);
/// (c) a record whose start a plain occurrence holds that is not the deleted one (another occurrence
///     moved there): condition 3 is false;
/// (d) a store that moved an occurrence edited on its own by a fixed number of seconds across a
///     daylight-saving change (unmeasured; #560 measured Asia/Taipei, which has none): its start is then
///     off the slot's wall-clock time by the change, so condition 2 is false.
///
/// Condition 2 reads a whole number of days as the same hour, minute and second on another calendar day of
/// the record's zone. In the repeated hour of a fall-back change an occurrence moved one hour within its
/// day reads the same wall-clock time as its slot on the same day: that is an in-day move and keeps the
/// held answer (verify round 2, row 11; the comparison of hour, minute and second alone refused it).
enum StaleSlotCheck {
    /// Conditions 1 and 2: whether the record has the shape a whole-period move leaves. Checked before
    /// anything is listed again, so no other record lists the store twice.
    static func mayBeStale(_ origin: OccurrenceOrigin, recordedStart: Date, zone: TimeZone) -> Bool {
        guard origin.edited, !UndoPostState.sameInstant(recordedStart, origin.slot) else { return false }
        let calendar = Foundation.Calendar.gregorian(in: zone)
        let clock: Set<Foundation.Calendar.Component> = [.hour, .minute, .second]
        // A whole number of days: the same wall-clock time on another calendar day. The same time on the same
        // day is an in-day move in the repeated hour of a fall-back change (verify round 2, row 11).
        return calendar.dateComponents(clock, from: recordedStart) == calendar.dateComponents(clock, from: origin.slot)
            && !calendar.isDate(recordedStart, inSameDayAs: origin.slot)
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
        throw EventKitError.undoSlotUndecidable(event: snapshot.title, start: snapshot.startDate, slot: origin.slot, zone: zone, kind: kind)
    }

    /// The refusal's text (`EventKitError.undoSlotUndecidable`). The title is shown through
    /// `undoShownTitle`; the start and the recorded slot are the server's own dates, both in the record's
    /// zone, each in its own place (verify round 2: printing only the start left the reader unable to
    /// apply the caveat for an occurrence moved on its own). Condition 3 rules out only an occurrence that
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
            look = "The copy the move made was not looked up: if it is still in the calendar it was moved to, it is the only version that has the occurrence's edit, so keep it and do not create the occurrence again. If it is not there, before creating anything, look at the calendar the occurrence was moved from, at \(when): \(there) If the occurrence had been moved on its own before the split move (not with the whole series), \(atSlot) If neither holds, the occurrence can be created again by hand."
        case .recreateDeleted, .recreateDeletedOccurrence, .revertUpdate, .moveBack:
            which = "the deletion of an occurrence of an event\(named)"
            look = "Before creating anything, look at the calendar at \(when), where the deleted occurrence started: \(there) If the occurrence had been moved on its own (not with the whole series), \(atSlot) If neither holds, it can be created again by hand."
        }
        return "Cannot undo \(which): the check cannot decide whether it is already back. The occurrence had been edited on its own and started at \(when), a whole number of days from the slot its identifier records, \(recorded); an occurrence of its series holds that recorded slot, and none that follows the series' rule starts at \(when). If the whole series was moved after the edit, the identifier still records the original slot (#660), and the occurrence holding it is another one; an occurrence moved by whole days on its own reads the same. Nothing was written and this history entry was kept; older undo entries stay blocked until it is undone or given up. \(look) \(SeriesUpdateUndo.wayOn)"
    }
}
