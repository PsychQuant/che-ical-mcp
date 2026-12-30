import CheMCPKit
import EventKit
import Foundation

/// #236 — the step every undo / redo arm runs before it writes, and the errors it produces.

/// The order an arm resolves and checks its target in: look the item up, `refresh()` it (a
/// long-lived store returns stale fields until then; diagnosis evidence 2, confirmed on device),
/// compare, and hand back the refreshed object, the only one the arm writes to. Generic over
/// the item so the order is unit-tested without EventKit (closure seam, like `ExclusionExecutor`).
/// The EventKit side (which lookup, the series scan, the #204 identity guard) is in
/// `EventKitManager+UndoGuard.swift`.
///
/// `missing` (#377) is asked only when the lookup found nothing (nil) or found an item that did
/// not refresh (that item), and may name the shape more precisely than `UndoTargetMissingError`'s
/// generic not-found; nil keeps the generic one. Either way nothing is compared or written.
enum UndoTargetCheck {
    static func check<Item>(_ expected: UndoPostState, verb: UndoHistoryVerb,
                            lookup: () throws -> Item?, refresh: (Item) -> Bool,
                            missing: (Item?) -> Error? = { _ in nil },
                            conflicts: (Item) throws -> [String],
                            refusal: ((Item, [String]) -> Error)? = nil) throws -> Item {
        let found = try lookup()
        guard let item = found, refresh(item) else {
            throw missing(found) ?? UndoTargetMissingError(verb: verb, kind: expected.kind, title: expected.title,
                                                           hasIdentifier: !expected.itemID.isEmpty)
        }
        let changed = try conflicts(item)
        guard changed.isEmpty else {
            throw refusal?(item, changed)
                ?? UndoTargetChangedError(verb: verb, kind: expected.kind, title: expected.title, changedFields: changed)
        }
        return item
    }
}

/// Whether a title character is hidden from the undo texts. Best effort (PR #259 rounds 4–7), not
/// a guarantee: controls (Cc), format characters (Cf), line and paragraph separators (Zl, Zp) and
/// every default-ignorable code point (zero-width, bidirectional controls, soft hyphen, invisible
/// operators, fillers, variation selectors, tags, unassigned default-ignorables…) are dropped,
/// except a keep-list of the ones that show or join something: ZWNJ U+200C and ZWJ U+200D
/// (Persian words, emoji sequences) and the visible marks U+0600–0605, U+06DD, U+070F, U+0890,
/// U+0891, U+08E2, U+110BD, U+110CD. U+2800 (braille blank), which shows nothing but is not
/// default-ignorable, is dropped too. Category and default-ignorable membership come from the
/// toolchain's Unicode tables and change between versions.
private func isHiddenInUndoText(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x200C, 0x200D, 0x0600...0x0605, 0x06DD, 0x070F, 0x0890, 0x0891, 0x08E2, 0x110BD, 0x110CD:   // keep-list
        return false
    case 0x2800:
        return true
    default:
        switch scalar.properties.generalCategory {
        case .format, .control, .lineSeparator, .paragraphSeparator: return true
        default: return scalar.properties.isDefaultIgnorableCodePoint
        }
    }
}

/// The title as the undo history, an "Undone:" / "Redone:" text or a redo instruction shows it:
/// hidden characters dropped (`isHiddenInUndoText`), nothing else changed (PR #259 round 7: these
/// texts are not trusted error messages, so quotes stay and the title is not cut). Two "Undone:"
/// texts show the title through `undoShownTitle` instead, because a note can follow it: the undo of
/// `delete_reminder` ("Undone: restored reminder '…'", #261) and the batch entries naming a
/// restored reminder whose store differs (`UndoRestoredDifference`).
func undoVisibleTitle(_ title: String) -> String {
    String(String.UnicodeScalarView(EventKitErrorSanitizer.sanitizeForInterpolation(title).unicodeScalars
        .filter { !isHiddenInUndoText($0) }))
}

/// The title as an undo error shows it. The errors are `TrustedErrorMessage`, so the
/// store-derived title reaches the client verbatim, between quotes and next to instructions:
/// hidden characters are dropped (`undoVisibleTitle`), a quote is replaced so the title cannot
/// close its quotes, and the length is capped at 120 Unicode scalars, so combining marks cannot
/// stretch it (round 1 finding 19, round 2 finding 11). A visible title can still read like an
/// instruction.
func undoShownTitle(_ title: String) -> String {
    let clean = undoVisibleTitle(title).unicodeScalars.map { $0 == "'" ? "\u{2019}" : $0 }
    let capped = clean.prefix(120)
    var shown = String(String.UnicodeScalarView(capped))
    if clean.count > 120 { shown += "…" }
    return shown
}

/// #236: the item an undo or redo would write to no longer holds the state the recorded
/// operation (for a redo: the undo) left, and the write would change it again. Nothing is
/// written, and the record is kept (D2, the #206 posture for not-found): `UndoFailureDisposition.of`
/// maps this error to `.restore`. The message says what can be done for the kind of change.
///
/// The message is author-controlled text: the verb, the item kind and the field names come from
/// closed sets in this module, and the store-derived title passes `undoShownTitle`. That is the
/// condition under which this type conforms to `TrustedErrorMessage`.
struct UndoTargetChangedError: LocalizedError, Sendable {
    /// What the user can do about the change.
    enum Situation: Sendable {
        /// A field someone changed: changing it back makes the undo possible again.
        case revertable
        /// Occurrences of a series edited on their own: no tool or app puts them back.
        case editedOccurrences
        /// The series' occurrences could not be checked for individual edits.
        case uncheckedOccurrences
        /// A recurring reminder's completion, on a record that cannot confirm the occurrence.
        case unconfirmedOccurrence
        /// The rule of a created event was shortened (rounds 5–7): an update or delete of an
        /// occurrence and the following ones does this, and the part cut off cannot be put back.
        case changedRecurrence
        /// An update's travel time did not read back after its save, and nothing else differs: whether it was changed
        /// since cannot be told (#714). `minutes`: the value undo would write.
        case unseenTravelTime(minutes: Int)
    }

    let message: String
    /// The fields named in `message` (#466: the undo of a move by copy reports them for the copy it
    /// leaves, without reading them back from the text).
    let changedFields: [String]
    var errorDescription: String? { message }

    /// `updateNote` (#265): for the undo of an update, what the update changed and what changed
    /// after it, and the way on with `keep_later_edits` (`UndoKeepLaterEdits.refusalNote`); appended
    /// to the revertable undo text only.
    init(verb: UndoHistoryVerb, kind: UndoPostState.Kind, title: String, changedFields: [String], situation: Situation? = nil,
         updateNote: String? = nil) {
        self.changedFields = changedFields
        let item = "\(kind.rawValue) '\(undoShownTitle(title))'"
        let fields = changedFields.joined(separator: ", ")
        let kept = verb == .undo ? "this history entry was kept" : "this redo entry was kept"
        let giveUp = verb == .undo
            ? "ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id"
            : "ask the user whether to give up this redo; any new change clears the redo history"
        let derived: Situation = changedFields.contains("modified_occurrences") ? .editedOccurrences
            : changedFields.contains("unchecked_occurrences") ? .uncheckedOccurrences : .revertable
        // #540: the check compares the item with the recorded state and does not know who changed it.
        // An undo names every source it cannot tell apart, this server's own write among them: a later
        // operation whose entry is no longer between the two (given up with discard_id, or refused and
        // discarded by an undo). #274: a failed write of a reminder can land with a later save,
        // whichever call made it; only reminders do that. A redo (it writes only completions) names no
        // source: whether this server can change a completion between an undo and its redo was neither
        // shown nor ruled out. Verify round 1 (E1, E3, E9): a change made back through this server is
        // recorded, so for an undo it sits above the refused entry and the next undo takes it first,
        // and for a redo it clears the redo history; each text says what works instead.
        let ownLater = "by a later operation of this server that has no entry in the undo history now (for example one whose entry was given up with discard_id)"
        let changedBy = kind == .reminder
            ? "in another app, by the calendar server, \(ownLater), or by a failed write of this server that landed later"
            : "in another app, by the calendar server, or \(ownLater)"
        switch situation ?? derived {
        case .revertable where verb == .undo:
            message = "Cannot undo: the \(item) was changed after this operation (\(fields)), \(changedBy). Undoing now would overwrite or delete that change, so nothing was written and \(kept); ask the user whether to change it back and run undo again, or to give up this undo; if they agree to give it up, read undo_history and call undo with discard_id set to its id. A change made back through this server is recorded as an entry of its own above this one, and the next undo takes that entry first: give it up with discard_id, then run undo again; a change made back in another app records nothing here."
                + (updateNote.map { " " + $0 } ?? "")
        case .revertable:
            message = "Cannot redo: the \(item) was changed after the undo (\(fields)). Redoing now would overwrite that change, so nothing was written and \(kept); ask the user whether to change it back in another app and run redo again, or to set the completion through this server with complete_reminder instead of redo. A change recorded through this server, complete_reminder included, clears the redo history and this entry with it."
        case .editedOccurrences:
            message = "Cannot \(verb.rawValue): occurrences of the \(item) were edited on their own after it was created (\(fields)). Undoing would delete those edits with the series, and an edited occurrence cannot be put back into its series, so nothing was written and \(kept). To go on, \(giveUp); the series can then be deleted by hand if it should still go."
        case .uncheckedOccurrences:
            message = "Cannot \(verb.rawValue): the occurrences of the \(item) could not be checked for individual edits (\(fields)), and undoing would delete every occurrence of the series, so nothing was written and \(kept). To go on, \(giveUp); the series can then be deleted by hand if it should still go."
        case .changedRecurrence:
            message = "Cannot \(verb.rawValue): the series of the \(item) was shortened after it was created (\(fields)); an update or delete of an occurrence and the following ones does this. Undoing would delete the series as it is now, and the part cut off cannot be put back, so nothing was written and \(kept). To go on, \(giveUp); the series can then be deleted by hand if it should still go."
        case .unseenTravelTime(let minutes):
            message = "Cannot undo: the travel time of the \(item) could not be read after this operation, so undo cannot tell whether it was changed since, and writing it back (\(minutes) minutes) could overwrite a later change. Nothing else differs from what the operation left. Nothing was written and \(kept). keep_later_edits refuses for the same reason. To go on, \(giveUp)."
        case .unconfirmedOccurrence:
            message = "Cannot \(verb.rawValue): the completion of the recurring \(item) differs from the state this operation expects (\(fields)), and the record cannot confirm which occurrence its identifier points at now: it may be a later occurrence of the series (EventKit advances a recurring reminder in place). Nothing was written and \(kept). To go on, \(giveUp), and act on the intended occurrence explicitly (list_reminders with completed=true, then complete_reminder)."
        }
    }
}

extension UndoTargetChangedError: TrustedErrorMessage {}

/// #236, PR #259 round 1 findings 10 / 17: the item an undo or redo writes to was not found
/// under its recorded identifier (deleted, moved to another account, or not visible to the store
/// yet), or the record has no identifier. Kept like every not-found (#191; `undo-history-discard`
/// spec); the message says how to drop the entry, and offers running it again only for an item
/// that may still be syncing (round 2, findings 18 and 20). `seriesWithoutStandIn` (#369): the
/// recorded identifier of a whole-series move still resolves, but the series object does not
/// refresh and has no stand-in; the message names the possible causes without asserting one (none was checked).
/// `TrustedErrorMessage` on the same terms as `UndoTargetChangedError`.
struct UndoTargetMissingError: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }

    init(verb: UndoHistoryVerb, kind: UndoPostState.Kind, title: String, hasIdentifier: Bool, seriesWithoutStandIn: Bool = false) {
        let item = "\(kind.rawValue) '\(undoShownTitle(title))'"
        let kept = verb == .undo ? "this history entry was kept" : "this redo entry was kept"
        let giveUp = verb == .undo
            ? "ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id"
            : "ask the user whether to give up this redo; any new change clears the redo history"
        if hasIdentifier, seriesWithoutStandIn {
            message = "Cannot \(verb.rawValue): the recorded identifier of the \(item) still resolves, but neither the series nor an occurrence that could stand in for it can be read. It may have been deleted or moved, or every occurrence left may have been edited on its own. Nothing was written and \(kept): \(giveUp). Run \(verb.rawValue) again only if it may still be syncing."
        } else if hasIdentifier {
            message = "Cannot \(verb.rawValue): the \(item) was not found under its recorded identifier. Nothing was written and \(kept). If it was deleted or moved to another account, no retry can find it: \(giveUp). Run \(verb.rawValue) again only if it may still be syncing."
        } else {
            message = "Cannot \(verb.rawValue): the \(item) was recorded without an identifier, so it cannot be found. Nothing was written and \(kept): \(giveUp)."
        }
    }
}

extension UndoTargetMissingError {
    private init(message: String) { self.message = message }

    /// The way on for both #377 refusals, worded as `UndoTargetChangedError`'s: `discard_id` removes
    /// only the top record and any delete pushes its own, so the user is asked and the entry
    /// discarded first (verify round 1). The delete of what is left is the user's, by hand, with no
    /// tool named (round 2): a `delete_event` of the rest defaults to span `this` and skips the
    /// `modified_occurrences` check, so it would also delete occurrences edited on their own.
    private static let createUndoWayOn = "ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id; the series can then be deleted by hand if it should still go."

    /// #377: the undo of `create_event` for a series whose object still resolves but no longer
    /// refreshes while an occurrence that starts after the record's own start stands in for it,
    /// the shape EventKit leaves when the series' first occurrence is deleted (#326, root cause
    /// #284). The undo compares and deletes the series object and does not delete the rest through
    /// a remaining occurrence, so no retry helps. Kept like every not-found
    /// (`undo-history-discard`). Author-controlled text, with the title through `undoShownTitle`, on
    /// the same terms as the other initializer.
    static func seriesFirstOccurrenceDeleted(title: String) -> UndoTargetMissingError {
        UndoTargetMissingError(message: "Cannot undo the creation of the recurring event '\(undoShownTitle(title))': the series this undo would delete no longer reads, while a later occurrence of it remains, which is what EventKit leaves when the series' first occurrence is deleted. Undo does not delete the rest of the series through one of its remaining occurrences, so no retry can change this. Nothing was written and this history entry was kept. To go on, \(createUndoWayOn)")
    }

    /// #377 verify: the same lookup facts, but the stand-in does not start after the record's own
    /// start, so the cause is not known: no cause and no permanence are claimed.
    static func seriesUnreadable(title: String) -> UndoTargetMissingError {
        UndoTargetMissingError(message: "Cannot undo the creation of the recurring event '\(undoShownTitle(title))': the series this undo would delete no longer reads under its recorded identifier, although an occurrence of it can still be read. Nothing was written and this history entry was kept. Run undo again only if it may still be syncing. Otherwise \(createUndoWayOn)")
    }

    /// #538: the undo of a record flagged by `CalendarUndoManager.markSeriesNotFollowed` that is not
    /// found. Author-controlled text; the only value in it is the entry's recorded title through
    /// `undoShownTitle`. Kept like every not-found (`undo-history-discard`).
    static func seriesNotFollowed(title: String) -> UndoTargetMissingError {
        UndoTargetMissingError(message: "Cannot undo: the recurring event '\(undoShownTitle(title))' was deleted and then recreated by an undo as a new series, and occurrences of it that had been edited on their own came back as separate events, so the series this entry names no longer exists. This entry was not moved to the new series. Nothing was written and this history entry was kept. To go on, ask the user whether to give up this undo; if they agree, read undo_history and call undo with discard_id set to its id.")
    }
}

extension UndoTargetMissingError: TrustedErrorMessage {}

extension UndoOperation {
    /// The error for a post-state refusal of `item`. Kept (`.restore`), as the spec keeps refused
    /// records, with one exception: a completion record of a recurring reminder kept without the
    /// #204 occurrence snapshot whose identifier resolves to a reminder that still repeats and has
    /// the opposite completion of what the record expects. That is the shape a rollover leaves
    /// (EventKit advances the series in place), the record can never match it again, and keeping
    /// it would block every older entry until `discard_id`; it is discarded, as #204 does (PR #259
    /// round 3, finding 8). Which situation applies otherwise comes from the record, not from the
    /// item's current rules (round 2, findings 2, 9, 13, 21).
    func postStateRefusal(verb: UndoHistoryVerb, changedFields: [String], current item: EKCalendarItem?) -> Error {
        let expected = verb == .undo ? undoPostState : redoPostState
        var situation: UndoTargetChangedError.Situation?
        // Discard-only for a shortened rule (rounds 6–7); any other change of the rule can be
        // changed back.
        if case .createEvent(_, _, let created) = self, changedFields.contains("recurrence"),
           let event = item as? EKEvent,
           RecurrenceRuleSnapshot.wasShortened(recorded: created.recurrenceRules,
                                               current: event.recurrenceRules?.map(RecurrenceRuleSnapshot.init(from:))) {
            situation = .changedRecurrence
        }
        // #714: a travel time that could not be read after the update is not reported as a change.
        var seen = changedFields
        if verb == .undo, let minutes = unseenTravelTime(changedFields) {
            if changedFields == ["travel_time"] { situation = .unseenTravelTime(minutes: minutes) } else { seen.removeAll { $0 == "travel_time" } }
        }
        if case .completeReminder(_, _, _, _, let title, _, true) = self {
            if let reminder = item as? EKReminder, reminder.hasRecurrenceRules,
               case .reminderCompletion(_, _, let state, _)? = expected, reminder.isCompleted != state.isCompleted {
                return Self.successorShapeRefusal(title: title, verb: verb)
            }
            situation = .unconfirmedOccurrence
        }
        return UndoTargetChangedError(verb: verb, kind: expected?.kind ?? .reminder, title: expected?.title ?? "",
                                      changedFields: seen, situation: situation,
                                      updateNote: verb == .undo ? updateRefusalNote(changedElsewhere: changedFields) : nil)
    }

    /// The minutes undo would write, when `changed` names the travel time only because it could not be read after the
    /// update (#714); nil otherwise.
    private func unseenTravelTime(_ changed: [String]) -> Int? {
        guard case .updateEvent(_, let old, let saved) = self, saved.travelTime == nil, changed.contains("travel_time") else { return nil }
        return EventTravelTime.minutes(old.travelTime)
    }

    /// #265: the note of an update-undo's refusal; nil for every other record.
    func updateRefusalNote(changedElsewhere: [String]) -> String? {
        switch self {
        case .updateEvent(_, let old, let saved):
            let updated = UndoKeepLaterEdits.changedByUpdate(old: old, saved: saved)
            guard unseenTravelTime(changedElsewhere) != nil else {
                return UndoKeepLaterEdits.refusalNote(changedByUpdate: updated, changedElsewhere: changedElsewhere, groups: UndoKeepLaterEdits.eventGroups)
            }
            let seen = changedElsewhere.filter { $0 != "travel_time" }
            let known = updated.filter { $0 != "travel_time" }
            return "The travel time could not be read after the update, so undo cannot tell whether the update or a later edit changed it. Besides it, the update changed: \(known.isEmpty ? "none of the fields undo restores" : known.joined(separator: ", ")). Changed after it: \(seen.joined(separator: ", ")). Changing these back is not enough, and keep_later_edits refuses for the same reason."
        case .updateReminder(_, let old, let saved):
            return UndoKeepLaterEdits.refusalNote(changedByUpdate: UndoKeepLaterEdits.changedByUpdate(old: old, saved: saved),
                                                  changedElsewhere: changedElsewhere, groups: UndoKeepLaterEdits.reminderGroups)
        default:
            return nil
        }
    }

    /// Round 3, finding 8: the unconfirmed recurring completion in the successor shape. Permanent,
    /// like #204's identity refusal.
    static func successorShapeRefusal(title: String, verb: UndoHistoryVerb) -> UnrecoverableUndoError {
        let entry = verb == .undo ? "This history entry was discarded" : "This redo entry was discarded"
        return UnrecoverableUndoError(message: "Cannot \(verb.rawValue) the completion of the recurring reminder '\(undoShownTitle(title))': its identifier now resolves to an occurrence with the opposite completion of what this operation expects, which is what EventKit leaves when it advances a recurring reminder in place, and this record kept no occurrence snapshot to tell which occurrence that is. Nothing was written. \(entry) so earlier operations remain undoable. Act on the intended occurrence explicitly (list_reminders with completed=true, then complete_reminder).")
    }

    /// #204: the identity-guarded record's identifier no longer resolves to the recorded
    /// occurrence. Permanent: the entry is discarded so earlier operations stay undoable.
    static func occurrenceIdentityRefusal(before: ReminderCompletionSnapshot, verb: String) -> UnrecoverableUndoError {
        UnrecoverableUndoError(message: "Cannot \(verb) recurring reminder completion of '\(undoShownTitle(before.title))': its identifier no longer resolves to the recorded occurrence — the series advanced (EventKit keeps the finished occurrence as a separate completed record) or the item's due, rules, list or source were edited since. Act on the intended occurrence explicitly (list_reminders with completed=true, then complete_reminder). This history entry was discarded so earlier operations remain undoable.")
    }
}
