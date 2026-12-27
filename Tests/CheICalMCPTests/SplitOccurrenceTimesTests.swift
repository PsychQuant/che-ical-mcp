import EventKit
import XCTest
@testable import CheICalMCP

/// #570: EventKit shifts one occurrence of an all-day series that a save splits off and makes timed;
/// the times are read after the save and written once more.
final class SplitOccurrenceTimesTests: XCTestCase {

    private func at(_ hour: Int) -> Date { Date(timeIntervalSinceReferenceDate: 820_000_000 + Double(hour) * 3_600) }

    /// A stored event: its identifier, whether it is an occurrence of its own, and its hours.
    private struct Stored: Equatable {
        var id = "series/RID=1"
        var own = true
        var hours = [10, 11]
    }

    /// The reads made (by the identifier asked for), the events written, and the error of the call.
    private struct Outcome {
        var asked: [String] = []
        var written: [String] = []
        var error: Error?
        var reply: String? { error.map { EventKitErrorSanitizer.sanitizeForResponse($0).code } }
    }

    private static let message = "The occurrence was saved as a timed one, but it may be at other times than the ones asked for"

    /// What follows a save: `reads` are the store's answers in order, nil for an event that is not found.
    private func look(_ reads: [Stored?], wanted: SplitOccurrenceTimes.Times?, refused: Bool = false) -> Outcome {
        struct Refused: Error {}
        var outcome = Outcome()
        outcome.error = SplitOccurrenceTimes.lookAgain(
            at: Stored(id: "saved"), wanted: wanted,
            reread: { previous -> Stored? in
                defer { outcome.asked.append(previous.id) }
                return reads[outcome.asked.count]
            },
            isSplitOff: { $0.own }, times: { (self.at($0.hours[0]), self.at($0.hours[1])) },
            write: { event, times in
                XCTAssertEqual([times.start, times.end], [self.at(10), self.at(11)])
                outcome.written.append(event.id)
                if refused { throw Refused() }
            })
        return outcome
    }

    // spectra-scenario: timed-occurrence-all-day / Which saves are looked at again / which saves
    func testOnlyAnOccurrenceMadeTimedIsReadAgain() {
        func reads(onOccurrence: Bool = true, span: EKSpan = .thisEvent, all: Bool = false, detached: Bool = false,
                   wasAllDay: Bool = true, isAllDay: Bool = false) -> [String] {
            look([Stored()], wanted: SplitOccurrenceTimes.wanted(
                onOccurrence: onOccurrence, span: span, applyToAll: all, wasDetached: detached,
                wasAllDay: wasAllDay, start: at(10), end: at(11), isAllDay: isAllDay)).asked
        }
        XCTAssertEqual(reads(), ["saved"])
        XCTAssertEqual(reads(isAllDay: true), [])
        XCTAssertEqual(reads(detached: true), [])
        XCTAssertEqual(reads(wasAllDay: false), [])
        XCTAssertEqual(reads(span: .futureEvents, all: true), [])
        XCTAssertEqual(reads(all: true), [])
        XCTAssertEqual(reads(span: .futureEvents), [])
        XCTAssertEqual(reads(onOccurrence: false), [])
    }

    // spectra-scenario: timed-occurrence-all-day / The store shifted the occurrence / what happens after the save
    func testTheTimesAreWrittenOnceMoreWhereTheyDiffer() {
        let right = Stored(hours: [10, 11]), shifted = Stored(id: "shifted", hours: [18, 19])
        let series = Stored(id: "series", own: false, hours: [18, 19])
        let rows: [(reads: [Stored?], refused: Bool, asked: [String], written: [String], succeeded: Bool)] = [
            ([right], false, ["saved"], [], true),
            ([shifted, right], false, ["saved", "shifted"], ["shifted"], true),
            ([Stored(id: "shifted", hours: [10, 19]), right], false, ["saved", "shifted"], ["shifted"], true),
            ([shifted, shifted], false, ["saved", "shifted"], ["shifted"], false),
            ([shifted], true, ["saved"], ["shifted"], false),
            ([shifted, nil], false, ["saved", "shifted"], ["shifted"], false),
            ([nil], false, ["saved"], [], false),
            ([series], false, ["saved"], [], false)
        ]
        for (index, row) in rows.enumerated() {
            let result = look(row.reads, wanted: (at(10), at(11)), refused: row.refused)
            XCTAssertEqual(result.asked, row.asked, "row \(index)")
            XCTAssertEqual(result.written, row.written, "row \(index)")
            XCTAssertEqual(result.error == nil, row.succeeded, "row \(index)")
            if let reply = result.reply { XCTAssertTrue(reply.contains(Self.message), "row \(index): \(reply)") }
        }
    }

    // spectra-scenario: timed-occurrence-all-day / The store shifted the occurrence / the message of the failure
    func testTheReplySaysTheOccurrenceWasSaved() throws {
        let reply = try XCTUnwrap(look([nil], wanted: (at(10), at(11))).reply)
        XCTAssertTrue(reply.contains(Self.message), reply)
        XCTAssertFalse(reply.contains("could not be corrected"), "a write that went through but could not be read is not a failed correction")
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
                     "try eventStore.save(event, span: span)", "let timesFailure = SplitOccurrenceTimes.lookAgain(", "at: event, wanted: savedTimes,",
                     "try $0.eventIdentifier.flatMap { try storedEvent(id: $0) }.flatMap { $0.refresh() ? $0 : nil }", "isSplitOff: { $0.isDetached }",
                     "own.startDate = times.start", "own.endDate = times.end", "try eventStore.save(own, span: .thisEvent)", "own.rollback()",
                     "await CalendarUndoManager.shared.record(EventUpdateRecord.operation(", "if let timesFailure { throw timesFailure }"] {
            from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound
        }
    }
}
