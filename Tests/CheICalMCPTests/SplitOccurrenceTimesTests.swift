import EventKit
import XCTest
@testable import CheICalMCP

/// #570: EventKit shifts one occurrence of an all-day series that a save splits off and makes timed;
/// the times are read after the save and written once more.
final class SplitOccurrenceTimesTests: XCTestCase {

    private func at(_ hour: Int) -> Date { Date(timeIntervalSinceReferenceDate: 820_000_000 + Double(hour) * 3_600) }

    private func isNotSettled(_ error: Error) -> Bool {
        if case EventKitError.occurrenceTimesNotSettled = error { return true }
        return false
    }

    // spectra-scenario: timed-occurrence-all-day / Which saves are looked at again / which saves
    func testOnlyAnOccurrenceMadeTimedIsLookedAtAgain() {
        func looked(onOccurrence: Bool = true, span: EKSpan = .thisEvent, all: Bool = false, detached: Bool = false,
                    wasAllDay: Bool = true, isAllDay: Bool = false) -> Bool {
            let wanted = SplitOccurrenceTimes.wanted(onOccurrence: onOccurrence, span: span, applyToAll: all, wasDetached: detached,
                                                     wasAllDay: wasAllDay, start: at(10), end: at(11), isAllDay: isAllDay)
            if let wanted { XCTAssertEqual([wanted.start, wanted.end], [at(10), at(11)]) }
            return wanted != nil
        }
        XCTAssertTrue(looked())
        XCTAssertFalse(looked(isAllDay: true))
        XCTAssertFalse(looked(detached: true))
        XCTAssertFalse(looked(wasAllDay: false))
        XCTAssertFalse(looked(span: .futureEvents, all: true))
        XCTAssertFalse(looked(span: .thisEvent, all: true))
        XCTAssertFalse(looked(span: .futureEvents))
        XCTAssertFalse(looked(onOccurrence: false))
    }

    // spectra-scenario: timed-occurrence-all-day / The store shifted the occurrence / what happens after the save
    func testTheTimesAreWrittenOnceMoreWhereTheyDiffer() {
        struct Refused: Error {}
        typealias Hours = [Int]
        /// The reads in order (nil: not found), whether the write is refused; the reads made, the writes, and success.
        func settle(_ reads: [Hours?], refused: Bool = false) -> (reads: Int, writes: [Hours], error: Error?) {
            var made = 0, writes: [Hours] = []
            let error = SplitOccurrenceTimes.settle((at(10), at(11)), stored: { () -> Hours? in defer { made += 1 }; return reads[made] },
                                                    times: { (at($0[0]), at($0[1])) }, write: { event, times in
                XCTAssertEqual(event, reads[0])
                XCTAssertEqual([times.start, times.end], [at(10), at(11)])
                writes.append([10, 11])
                if refused { throw Refused() }
            })
            return (made, writes, error)
        }
        let rows: [(reads: [Hours?], refused: Bool, made: Int, writes: Int, succeeded: Bool)] = [
            ([[10, 11]], false, 1, 0, true),
            ([[18, 19], [10, 11]], false, 2, 1, true),
            ([[10, 19], [10, 11]], false, 2, 1, true),
            ([[18, 19], [18, 19]], false, 2, 1, false),
            ([[18, 19]], true, 1, 1, false),
            ([[18, 19], nil], false, 2, 1, false),
            ([nil], false, 1, 0, false)
        ]
        for (index, row) in rows.enumerated() {
            let result = settle(row.reads, refused: row.refused)
            XCTAssertEqual(result.reads, row.made, "row \(index)")
            XCTAssertEqual(result.writes.count, row.writes, "row \(index)")
            XCTAssertEqual(result.error == nil, row.succeeded, "row \(index)")
            // Every failure is the same message, also the one of a write that the store refused.
            if let error = result.error { XCTAssertTrue(isNotSettled(error), "row \(index): \(error)") }
        }
    }

    // spectra-scenario: timed-occurrence-all-day / The store shifted the occurrence / the message of the failure
    func testTheFailureSaysTheOccurrenceWasSaved() throws {
        let error = SplitOccurrenceTimes.settle((at(10), at(11)), stored: { nil as Int? }, times: { _ in (at(0), at(0)) }, write: { _, _ in })
        let message = try XCTUnwrap((error as? EventKitError)?.errorDescription)
        XCTAssertTrue(message.contains("The occurrence was saved as a timed one, but it may be at other times than the ones asked for"), message)
    }

    /// EventKit cannot be run in a test: the state is read before the first field is assigned, the times
    /// before the save, the occurrence after it, and a failure is thrown after the undo record.
    func testUpdateEventLooksAfterItsSave() throws {
        let source = SourceScan.strippingComments(try SourcePins.source("EventKit/EventKitManager.swift"))
        let body = String(source[try XCTUnwrap(source.range(of: "func updateEvent(")).lowerBound...])
        var from = body.startIndex
        for step in ["let (wasAllDay, wasDetached) = (event.isAllDay, event.isDetached)", "if let t = title { event.title = t }",
                     "let savedTimes = SplitOccurrenceTimes.wanted(", "onOccurrence: event !== masterEvent, span: span, applyToAll: applyToAll, wasDetached: wasDetached,",
                     "wasAllDay: wasAllDay, start: event.startDate, end: event.endDate, isAllDay: event.isAllDay)",
                     "try eventStore.save(event, span: span)", "let timesFailure = savedTimes.flatMap { wanted in", "SplitOccurrenceTimes.settle(",
                     "try event.eventIdentifier.flatMap { try storedEvent(id: $0) }.flatMap { $0.refresh() ? $0 : nil }",
                     "own.startDate = times.start", "own.endDate = times.end", "try eventStore.save(own, span: .thisEvent)", "own.rollback()",
                     "await CalendarUndoManager.shared.record(EventUpdateRecord.operation(", "if let timesFailure { throw timesFailure }"] {
            from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound
        }
    }
}
