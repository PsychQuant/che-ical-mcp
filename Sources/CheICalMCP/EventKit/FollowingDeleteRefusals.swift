import Foundation

/// #647: the rows of `delete_events_batch` with span `future` that go through the identifier of an occurrence edited on
/// its own make the call `delete_event` makes with span `future`, so they are refused where it refuses: from the first
/// occurrence by slot, moved to start after another one (verify r6 of #428), and where the occurrence's `/RID=` reads
/// two ways (#549). The refusals are read before the call's first removal, in the dry run as in the real call, so the
/// two answer a row alike whatever the rows before it deleted.
enum FollowingDeleteRefusals {
    /// What the checks said of one identifier. A check that could not read the store fails the row with that error, as
    /// `delete_event` fails; the error is logged only when the row is answered with it, not when it is read.
    enum Answer: Sendable {
        case refused(String)
        case unread(any Error)
    }

    /// A refusal of `delete_event` as a row: the other rows may have been deleted.
    static func rowText(_ reason: String) -> String {
        reason.replacingOccurrences(of: "event_id names", with: "This identifier names")
            .replacingOccurrences(of: "Use span 'this' with occurrence_date for single occurrences.",
                                  with: "Use delete_event with span 'this' for single occurrences (with occurrence_date where the identifier names a recurring event).")
            .replacingOccurrences(of: "Nothing was deleted.", with: "This row deleted nothing.")
    }

    /// By date range, the listed rows the dry run shows as refused: the real call answers a row that an earlier cut
    /// reaches first (`already_removed`), and a refused row cuts nothing. A row without an answer here is taken to go
    /// ahead. The real call can still refuse or fail it (an occurrence before it was edited on its own, #416; the
    /// occurrence found for its date reads two ways; it no longer resolves): then an answer after it is not shown.
    static func refusedRows(_ items: [EventRangeQuery.DeletionItem], refusals: [String: Answer]) -> [String: Answer] {
        var sequence = BatchRowSequence(span: .futureEvents)
        var refused: [String: Answer] = [:]
        for item in items {
            guard sequence.before(identifier: item.identifier, listed: item.occurrenceDate, slot: item.slot) == .lookUp else { continue }
            if let refusal = refusals[item.identifier] {
                refused[item.identifier] = refusal
            } else if DetachedOccurrenceSpan.seriesIdentifier(of: item.identifier) != nil {
                sequence.deletedWhole(identifier: item.identifier, requested: item.occurrenceDate, requestedSlot: item.slot,
                                      removedStart: item.occurrenceDate, removedSlot: item.slot)
            } else {
                sequence.deletedOccurrence(identifier: item.identifier, requested: item.occurrenceDate, requestedSlot: item.slot,
                                           removedStart: item.occurrenceDate, removedSlot: item.slot)
            }
        }
        return refused
    }
}
