import XCTest
@testable import CheICalMCP

/// #585: `createEvent` works on the event store, which no seam reaches. What it decides is tested in
/// `CreateRetryMovedFirstOccurrenceTests`; these pins hold where `createEvent` asks it, what it reads, and
/// that a nil answer goes on to `main`'s path (the duplicate branch, then the create).
final class CreateRetryMovedFirstOccurrenceWiringTests: XCTestCase {
    private func manager() throws -> String { try SourcePins.source("EventKit/EventKitManager.swift") }
    private func body(of signature: String) throws -> String {
        SourceScan.collapsingWhitespace(try XCTUnwrap(SourcePins.body(of: signature, in: try manager()), signature))
    }
    private func assertOnce(_ needle: String, in text: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: needle).count - 1, 1, needle, file: file, line: line)
    }

    /// The moved read runs only after the title lookup and the retitled read missed, only for a recurring
    /// request (its rule gives the second slot), over the window at that slot in the request's calendar,
    /// and throws before the duplicate branch and any write.
    func testTheMovedReadRunsAfterBothReadsMissedAndBeforeAnyWrite() throws {
        let create = try body(of: "func createEvent(")
        assertOnce("if duplicate == nil, let rule = recurrenceRule, let second = CreateRetryIdentity.secondSlot(of: rule, start: startDate, zone: isAllDay ? .current : (timezone ?? .current)), let moved = CreateRetryIdentity.movedFirstOccurrence( candidates: startWindowEvents(startDate: second, calendar: calendar).compactMap(CreateRetryIdentity.Candidate.init), isAllDay: isAllDay, request: retryRequest, calendarIdentifier: calendar.calendarIdentifier, series: movedSeriesRead, firstSlot: movedFirstSlot) { throw EventKitError.createRetryMovedFirstOccurrence(seriesId: moved.seriesID) }", in: create)
        // PR #611 verify round 1 (LOW 2): a nil answer goes straight on to `main`'s path. The duplicate
        // branch follows the refusal with nothing between them (no else, no statement).
        assertOnce("throw EventKitError.createRetryMovedFirstOccurrence(seriesId: moved.seriesID) } if let existing = duplicate {", in: create)
        let retitled = try XCTUnwrap(create.range(of: "CreateRetryIdentity.retitledFirstOccurrence("))
        let moved = try XCTUnwrap(create.range(of: "CreateRetryIdentity.movedFirstOccurrence("))
        let branch = try XCTUnwrap(create.range(of: "if let existing = duplicate {"))
        XCTAssertLessThan(retitled.lowerBound, moved.lowerBound)
        XCTAssertLessThan(moved.lowerBound, branch.lowerBound)
        for write in ["eventStore.save(", "applyExclusions(", "CalendarUndoManager.shared.record(", "let event = EKEvent(eventStore: eventStore)"] {
            let at = try XCTUnwrap(create.range(of: write), write)
            XCTAssertLessThan(branch.lowerBound, at.lowerBound, write)
        }
    }

    /// The cheap read is the series object without a refresh; the proof is #503's first slot through
    /// `wholeSeriesBaseline`, not through a stand-in, listing only the series' own calendar.
    func testTheReadsAreTheSeriesObjectAndTheFirstSlotProof() throws {
        let cheap = try body(of: "private func movedSeriesRead(")
        assertOnce("try storedEvent(id: id).map {", in: cheap)
        assertOnce("CreateRetryIdentity.SeriesRead(calendarIdentifier: $0.calendar?.calendarIdentifier, hasRecurrenceRules: $0.hasRecurrenceRules, title: $0.title, isAllDay: $0.isAllDay, shownStart: $0.startDate)", in: cheap)
        let proof = try body(of: "private func movedFirstSlot(")
        assertOnce("guard let series = try storedEvent(id: id) else { return nil }", in: proof)
        assertOnce("return wholeSeriesBaseline(of: series, id: id, viaStandIn: false).slot", in: proof)
        XCTAssertFalse(cheap.contains("refresh") || proof.contains("refresh"))
    }
}
