import XCTest
@testable import CheICalMCP

/// #550: the call site reads an `EKEvent`; this pin reads the source. The decision is
/// `FloatingFollowingUpdateTests`.
final class FloatingFollowingUpdateWiringTests: XCTestCase {
    /// update_event refuses with span future, not span all, on the object resolved, before the #416
    /// scan and before anything is assigned or saved.
    func testUpdateEventRefusesBeforeTheScan() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: manager))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        let check = "let masterEvent = resolved.event if span == .futureEvents, !applyToAll, let refusal = DetachedOccurrenceSpan.floatingFollowingUpdateRefusal( identifier: identifier, isDetached: masterEvent.isDetached, isAllDay: masterEvent.isAllDay, ownZone: masterEvent.timeZone, eventIdentifier: masterEvent.eventIdentifier, externalIdentifier: masterEvent.calendarItemExternalIdentifier, hasRecurrenceRules: masterEvent.hasRecurrenceRules) { throw EventKitError.occurrenceAddressRefused(reason: refusal) } let addressesOwnOccurrence"
        XCTAssertTrue(flat.contains(check), body)
        XCTAssertEqual(SourcePins.ranges(of: "floatingFollowingUpdateRefusal(", in: body).count, 1)
    }

    /// The delete and the update read one condition (`readsTwoWays`).
    func testBothRefusalsReadOneCondition() throws {
        let span = SourcePins.code(try SourcePins.source("EventKit/DetachedOccurrenceSpan.swift"))
        for name in ["static func floatingFollowingDeleteRefusal(", "static func floatingFollowingUpdateRefusal("] {
            let body = try XCTUnwrap(SourcePins.body(of: name, in: span))
            let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            XCTAssertTrue(flat.contains("readsTwoWays(identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone, eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, hasRecurrenceRules: hasRecurrenceRules, zone: zone)"), body)
        }
    }
}
