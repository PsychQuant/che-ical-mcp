import CheMCPKit
import Foundation

/// #560 (colliding exception yields): a whole-series delete's record can hold a plain occurrence and an occurrence
/// edited on its own (C) at the same instant as the series' first slot, inside its windows. One way it arises: C's
/// `/RID=` stayed at its old slot while the whole series was moved later by whole periods, so C's recorded slot is the
/// moved first slot and its true slot is in neither list. `main` removes C's true slot as "deleted on its own" and
/// drops C's edit at the anchor, losing C.
///
/// Decided from the record alone, before the undo writes anything, and in the same way by the delete's advance note:
/// - `.yield(trueSlot:)`: C's slot is identified among the candidates: the slots the recorded rule gives inside the
///   windows that the record does not keep and where no other edited record starts (so neither a plain occurrence nor
///   another one-off is there after the restore). C's slot is the candidate where C starts, or else the only candidate.
///   The restore then applies every recorded exception as `main` does except C, which comes back from the rule at that
///   slot without its edit. Another edited record recorded at C's slot (its own `/RID=` stale too, when several
///   occurrences were edited before the move) does not take the slot away: it is written back at its start, as on `main`.
/// - `.refuse`: the undo writes nothing and keeps the entry (`SeriesCollisionUndoRefusal`), for a slot that cannot be
///   identified, a record read through a stand-in (#326) where some rule ends by count, and one read through a stand-in
///   where C starts before the series' start.
/// - `.none`: no such collision, or a recorded kept or edited slot the rule does not give (`main`'s restore then applies none of the
///   recorded exceptions, so nothing is lost); the undo is `main`'s.
enum CollisionYield {
    enum Refusal: Equatable, Sendable {
        /// C's start is not such a slot and the rule gives more than one in the windows, or the rule cannot be
        /// expanded (a rule the expansion does not follow, more than one rule, too many slots), or more than one
        /// edited record claims the first slot.
        case slotNotIdentified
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
        case yield(trueSlot: Date)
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
        guard claiming.count == 1, let colliding = claiming.first, rules.count == 1, let rule = rules.first,
              let end = exceptions.windows.map(\.end).max(),
              case .slots(let slots) = DeletedOccurrenceCheck.expansion(
                  of: DeletedOccurrenceCheck.forecastRule(from: rule), firstStart: seriesStart,
                  until: end.addingTimeInterval(1), calendar: .gregorian(in: zone)) else {
            return .refuse(.slotNotIdentified)
        }
        // `main`'s first check, against the rule's slots: a recorded slot the rule does not give makes the restore apply
        // none of the recorded exceptions, which loses nothing, so the undo is `main`'s.
        let given = InstantSet(slots)
        // (The series start needs no clause: the expansion takes it as its first slot or is not followed.)
        guard exceptions.keptSlots.allSatisfy(given.contains),
              exceptions.detached.allSatisfy({ given.contains($0.slot) }) else { return .none }
        let kept = InstantSet(exceptions.keptSlots)
        let othersStart = InstantSet(exceptions.detached.filter { !UndoPostState.sameInstant($0.slot, seriesStart) }.map(\.snapshot.startDate))
        let candidates = slots.filter {
            SeriesExceptionsPlanner.inWindows($0, exceptions.windows) && !kept.contains($0) && !othersStart.contains($0)
        }
        if let slot = candidates.first(where: { UndoPostState.sameInstant($0, colliding.snapshot.startDate) }) {
            return .yield(trueSlot: slot)
        }
        if candidates.count == 1 { return .yield(trueSlot: candidates[0]) }
        return .refuse(.slotNotIdentified)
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
        case .slotNotIdentified:
            return collisionClause + ", and the record does not show which slot that occurrence really had, so restoring the series could lose it or bring back an occurrence deleted on its own (#560)"
        case .countRuleThroughStandIn:
            return collisionClause + ", and the series was deleted through its first remaining occurrence while one of its rules ends after a count, so the recreated series would get occurrences past the series' end that the record cannot tell apart from ones deleted on their own (#560, #662)"
        case .editBeforeStandIn:
            return collisionClause + ", and the series was deleted through its first remaining occurrence while that edited occurrence starts before it, and whether that delete removed it is not known (#560, #662)"
        }
    }

    /// The undo's refusal: nothing written, the entry kept, the way on in #269's words.
    static func refusal(_ refusal: Refusal, title: String) -> SeriesCollisionUndoRefusal {
        SeriesCollisionUndoRefusal(message: "Cannot undo the deletion of the recurring event '\(undoShownTitle(title))': " + reason(refusal)
            + ". Nothing was written, and this history entry was kept. " + SeriesUpdateUndo.wayOn)
    }

    /// The safety net after the write: the slot the record gave the colliding occurrence is not one the recreated
    /// series has (the rule's expansion and the store disagree), so the recreated series was deleted again.
    static let unresolvedRefusal = SeriesCollisionUndoRefusal(message: "Cannot undo the deletion of the recurring event: "
        + collisionClause + ", and the slot the record gave that occurrence is not one the recreated series has, so the recreated series was deleted again and nothing else was written (#560). This history entry was kept. "
        + SeriesUpdateUndo.wayOn)
}

/// #560: a kept refusal of a whole-series delete's undo (any error but `UnrecoverableUndoError` keeps the entry).
struct SeriesCollisionUndoRefusal: LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

extension SeriesCollisionUndoRefusal: TrustedErrorMessage {}

extension UndoOperation {
    /// #560: the refusal of this record's undo, or of a batch's first member that has one, decided before any write;
    /// nil for a record the undo can restore. The batch's pre-check (`verifyHistoryTarget`, #236 D4) runs it for every
    /// member before the first write, so a refused member refuses the whole batch and the entry is kept.
    func collisionUndoRefusal(host: TimeZone) -> SeriesCollisionUndoRefusal? {
        switch self {
        case .deleteEvent(_, let snapshot):
            guard snapshot.restoresFromRules, case .refuse(let refusal) = CollisionYield.decide(snapshot, host: host) else { return nil }
            return CollisionYield.refusal(refusal, title: snapshot.title)
        case .batch(let members):
            return members.lazy.compactMap { $0.collisionUndoRefusal(host: host) }.first
        default:
            return nil
        }
    }
}
