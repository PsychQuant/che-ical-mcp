import CheMCPKit
import Foundation

/// #560: a whole-series delete's record can hold a plain occurrence and an occurrence edited on its own (C) at the same
/// instant as the series' first slot, inside its windows. One way it arises: C's `/RID=` stayed at its old slot while
/// the whole series was moved later by whole periods, so C's recorded slot is the moved first slot and its own slot is
/// in neither list. `main` treats C as an edit of the first occurrence: it keeps the first occurrence from the rule,
/// writes no one-off for C, removes C's own slot as "deleted on its own" and counts it so, losing C.
///
/// Decided from the record alone, before the undo writes anything, and in the same way by the delete's advance note
/// (strategy W, the maintainer's decision of 2026-12-08):
/// - `.writeBack`: C is written back as a separate one-off event at its start, with its edit, as `main` writes every
///   other occurrence edited on its own; the first occurrence comes back from the rule; every slot the record does not
///   account for is removed as on `main`, and the count of occurrences deleted on their own is `main`'s minus one. That
///   count, and the calendar coming back as it was, rest on the record's own slots, which it does not hold: it holds each
///   edited occurrence's start and recorded slot. The premise is checked through C's start (`premiseRefusal`): C starts
///   inside the windows, and, read through a stand-in, at an unaccounted slot. Known limits, as conditions on the record
///   (verify r9 rows 1-3, r10 rows 2 and 4, read from `SeriesExceptionsRestorer.restore`: the count is the unaccounted
///   slots less one; a kept slot is never surplus, and `detachedSet` counts a slot once):
///   (a) the count is one too low for each recorded edited occurrence, C included, whose own slot is not a slot of the
///   recreated series inside the windows (for example an edit moved it across a window's edge, or its record is stale
///   after a whole move); one too high for each edited occurrence recorded at a later plain slot (#659); one too high for
///   each further record at a slot that another record names and no plain occurrence holds; and one too high for each
///   edited occurrence whose own slot is inside the windows but which the capture did not list (for example one whose
///   stale `/RID=` lies outside them, #665, or one moved more than a year outside them, never listed; the capture judges
///   a listed edited occurrence by its recorded slot). The same terms hold on `main`'s path
///   for every recorded occurrence but C; what W adds is the count for C;
///   (b) such an occurrence whose own slot the recreated series has outside the windows comes back beside a plain
///   occurrence there that was not there before the delete (as on `main`, but for C, which `main` loses);
///   (c) the premise checks refuse even where nothing falls under (a) or (b): C starting outside the windows (before
///   them, past their end, or between a count rule's two windows), or, read through a stand-in, not within a second of
///   an unaccounted slot (for example C's time was edited, or C's own slot is another record's recorded slot in a chain).
///   Recording each occurrence's own slot at the delete (#673) would let the capture and the undo judge each listed
///   occurrence by the slot it left, lifting (c) and every term of (a) about a listed occurrence, #659's, the shared-slot
///   term and #665's stale `/RID=` included; for (b) the undo would know where the extra occurrence is, but the restore
///   writes nothing outside the windows (`surplusSlots`), so removing it would take a new write; it would not lift the
///   term for an occurrence moved more than a year outside the windows, which the listing never reaches.
///   The answer gives the count and says it can be off, with no direction (`UndoOperation.collisionWrittenBackNote`,
///   `collisionOtherEditsHedge`).
/// - `.refuse`: the undo writes nothing and keeps the entry (`SeriesCollisionUndoRefusal`): a record read through a
///   stand-in (#326) where some rule ends by count, or where C starts before the series' start; more than one edited
///   record at the first slot; a rule the expansion does not follow; no slot of the rule the record does not account for
///   (C's own slot cannot be among them then); or a premise check that fails.
///
/// The order: the stand-in refusals, then more than one edited record at the first slot, then a rule the expansion
/// cannot follow, then `main`'s path for a recorded slot off the rule, then no unaccounted slot, then the premise checks,
/// then the write-back. Every refusal but the last two comes before `main`'s path because, in those records, `main`'s
/// restore from the rules alone can write something wrong (occurrences past the series' end through a stand-in with a
/// count) or lose an edited occurrence, while a refusal writes nothing and keeps the entry; and `main`'s first check
/// needs the rule's expansion, which a refused rule does not give.
/// - `.none`: no such collision, or a recorded kept or edited slot the rule does not give (`main`'s restore then applies
///   none of the recorded exceptions, so nothing is lost); the undo is `main`'s.
enum CollisionYield {
    enum Refusal: Equatable, Sendable {
        /// No slot the rule gives inside the windows is unaccounted for by the record (each is kept or another edited
        /// record's recorded slot), so the slot C left is not among the slots the undo would remove.
        case noUnaccountedSlot
        /// More than one edited record claims the first slot: which of them is the first occurrence's own edit is not
        /// known.
        case twoRecordsAtFirstSlot
        /// The undo cannot expand the series' rules (a rule the expansion does not follow, more than one rule, too many
        /// slots), so it cannot tell which slots the record leaves unaccounted for.
        case ruleNotFollowed
        /// Verify r7 row 2: C starts outside the windows (before their start, past their end, or between a count rule's
        /// two windows; verify r9 row 4: a start before them is outside too). The
        /// slot C left may be outside them too, where the undo leaves the rule's occurrence in place, so a write-back
        /// could put C beside it and miscount.
        case editedStartOutsideWindows
        /// Verify r7 row 2 (the devil's advocate's shape): read through a stand-in, and C does not start at a slot the
        /// record leaves unaccounted for. After a whole move earlier the slot C left is before the stand-in, which the
        /// recreated series does not have, so a write-back would count one occurrence deleted on its own too few.
        case standInEditOffMissingSlot
        /// Read through a stand-in, and some rule ends by count: the recreated series, starting at the stand-in, gets
        /// as many slots past the series' end as occurrences precede the stand-in, which the record cannot tell apart
        /// from an original last occurrence deleted on its own.
        case countRuleThroughStandIn
        /// Read through a stand-in, and C starts before the series' start: whether the delete through the stand-in
        /// removed C is not measured (#662).
        case editBeforeStandIn
    }

    enum Decision: Equatable, Sendable {
        case none
        case writeBack
        case refuse(Refusal)
    }

    /// The zone the rule is expanded in, as the store expands it: an all-day series and one with no time zone in
    /// `host`, a timed one in its own zone.
    static func zone(isAllDay: Bool, timeZone: TimeZone?, host: TimeZone) -> TimeZone {
        isAllDay ? host : (timeZone ?? host)
    }

    static func decide(_ exceptions: SeriesExceptions, seriesStart: Date, rules: [RecurrenceRuleSnapshot], zone: TimeZone) -> Decision {
        guard exceptions.collidesAtFirstSlot(seriesStart: seriesStart) else { return .none }
        let claiming = exceptions.claimingFirstSlot(seriesStart: seriesStart)
        if exceptions.readThroughStandIn {
            if exceptions.anyRuleEndsByCount { return .refuse(.countRuleThroughStandIn) }
            if claiming.contains(where: { startsBefore($0.snapshot.startDate, seriesStart) }) { return .refuse(.editBeforeStandIn) }
        }
        guard claiming.count == 1 else { return .refuse(.twoRecordsAtFirstSlot) }
        guard rules.count == 1, let rule = rules.first,
              let end = exceptions.windows.map(\.end).max(),
              case .slots(let slots) = DeletedOccurrenceCheck.expansion(
                  of: DeletedOccurrenceCheck.forecastRule(from: rule), firstStart: seriesStart,
                  until: end.addingTimeInterval(1), calendar: .gregorian(in: zone)) else {
            return .refuse(.ruleNotFollowed)
        }
        // `main`'s first check, against the rule's slots: a recorded slot the rule does not give makes the restore apply
        // none of the recorded exceptions, which loses nothing, so the undo is `main`'s.
        let given = InstantSet(slots)
        // (The series start needs no clause: the expansion takes it as its first slot or is not followed.)
        guard exceptions.keptSlots.allSatisfy(given.contains),
              exceptions.detached.allSatisfy({ given.contains($0.slot) }) else { return .none }
        let unaccounted = unaccountedSlots(exceptions, seriesStart: seriesStart, slots: slots)
        if unaccounted.isEmpty { return .refuse(.noUnaccountedSlot) }
        return premiseRefusal(exceptions, claiming: claiming, unaccounted: unaccounted).map(Decision.refuse) ?? .writeBack
    }

    /// Verify r7 row 2: the write-back counts the slots it removes less one, the one C left, which holds only when C's
    /// own slot is among them: a slot the rule gives inside the windows that the recreated series has. The record does not
    /// hold C's own slot, only C's start, so these are the checks it allows:
    /// - C starts inside the windows (not before them, not past their end, not between a count rule's two windows);
    /// - read through a stand-in, C starts at a slot the record leaves unaccounted for (within a second), the one shape a
    ///   later move gives; after a move earlier the slot C left is before the stand-in and C starts elsewhere.
    /// The checks read C's start, not its own slot, so they pass where C's own slot is not a slot of the recreated series
    /// inside the windows (known limit (a) of the header) and refuse where a write-back would be right (known limit (c)).
    static func premiseRefusal(_ exceptions: SeriesExceptions, claiming: [DetachedOccurrence], unaccounted: [Date]) -> Refusal? {
        guard let start = claiming.first?.snapshot.startDate else { return .twoRecordsAtFirstSlot }
        if !SeriesExceptionsPlanner.inWindows(start, exceptions.windows) { return .editedStartOutsideWindows }
        if exceptions.readThroughStandIn, !unaccounted.contains(where: { UndoPostState.sameInstant($0, start) }) {
            return .standInEditOffMissingSlot
        }
        return nil
    }

    /// The rule's slots inside the windows that the record does not account for: not kept and not an edited record's
    /// recorded slot (the anchor is kept in every colliding record). These are the slots `main`'s restore removes and
    /// counts as deleted on their own; when the premise holds (`premiseRefusal`), C's own slot is one of them.
    static func unaccountedSlots(_ exceptions: SeriesExceptions, seriesStart: Date, slots: [Date]) -> [Date] {
        let accounted = InstantSet(exceptions.keptSlots + exceptions.detached.map(\.slot))
        return slots.filter { SeriesExceptionsPlanner.inWindows($0, exceptions.windows) && !accounted.contains($0) }
    }

    /// The decision for `snapshot`, a whole-series delete's record, with the store's host zone.
    static func decide(_ snapshot: EventSnapshot, host: TimeZone) -> Decision {
        guard let exceptions = snapshot.exceptions else { return .none }
        return decide(exceptions, seriesStart: snapshot.startDate, rules: snapshot.recurrenceRules ?? [],
                      zone: zone(isAllDay: snapshot.isAllDay, timeZone: snapshot.timeZone, host: host))
    }

    /// Before `start`, by a second or more (`UndoPostState.sameInstant`).
    private static func startsBefore(_ date: Date, _ start: Date) -> Bool {
        date < start && !UndoPostState.sameInstant(date, start)
    }

    // MARK: - Texts, shared by the undo's answer and the delete's advance note

    /// What both say of the record, before the reason.
    static let collisionClause = "an occurrence edited on its own is recorded at the series' first slot, which the series' own first occurrence holds"

    static func reason(_ refusal: Refusal) -> String {
        switch refusal {
        case .noUnaccountedSlot:
            return collisionClause + ", and the record leaves no slot of the series inside the checked window unaccounted for (each is kept or recorded for another edited occurrence), so the slot that occurrence left is not among the slots the undo would count as deleted on their own, and writing it back could leave an occurrence twice in the calendar (#560)"
        case .twoRecordsAtFirstSlot:
            return collisionClause + ", and more than one occurrence edited on its own is recorded there, so which of them is the first occurrence's own edit is not known (#560)"
        case .ruleNotFollowed:
            return collisionClause + ", and the series has a rule the undo does not follow (more than one rule, a rule it cannot expand, or too many occurrences), so it cannot tell which slots the record leaves unaccounted for (#560)"
        case .editedStartOutsideWindows:
            return collisionClause + ", and that occurrence starts outside the window the delete checked, so the slot it left may be outside it too, where the recreated series would have a plain occurrence beside it (#560)"
        case .standInEditOffMissingSlot:
            return collisionClause + ", and the series was deleted through its first remaining occurrence while that edited occurrence does not start at a slot missing from the record, so the slot it left may be before the first remaining occurrence, where the recreated series has none, and the count of occurrences deleted on their own could be one too low (#560, #662)"
        case .countRuleThroughStandIn:
            return collisionClause + ", and the series was deleted through its first remaining occurrence while one of its rules ends after a count, so the recreated series would get occurrences past the series' end that the record cannot tell apart from ones deleted on their own (#560, #662)"
        case .editBeforeStandIn:
            return collisionClause + ", and the series was deleted through its first remaining occurrence while an edited occurrence recorded there starts before it, and whether that delete removed it is not known (#560, #662)"
        }
    }

    /// The undo's refusal: nothing written, the entry kept, the way on in #269's words. The title goes through
    /// `undoShownTitle` (quotes replaced, hidden characters removed, capped); the reason is fixed text.
    static func refusal(_ refusal: Refusal, title: String) -> SeriesCollisionUndoRefusal {
        SeriesCollisionUndoRefusal(message: "Cannot undo the deletion of the recurring event '\(undoShownTitle(title))': " + reason(refusal)
            + ". Nothing was written, and this history entry was kept. " + SeriesUpdateUndo.wayOn)
    }

    /// Verify r6 rows 1, 17: a batch holding such a record is refused whole, before anything is checked or written, and
    /// `restore_available` does not apply to it; giving the entry up drops every item of it.
    static func batchRefusal(_ refusal: Refusal, title: String, items: Int) -> SeriesCollisionUndoRefusal {
        SeriesCollisionUndoRefusal(message: "Cannot undo this batch of \(items) item\(items == 1 ? "" : "s"): the undo of the deletion of the recurring event '\(undoShownTitle(title))' in it is refused: " + reason(refusal)
            + ". The whole batch is refused, restore_available does not apply to it, and nothing was written; this history entry was kept. Giving up this undo with discard_id drops all \(items) item\(items == 1 ? "" : "s") of this entry. "
            + SeriesUpdateUndo.wayOn)
    }

    /// The safety net after the write: the recreated series' occurrences do not match what the undo decided from the
    /// record before writing (a recorded slot missing, no unaccounted slot, or a collision the record did not show),
    /// because the rule's expansion and the store disagree, so the recreated series was deleted again.
    static let unresolvedRefusal = SeriesCollisionUndoRefusal(message: "Cannot undo the deletion of the recurring event: "
        + collisionClause + ", and the occurrences of the recreated series do not match what the undo decided from the record before writing, so the recreated series was deleted again and nothing else was written (#560). This history entry was kept. "
        + SeriesUpdateUndo.wayOn)
}

/// #560: a kept refusal of a whole-series delete's undo (any error but `UnrecoverableUndoError` keeps the entry).
/// Trusted (sent verbatim) because it is built only in `CollisionYield`: fixed reason strings, and a store-derived title
/// only through `undoShownTitle`. Verify r9 row 8, r10 row 7: the only initializer is `fileprivate`, which keeps code in
/// other files and in the test module from building one through it (the memberwise path included). It does not stop
/// another file of this module from declaring an initializer of its own in an extension; adding a message belongs here,
/// beside the others.
struct SeriesCollisionUndoRefusal: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }

    fileprivate init(message: String) { self.message = message }
}

extension SeriesCollisionUndoRefusal: TrustedErrorMessage {}

extension UndoOperation {
    /// #560: the decision of this whole-series delete record (`.none` for any other record).
    func collisionDecision(host: TimeZone) -> CollisionYield.Decision {
        guard case .deleteEvent(_, let snapshot) = self, snapshot.restoresFromRules else { return .none }
        return CollisionYield.decide(snapshot, host: host)
    }

    /// #560: the first refused whole-series delete record in this record (itself, or a member at any depth), with its
    /// title.
    func firstCollisionRefusal(host: TimeZone) -> (refusal: CollisionYield.Refusal, title: String)? {
        switch self {
        case .deleteEvent(_, let snapshot):
            guard case .refuse(let refusal) = collisionDecision(host: host) else { return nil }
            return (refusal, snapshot.title)
        case .batch(let members):
            return members.lazy.compactMap { $0.firstCollisionRefusal(host: host) }.first
        default:
            return nil
        }
    }

    /// #560: the refusal of this record's undo, decided before any write; nil for a record the undo can restore. A
    /// batch is refused whole (`CollisionYield.batchRefusal`): `undoBatch` checks it first, before the restore
    /// destinations and `restore_available` (verify r6 row 1); no per-member check follows (verify r7 row 7).
    func collisionUndoRefusal(host: TimeZone) -> SeriesCollisionUndoRefusal? {
        if case .batch(let members) = self { return Self.collisionUndoRefusal(ofBatch: members, host: host) }
        guard let found = firstCollisionRefusal(host: host) else { return nil }
        return CollisionYield.refusal(found.refusal, title: found.title)
    }

    /// The refusal of a batch's undo from its members, without building a batch record (`undoBatch` checks its members
    /// before the destinations and `restore_available`, verify r6 row 1).
    static func collisionUndoRefusal(ofBatch members: [UndoOperation], host: TimeZone) -> SeriesCollisionUndoRefusal? {
        guard let found = members.lazy.compactMap({ $0.firstCollisionRefusal(host: host) }).first else { return nil }
        return CollisionYield.batchRefusal(found.refusal, title: found.title, items: members.count)
    }
}
