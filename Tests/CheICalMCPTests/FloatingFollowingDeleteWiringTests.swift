import XCTest
@testable import CheICalMCP

/// #549: the call sites read an `EKEvent`, which no unit test can run; these pins read the source.
/// The decision is `FloatingFollowingDeleteTests`.
final class FloatingFollowingDeleteWiringTests: XCTestCase {
    private func flat(_ relative: String) throws -> String {
        SourcePins.code(try SourcePins.source(relative)).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The helper reads verify r6's refusal first, then the #549 one, on the object that is removed.
    func testTheHelperReadsBothRefusalsOnTheResolvedObject() throws {
        let source = SourcePins.code(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func followingDeleteRefusal(", in: source))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(flat.contains("if let movedFirst = try movedFirstDeleteRefusal(event, id: id) { return movedFirst }"), body)
        XCTAssertTrue(flat.contains("return DetachedOccurrenceSpan.floatingFollowingDeleteRefusal( identifier: id, isDetached: event.isDetached, isAllDay: event.isAllDay, ownZone: event.timeZone, eventIdentifier: event.eventIdentifier, externalIdentifier: event.calendarItemExternalIdentifier, hasRecurrenceRules: event.hasRecurrenceRules)"), body)
    }

    /// delete_event: before anything is read for the record or removed. deleteEventSeries' route
    /// through the first occurrence (#428) calls this with span future.
    func testDeleteEventRefusesBeforeTheRemove() throws {
        let manager = try flat("EventKit/EventKitManager.swift")
        let check = "if span == .futureEvents, let refusal = try followingDeleteRefusal(masterEvent, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: refusal) } let hadRules = masterEvent.hasRecurrenceRules"
        XCTAssertTrue(manager.contains(check))
        XCTAssertTrue(manager.contains("if let first = try firstEditedOccurrenceID(of: identifier) { do { try await deleteEvent(identifier: first.id, span: .futureEvents) } catch EventKitError.occurrenceAddressRefused(let reason) where reason == DetachedOccurrenceSpan.floatingFollowingDeleteReason { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: false)) } return .firstEditedOccurrence(id: first.id) }"), "#428: the caller named the series (PR #648 verify)")
        XCTAssertFalse(manager.contains("let refusal = try movedFirstDeleteRefusal(masterEvent, id: identifier)"), "the helper replaces the direct read")
    }

    /// The #436 route of delete_events_batch and its dry run read the same helper, so the dry run
    /// answers as the real row does.
    func testTheBatchRouteAndItsDryRunReadTheSameHelper() throws {
        let read = "Self.throughFirstOccurrenceRefusal(occurrence, following: try followingDeleteRefusal(occurrence, id: first.id))"
        let manager = try flat("EventKit/EventKitManager.swift")
        XCTAssertEqual(SourcePins.ranges(of: read, in: manager).count, 1)
        XCTAssertTrue(manager.contains("if let refusal = try \(read) { failures.append((id, refusal)) continue } let snapshots = DeletedEventSnapshots(series: occurrence, removed: occurrence) try eventStore.remove(occurrence, span: .futureEvents)"))
        // PR #648 verify: the row named the series, so #549's text is the series route's.
        XCTAssertTrue(manager.contains("if following == DetachedOccurrenceSpan.floatingFollowingDeleteReason { return DetachedOccurrenceSpan.floatingThroughSeriesDeleteReason(batch: true) } if let following { return following }"))
        let preview = try flat("EventBatchDeletionSource.swift")
        XCTAssertTrue(preview.contains("if let refusal = \(read) { return .refused(refusal) }"))
    }
}
