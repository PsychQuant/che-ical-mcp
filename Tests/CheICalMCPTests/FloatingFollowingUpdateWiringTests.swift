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
        let check = "let masterEvent = resolved.event if span == .futureEvents, !applyToAll, !masterEvent.hasRecurrenceRules, readsTwoWays(masterEvent, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingFollowingUpdateReason) } let addressesOwnOccurrence"
        XCTAssertTrue(flat.contains(check), body)
    }

    /// PR #648 verify r2 (fail closed): the occurrence occurrence_date selects is checked too, before
    /// anything is assigned, as it is the object saved.
    func testUpdateEventChecksTheOccurrenceItSaves() throws {
        let manager = SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: manager))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(flat.contains("if span == .futureEvents, readsTwoWays(occurrence, id: identifier) { throw EventKitError.occurrenceAddressRefused(reason: DetachedOccurrenceSpan.floatingFollowingUpdateReason) } matchedOccurrence = MatchedOccurrence(start: occurrence.startDate, zone: Self.occurrenceZone(of: masterEvent)) event = occurrence"), body)
        XCTAssertEqual(SourcePins.ranges(of: "readsTwoWays(", in: body).count, 2)
    }

    /// The delete and the update read one condition (`readsTwoWays`).
    func testBothRefusalsReadOneCondition() throws {
        let span = SourcePins.code(try SourcePins.source("EventKit/DetachedOccurrenceSpan.swift"))
        for name in ["static func floatingFollowingDeleteRefusal(", "static func floatingFollowingUpdateRefusal("] {
            let body = try XCTUnwrap(SourcePins.body(of: name, in: span))
            let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            XCTAssertTrue(flat.contains("readsTwoWays(identifier: identifier, isDetached: isDetached, isAllDay: isAllDay, ownZone: ownZone, eventIdentifier: eventIdentifier, externalIdentifier: externalIdentifier, zone: zone)"), body)
        }
    }
}
