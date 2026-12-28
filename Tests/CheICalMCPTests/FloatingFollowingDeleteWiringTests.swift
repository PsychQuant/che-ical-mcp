import XCTest
@testable import CheICalMCP

/// #549: the call sites read an `EKEvent`, which no unit test can run; these pins read the source.
/// The decision is `FloatingFollowingDeleteTests`.
final class FloatingFollowingDeleteWiringTests: XCTestCase {
    private func flat(_ relative: String) throws -> String {
        SourcePins.code(try SourcePins.source(relative)).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The helper reads the condition on the object it is given, whatever rules it reports.
    func testTheHelperReadsTheResolvedObject() throws {
        let source = SourcePins.code(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func readsTwoWays(_ event: EKEvent, id: String)", in: source))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(flat.contains("DetachedOccurrenceSpan.readsTwoWays( identifier: id, isDetached: event.isDetached, isAllDay: event.isAllDay, ownZone: event.timeZone, eventIdentifier: event.eventIdentifier, externalIdentifier: event.calendarItemExternalIdentifier, zone: .current)"), body)
        XCTAssertFalse(flat.contains("hasRecurrenceRules"), "PR #648 verify r2: fail closed")
    }

    /// delete_event: verify r6's refusal, then #549's on the object removed: the resolved one when it
    /// has no rules of its own (with rules and no date the call asks for occurrence_date, as on main),
    /// and the occurrence occurrence_date selects, before anything is read for the record.
    func testDeleteEventChecksTheObjectItRemoves() throws {
        let manager = try flat("EventKit/EventKitManager.swift")
        XCTAssertTrue(manager.contains("if span == .futureEvents, let refusal = try movedFirstDeleteRefusal(masterEvent, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: refusal) } if span == .futureEvents, !masterEvent.hasRecurrenceRules, readsTwoWays(masterEvent, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingFollowingDeleteReason) } let hadRules = masterEvent.hasRecurrenceRules"))
        XCTAssertTrue(manager.contains("if span == .futureEvents, readsTwoWays(occurrence, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingFollowingDeleteReason) } anchor = span == .futureEvents ? SeriesDeleteAnchor(of: masterEvent, viaStandIn: resolved.viaStandIn) : nil snapshots = DeletedEventSnapshots(series: masterEvent, id: identifier, removed: occurrence, span: span,"))
        // r3: with occurrence_date, in order: the occurrence is selected, checked, recorded, removed.
        let source = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func deleteEvent(identifier: String, span: EKSpan", in: source))
        let flatBody = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        let steps = ["guard let occurrence = findOccurrence(identifier: identifier, on: date",
                     "if span == .futureEvents, readsTwoWays(occurrence, id: identifier) {",
                     "snapshots = DeletedEventSnapshots(series: masterEvent, id: identifier, removed: occurrence, span: span,",
                     "try eventStore.remove(occurrence, span: span)"]
        let positions = try steps.map { step -> String.Index in
            let found = SourcePins.ranges(of: step, in: flatBody)
            XCTAssertEqual(found.count, 1, step)
            return try XCTUnwrap(found.first).lowerBound
        }
        XCTAssertEqual(positions, positions.sorted(), "select, check, record, remove")
        // #428: the caller named the series with span 'all'.
        XCTAssertTrue(manager.contains("if let first = try firstEditedOccurrenceID(of: identifier) { do { try await deleteEvent(identifier: first.id, span: .futureEvents) } catch EventKitError.occurrenceAddressRefused(let reason) where reason == DetachedOccurrenceSpan.floatingFollowingDeleteReason { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: false, firstDeleted: first.firstDeleted)) } return .firstEditedOccurrence(id: first.id) }"))
    }

    /// The #436 route of delete_events_batch and its dry run read the same refusals; the order only
    /// picks the text (rules before #549), every one refuses the row.
    func testTheBatchRouteAndItsDryRunReadTheSameRefusals() throws {
        let read = "Self.throughFirstOccurrenceRefusal( occurrence, movedFirst: try movedFirstDeleteRefusal(occurrence, id: first.id), readsTwoWays: readsTwoWays(occurrence, id: first.id), firstDeleted: first.firstDeleted)"
        let manager = try flat("EventKit/EventKitManager.swift")
        XCTAssertEqual(SourcePins.ranges(of: read, in: manager).count, 1)
        XCTAssertTrue(manager.contains("if let refusal = try \(read) { failures.append((id, refusal)) continue } let snapshots = DeletedEventSnapshots(series: occurrence, id: first.id, removed: occurrence) try eventStore.remove(occurrence, span: .futureEvents)"))
        XCTAssertTrue(manager.contains("if let movedFirst { return movedFirst } if occurrence.hasRecurrenceRules { return throughFirstOccurrenceHasRulesReason } return readsTwoWays ? DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: true, firstDeleted: firstDeleted) : nil"))
        let preview = try flat("EventBatchDeletionSource.swift")
        XCTAssertTrue(preview.contains("if let refusal = \(read) { return .refused(refusal) }"))
    }
}
