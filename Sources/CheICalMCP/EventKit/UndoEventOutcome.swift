import Foundation

/// #323: what the undo of one deleted event or occurrence did, as data. The two delete-undo arms
/// (`SeriesExceptionsUndo.undoDeleteEvent` / `undoDeleteOccurrence`) return it next to their text,
/// and a batch carries it up in `UndoMemberOutcome`, so the batch answer and a part-way error say
/// what the members did without reading member text back (the #261 rule). A one-off event that is
/// not part of a series has nothing to disclose and returns none.
enum UndoEventOutcome: Sendable, Equatable {
    /// A series recreated from its rules alone: its exceptions were not recorded (#278).
    case seriesFromRules
    /// A series recreated from its rules with its recorded exceptions (#285), and what that did.
    case seriesWithExceptions(SeriesExceptionsRestorer.Outcome)
    /// A deleted occurrence recreated as a one-off event, with the fields it did not carry over (#244).
    case occurrenceOneOff(notCarriedOver: [String])
    /// A deleted occurrence whose slot its series already held: nothing was written (#285).
    case occurrenceAlreadyHeld
    /// #321 r1: the same for an occurrence edited on its own before its delete: the series holds
    /// its slot as its rules give it, so the edit did not come back.
    case editedOccurrenceAlreadyHeld
    /// PR #494 round 2: a deleted occurrence written as a one-off event without the slot check,
    /// because its record does not say which series it belonged to (`occurrenceSlotUncheckedNote`).
    case occurrenceOneOffSlotUnchecked(notCarriedOver: [String])
    /// #653: a deleted occurrence written as a one-off event in its own calendar while its series has
    /// an occurrence at its slot in another calendar (`occurrenceHeldElsewhereNote`).
    case occurrenceOneOffSlotElsewhere(notCarriedOver: [String])
}

extension UndoOperation {
    /// What the members of a batch undo did, from their outcomes (#323), or nil when there is
    /// nothing to say: sums, not a list per series, so the text stays short and needs no titles.
    /// Also used by a batch undo that stopped part-way, for the members it restored.
    static func batchLossNote(events: [UndoEventOutcome]) -> String? {
        var notes: [String] = []
        let alarmsMoved = events.contains {
            switch $0 {
            case .occurrenceOneOff(let notCarriedOver), .occurrenceOneOffSlotUnchecked(let notCarriedOver),
                 .occurrenceOneOffSlotElsewhere(let notCarriedOver):
                return notCarriedOver.contains("absolute_alarms")
            default: return false
            }
        }
        if alarmsMoved {
            notes.append("Not carried over: absolute_alarms (an absolute-date alarm of a series is now an alarm at its restored occurrence's start)")
        }
        let held = events.filter { $0 == .occurrenceAlreadyHeld }.count
        if held > 0 {
            notes.append(held == 1
                ? "1 deleted occurrence was already restored by its series, so nothing was written for it"
                : "\(held) deleted occurrences were already restored by their series, so nothing was written for them")
        }
        // PR #494 rounds 1-2: an edited one is held as the rules give it; it is not "restored".
        let editedHeld = events.filter { $0 == .editedOccurrenceAlreadyHeld }.count
        if editedHeld > 0 {
            notes.append(editedHeld == 1
                ? "1 deleted occurrence that had been edited on its own was not written: its restored series already has an occurrence at its slot, which is not the edited one, so its edit did not come back"
                : "\(editedHeld) deleted occurrences that had been edited on their own were not written: their restored series already have occurrences at their slots, which are not the edited ones, so their edits did not come back")
        }
        // Round 2: written without the slot check (their records do not name their series).
        let unchecked = events.filter { if case .occurrenceOneOffSlotUnchecked = $0 { return true } else { return false } }.count
        if unchecked > 0 {
            notes.append(unchecked == 1
                ? "1 deleted occurrence came back as a one-off event without checking whether its series already holds its time again, because its record does not say which series it belonged to; if that series was restored, check Calendar for a second event at that time"
                : "\(unchecked) deleted occurrences came back as one-off events without checking whether their series already hold their times again, because their records do not say which series they belonged to; if those series were restored, check Calendar for second events at those times")
        }
        let elsewhere = events.filter { if case .occurrenceOneOffSlotElsewhere = $0 { return true } else { return false } }.count
        if elsewhere > 0 {
            notes.append(elsewhere == 1
                ? "1 deleted occurrence came back as a one-off event while the recurring event it belonged to is in another calendar now and holds its original time there, so it may be in both calendars: check both, and delete the one that should not stay"
                : "\(elsewhere) deleted occurrences came back as one-off events while the recurring events they belonged to are in another calendar now and hold their original times there, so they may be in both calendars: check both, and delete the ones that should not stay")
        }
        let fromRules = events.filter { $0 == .seriesFromRules }.count
        if fromRules == 1 { notes.append(seriesRulesRestoreNote) }
        if fromRules > 1 {
            notes.append("\(fromRules) series were restored from their rules alone, because their exceptions were not checked when they were deleted: an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit; undoing the earlier delete of that occurrence afterwards writes nothing when the restored series already holds its slot in that occurrence's calendar")
        }
        let restores = events.compactMap { outcome -> SeriesExceptionsRestorer.Outcome? in
            if case .seriesWithExceptions(let restore) = outcome { return restore }
            return nil
        }
        let applied = restores.filter { !$0.notApplied }
        if !applied.isEmpty { notes.append(seriesExceptionsBatchNote(applied)) }
        // #560 fix round 4: a series recreated from a stand-in is named apart (`recreatedFromStandInClause`).
        let notApplied = restores.filter { $0.notApplied && !$0.recreatedFromStandIn }.count
        if notApplied > 0 {
            notes.append(notApplied == 1
                ? "1 series was restored from its rules alone: its recorded exceptions did not match the occurrences of the recreated series, so none was applied (an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit)"
                : "\(notApplied) series were restored from their rules alone: their recorded exceptions did not match the occurrences of the recreated series, so none was applied (an occurrence deleted on its own earlier comes back, one edited on its own comes back without its edit)")
        }
        let notAppliedFromStandIn = restores.filter { $0.notApplied && $0.recreatedFromStandIn }.count
        if notAppliedFromStandIn > 0 {
            notes.append(notAppliedFromStandIn == 1
                ? "1 series was restored from its rules alone: its recorded exceptions did not match the occurrences of the recreated series, so none was applied (it was \(recreatedFromStandInClause))"
                : "\(notAppliedFromStandIn) series were restored from their rules alone: their recorded exceptions did not match the occurrences of the recreated series, so none was applied (each was \(recreatedFromStandInClause))")
        }
        return notes.isEmpty ? nil : notes.joined(separator: ". ")
    }

    /// #285, #323: the totals over the series whose exceptions were applied. The window limit is
    /// stated because an exception outside it was never listed.
    static func seriesExceptionsBatchNote(_ applied: [SeriesExceptionsRestorer.Outcome]) -> String {
        let series = applied.count == 1
            ? "1 series was restored from its rules with its exceptions"
            : "\(applied.count) series were restored from their rules with their exceptions"
        // PR #494 round 5: a count's record can hold two windows.
        var note = "\(series) inside the checked window or windows: \(applied.map(\.stayedDeleted).reduce(0, +)) occurrence(s) deleted on their own earlier stayed deleted, \(applied.map(\.oneOffs).reduce(0, +)) occurrence(s) edited on their own came back as separate one-off events that no longer belong to their series"
        let firstKept = applied.filter(\.firstOccurrenceKeptFromRule).count
        if firstKept > 0 {
            note += applied.count == 1
                ? ". The series' first occurrence was edited or deleted on its own; it is kept from the rule and not restored as an exception, because removing it would remove the series' anchor"
                : ". In \(firstKept) of them the first occurrence was edited or deleted on its own; it is kept from the rule and not restored as an exception, because removing it would remove the series' anchor"
        }
        note += ". Exceptions outside the checked window or windows (\(seriesExceptionsWindowRule)) are not restored; those occurrences come back from the rules, and an occurrence edited on its own that was moved more than a year outside them is neither restored nor listed, so its slot counts as deleted"
        // #560: occurrences whose record named the first slot and that were written back, summed as the other counts are.
        let writtenBack = applied.map(\.firstSlotOneOffs).reduce(0, +)
        if writtenBack > 0 { note += ". " + collisionWrittenBackNote(writtenBack, withOtherEdits: applied.map(\.firstSlotWithOtherEdits).reduce(0, +), inBatch: true) }
        return note
    }
}
