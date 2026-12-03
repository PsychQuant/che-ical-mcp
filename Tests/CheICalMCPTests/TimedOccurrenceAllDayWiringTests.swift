import XCTest
@testable import CheICalMCP

/// #564: where `updateEvent` asks `refusesAllDayOnTimedOccurrence`. An in-memory store cannot run
/// `updateEvent` (it resolves through EventKit), so the call is pinned in the source: with the resolved
/// object's flag read before any assignment, the planned result's flag, and before the first field is
/// assigned, so a refusal leaves nothing on the cached event.
final class TimedOccurrenceAllDayWiringTests: XCTestCase {
    private static let manager = "EventKit/EventKitManager.swift"

    private func updateEventBody() throws -> String {
        SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: try SourcePins.source(Self.manager))))
    }

    private static let refusal = "if Self.refusesAllDayOnTimedOccurrence( onOccurrence: event !== masterEvent || masterEvent.isDetached, span: span, applyToAll: applyToAll, storedAllDay: event.isAllDay, resultAllDay: datePlan.isAllDay) { throw EventKitError.occurrenceAddressRefused(reason: Self.timedOccurrenceAllDayReason) }"

    func testUpdateEventAsksOnceWithTheResolvedOccurrenceAndThePlannedFlag() throws {
        let body = try updateEventBody()
        XCTAssertEqual(SourcePins.ranges(of: Self.refusal, in: body).count, 1, "wired once, with these arguments")
        XCTAssertEqual(SourcePins.ranges(of: "refusesAllDayOnTimedOccurrence(", in: body).count, 1, "no second call")
    }

    func testTheRefusalComesAfterThePlanAndBeforeTheFirstAssignment() throws {
        let body = try updateEventBody()
        let plan = try XCTUnwrap(body.range(of: "let datePlan = try AllDayRange.planUpdate("))
        let refuse = try XCTUnwrap(body.range(of: Self.refusal))
        let firstWrite = try XCTUnwrap(body.range(of: "if let t = title { event.title = t }"))
        let flagWrite = try XCTUnwrap(body.range(of: "event.isAllDay = datePlan.isAllDay"))
        let save = try XCTUnwrap(body.range(of: "try eventStore.save(event, span: span)"))
        XCTAssertLessThan(plan.lowerBound, refuse.lowerBound, "the planned flag exists")
        XCTAssertLessThan(refuse.lowerBound, firstWrite.lowerBound, "refused before the first field is assigned")
        XCTAssertLessThan(refuse.lowerBound, flagWrite.lowerBound, "event.isAllDay is still the stored flag")
        XCTAssertLessThan(refuse.lowerBound, save.lowerBound)
    }
}
