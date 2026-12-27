import EventKit
import XCTest
@testable import CheICalMCP

/// #570: EventKit shifts one occurrence of an all-day series that a save splits off and makes timed;
/// the times are read after the save and written once more.
final class SplitOccurrenceTimesTests: XCTestCase {

    private func at(_ hour: Int) -> Date { Date(timeIntervalSinceReferenceDate: 820_000_000 + Double(hour) * 3_600) }

    /// A stored event: its identifier, whether it is an occurrence of its own, whether it is all-day, and its hours. A class, as
    /// `EKEvent` is: a write can give the object that was written another identifier.
    private final class Stored {
        var id: String
        let detached: Bool
        let allDay: Bool
        let hours: [Int]
        init(_ id: String, detached: Bool = true, allDay: Bool = false, hours: [Int] = [10, 11]) {
            (self.id, self.detached, self.allDay, self.hours) = (id, detached, allDay, hours)
        }
    }

    /// The reads made (by the identifier asked for), the events written, the occurrence the call answers with, and its error.
    private struct Outcome {
        var asked: [String] = []
        var written: [String] = []
        var confirmed: Stored?
        var error: Error?
    }

    /// What follows a save: `reads` are the store's answers in order, nil for an event that is not found.
    private func look(_ reads: [Stored?], wanted: SplitOccurrenceTimes.Times?, refused: Bool = false, renamedTo: String? = nil) -> Outcome {
        struct Refused: Error {}
        var outcome = Outcome()
        (outcome.confirmed, outcome.error) = SplitOccurrenceTimes.lookAgain(
            at: Stored("A"), wanted: wanted, identifier: { $0.id },
            reread: { id -> Stored? in
                defer { outcome.asked.append(id) }
                return reads[outcome.asked.count]
            },
            isTimedOccurrence: { SplitOccurrenceTimes.isTimedOccurrence(isDetached: $0.detached, isAllDay: $0.allDay) }, times: { (self.at($0.hours[0]), self.at($0.hours[1])) },
            write: { event, times in
                XCTAssertEqual([times.start, times.end], [self.at(10), self.at(11)])
                outcome.written.append(event.id)
                if refused { throw Refused() }
                if let renamedTo { event.id = renamedTo }
            })
        return outcome
    }

    // spectra-scenario: timed-occurrence-all-day / Which saves are looked at again / which saves
    func testOnlyAnOccurrenceMadeTimedIsReadAgain() {
        func reads(onOccurrence: Bool = true, span: EKSpan = .thisEvent, all: Bool = false, detached: Bool = false,
                   wasAllDay: Bool = true, isAllDay: Bool = false) -> [String] {
            look([Stored("A")], wanted: SplitOccurrenceTimes.wanted(
                onOccurrence: onOccurrence, span: span, applyToAll: all, wasDetached: detached,
                wasAllDay: wasAllDay, start: at(10), end: at(11), isAllDay: isAllDay)).asked
        }
        XCTAssertEqual(reads(), ["A"])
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
        let right = Stored("A")
        func shifted(_ hours: [Int] = [18, 19]) -> Stored { Stored("A", hours: hours) }
        let rows: [(reads: [Stored?], refused: Bool, renamed: String?, asked: [String], written: [String], confirmed: String?)] = [
            ([right], false, nil, ["A"], [], "A"),
            ([shifted(), right], false, nil, ["A", "A"], ["A"], "A"),
            ([shifted([10, 19]), right], false, nil, ["A", "A"], ["A"], "A"),
            ([shifted(), Stored("B")], false, "B", ["A", "B"], ["A"], "B"),
            ([shifted(), shifted()], false, nil, ["A", "A"], ["A"], nil),
            ([shifted()], true, nil, ["A"], ["A"], nil),
            ([shifted(), nil], false, nil, ["A", "A"], ["A"], nil),
            ([nil], false, nil, ["A"], [], nil),
            ([Stored("A", detached: false, hours: [18, 19])], false, nil, ["A"], [], nil),
            ([Stored("A", allDay: true, hours: [18, 19])], false, nil, ["A"], [], nil),
            ([shifted(), Stored("A", allDay: true)], false, nil, ["A", "A"], ["A"], nil),
            ([Stored("C", hours: [18, 19])], false, nil, ["A"], [], nil)
        ]
        for (index, row) in rows.enumerated() {
            let result = look(row.reads, wanted: (at(10), at(11)), refused: row.refused, renamedTo: row.renamed)
            XCTAssertEqual(result.asked, row.asked, "row \(index)")
            XCTAssertEqual(result.written, row.written, "row \(index)")
            XCTAssertEqual(result.confirmed?.id, row.confirmed, "row \(index)")
            if let confirmed = result.confirmed { XCTAssertTrue(confirmed === row.reads.last ?? nil, "row \(index): the occurrence read last") }
            XCTAssertEqual(result.error == nil, row.confirmed != nil, "row \(index)")
        }
    }

    /// Answers an update as `updateEvent` does: the saved occurrence, or the error when it cannot be confirmed.
    private actor Writes: EventWriteSource {
        let saved: Result<EventWriteValue, Error>
        init(_ saved: Result<EventWriteValue, Error>) { self.saved = saved }
        func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue { try saved.get() }
        func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue { throw EventKitError.occurrenceTimesNotSettled }
        func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue] { [] }
        func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone? { nil }
    }

    /// The reply of the `update_event` tool to the call of the issue.
    private func reply(_ writes: Writes) async throws -> (isError: Bool, text: String) {
        let server = try await TestServer.make(eventWriteSource: writes)
        let result = await server.handleToolCallForTesting(name: "update_event", arguments: [
            "event_id": .string("series"), "span": .string("this"), "occurrence_date": .string("2026-12-28"), "all_day": .bool(false),
            "start_time": .string("2026-12-30T10:00:00-08:00"), "end_time": .string("2026-12-30T11:00:00-08:00")])
        guard case .text(let text, _, _) = try XCTUnwrap(result.content.first) else { XCTFail("text expected"); return (true, "") }
        return (result.isError ?? false, text)
    }

    /// The row with a new identifier of the Example "what happens after the save", up to the tool's reply.
    func testTheReplyHasTheIdentifierReadLast() async throws {
        let last = Stored("B")
        let looked = look([Stored("A", hours: [18, 19]), last], wanted: (at(10), at(11)), renamedTo: "B")
        let confirmed = try XCTUnwrap(looked.confirmed)
        let answer = try await reply(Writes(.success(EventWriteValue(eventIdentifier: confirmed.id, title: "t", isAllDay: false, startDate: at(confirmed.hours[0]),
                                                            endDate: at(confirmed.hours[1]), seriesIdentifier: "series"))))
        XCTAssertFalse(answer.isError, answer.text)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.text.utf8)) as? [String: Any])
        XCTAssertEqual(fields["occurrence_id"] as? String, "B")
        XCTAssertEqual(fields["id"] as? String, "series")
    }

    // spectra-scenario: timed-occurrence-all-day / The store shifted the occurrence / the message of the failure
    func testTheReplyOfUpdateEventSaysTheOccurrenceWasSaved() async throws {
        // The errors the reads themselves end in, not one made here.
        for reads in [[nil], [Stored("A", hours: [18, 19]), nil], [Stored("A", allDay: true)]] as [[Stored?]] {
            let failure = try XCTUnwrap(look(reads, wanted: (at(10), at(11))).error)
            let answer = try await reply(Writes(.failure(failure)))
            XCTAssertTrue(answer.isError)
            XCTAssertTrue(answer.text.contains("The occurrence was saved, but it could not be confirmed that it is a timed event at the times asked for"), answer.text)
            XCTAssertTrue(answer.text.contains("Look at the occurrence with list_events; if its times are wrong, set them in the calendar app"), answer.text)
        }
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
                     "try eventStore.save(event, span: span)", "let looked = SplitOccurrenceTimes.lookAgain(", "at: event, wanted: savedTimes,",
                     "identifier: { $0.eventIdentifier }, reread: { try storedEvent(id: $0).flatMap { $0.refresh() ? $0 : nil } }", "isTimedOccurrence: { SplitOccurrenceTimes.isTimedOccurrence(isDetached: $0.isDetached, isAllDay: $0.isAllDay) }",
                     "own.startDate = times.start", "own.endDate = times.end", "try eventStore.save(own, span: .thisEvent)", "own.rollback()",
                     "await CalendarUndoManager.shared.record(EventUpdateRecord.operation(", "if let failure = looked.failure { throw failure }", "return (looked.confirmed ?? event,"] {
            from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound
        }
    }
}
