import MCP
import XCTest
@testable import CheICalMCP

/// #585: what the create handlers answer for the refusal over a first occurrence moved on its own. The fake
/// throws what `EventKitManager.createEvent` throws; which events lead to it is held by the pure
/// tests and the wiring pins (the device cells are a release gate, not measured). `createEvent` is not
/// behind a seam, so `DecidingCreates` runs the pure decision itself on each stored shape and answers as
/// `createEvent` does; that the real `createEvent` asks the decision there and goes on to `main`'s path on
/// nil is held by `CreateRetryMovedFirstOccurrenceWiringTests`.
private let movedRefusal = EventKitError.createRetryMovedFirstOccurrence(seriesId: "6F2A:9B1C")

private actor RefusingMovedCreates: EventWriteSource {
    private(set) var created: [String] = []
    func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue {
        EventWriteValue(eventIdentifier: request.identifier, title: nil, isAllDay: false, startDate: Date(), endDate: Date())
    }
    func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue {
        if request.title == "retry" { throw movedRefusal }
        created.append(request.title)
        return EventCreateValue(event: EventWriteValue(eventIdentifier: "created-\(created.count)", title: request.title, isAllDay: false,
                                                       startDate: request.startDate, endDate: request.endDate), isDuplicate: false)
    }
    func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue] { [] }
    func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone? { nil }
}

/// A fake whose create runs `CreateRetryIdentity.movedFirstOccurrence` on one stored shape, with the
/// first slot proven the way `movedFirstSlot` proves it (`DeletedOccurrenceCheck.firstSlot`), and then
/// does what `createEvent` does with the answer: throw the refusal, or create. `shape` nil is `main`:
/// no decision, the create.
private actor DecidingCreates: EventWriteSource {
    enum Shape { case proven, detachedObject, noRID, titleUnknown, otherCalendar }
    let shape: Shape?
    private(set) var created: [String] = []
    init(shape: Shape?) { self.shape = shape }
    func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue {
        EventWriteValue(eventIdentifier: request.identifier, title: nil, isAllDay: false, startDate: Date(), endDate: Date())
    }
    func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue {
        if let shape {
            let start = request.startDate
            let shown = start.addingTimeInterval(29 * 3_600)
            let second = CreateRetryIdentity.Candidate(match: ExclusionRetryTarget.Match(identifier: "S", isDetached: false, hasRecurrenceRules: true,
                                                                                         timeZone: nil, start: start.addingTimeInterval(7 * 86_400)),
                                                       isAllDay: false)
            let moved = CreateRetryIdentity.movedFirstOccurrence(
                candidates: [second], isAllDay: false,
                request: ExclusionRetryTarget.Request(title: request.title, start: start, host: .current), calendarIdentifier: "Work",
                series: { _ in CreateRetryIdentity.SeriesRead(calendarIdentifier: shape == .otherCalendar ? "Home" : "Work", hasRecurrenceRules: true, title: shape == .titleUnknown ? nil : request.title,
                                                              isAllDay: false, shownStart: shown) },
                firstSlot: { _ in
                    let rid: Date? = shape == .noRID ? nil : start
                    return DeletedOccurrenceCheck.firstSlot(occurrenceDate: shown, startDate: shown, startMatches: 1, startRIDSlot: rid,
                                                            earliestListedSlot: rid, viaStandIn: false, isDetached: shape == .detachedObject)
                })
            if let moved { throw EventKitError.createRetryMovedFirstOccurrence(seriesId: moved.seriesID) }
        }
        created.append(request.title)
        return EventCreateValue(event: EventWriteValue(eventIdentifier: "created-\(created.count)", title: request.title, isAllDay: false,
                                                       startDate: request.startDate, endDate: request.endDate), isDuplicate: false)
    }
    func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue] { [] }
    func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone? { nil }
}

final class CreateRetryMovedFirstOccurrenceHandlerTests: XCTestCase {
    private func item(_ title: String) -> Value {
        .object(["title": .string(title), "calendar_name": .string("Work"), "start_time": .string("2026-12-07T10:00:00+08:00"),
                 "end_time": .string("2026-12-07T11:00:00+08:00"),
                 "recurrence": .object(["frequency": .string("weekly"), "occurrence_count": .int(6)])])
    }

    func testCreateEventAnswersTheRefusalNotSkipped() async throws {
        let server = try await TestServer.make(eventWriteSource: RefusingMovedCreates())
        guard case .object(let arguments) = item("retry") else { return XCTFail("item") }
        let result = await server.handleToolCallForTesting(name: "create_event", arguments: arguments)
        XCTAssertEqual(result.isError, true)
        guard case let .text(text, _, _)? = result.content.first else { return XCTFail("no text") }
        XCTAssertEqual(text, "Error: \(try XCTUnwrap(movedRefusal.errorDescription))")
        XCTAssertFalse(text.contains("skipped"), text)
    }

    func testABatchRowAnswersTheRefusalAndTheOtherRowIsCreated() async throws {
        let fake = RefusingMovedCreates()
        let server = try await TestServer.make(eventWriteSource: fake)
        let raw = try await server.executeToolCall(name: "create_events_batch", arguments: ["events": .array([item("retry"), item("fresh")])])
        let response = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        let rows = try XCTUnwrap(response["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [false, true])
        XCTAssertEqual(rows[0]["error"] as? String, movedRefusal.errorDescription)
        let created = await fake.created
        XCTAssertEqual(created, ["fresh"])
    }

    private func answer(_ fake: DecidingCreates) async throws -> (text: String, isError: Bool?, created: [String]) {
        let server = try await TestServer.make(eventWriteSource: fake)
        guard case .object(let arguments) = item("retry") else { XCTFail("item"); throw CancellationError() }
        let result = await server.handleToolCallForTesting(name: "create_event", arguments: arguments)
        guard case let .text(text, _, _)? = result.content.first else { XCTFail("no text"); throw CancellationError() }
        return (text, result.isError, await fake.created)
    }

    /// The shapes the proof does not show answer exactly what `main` answers: the event is created.
    /// A detached series object, a moved occurrence without `/RID=`, a series whose title does not read,
    /// a series object in another calendar than the request's.
    func testUnprovenShapesAnswerWhatMainAnswers() async throws {
        let main = try await answer(DecidingCreates(shape: nil))
        XCTAssertNotEqual(main.isError, true)
        XCTAssertEqual(main.created, ["retry"])
        for shape: DecidingCreates.Shape in [.detachedObject, .noRID, .titleUnknown, .otherCalendar] {
            let got = try await answer(DecidingCreates(shape: shape))
            XCTAssertEqual(got.text, main.text, "\(shape)")
            XCTAssertEqual(got.isError, main.isError, "\(shape)")
            XCTAssertEqual(got.created, main.created, "\(shape)")
        }
    }

    /// The proven shape is refused and writes nothing; the text is #578's with the moved wording.
    func testTheProvenShapeIsRefusedAndWritesNothing() async throws {
        let got = try await answer(DecidingCreates(shape: .proven))
        XCTAssertEqual(got.isError, true)
        XCTAssertEqual(got.created, [])
        XCTAssertEqual(got.text, "Error: " + CreateRetryIdentity.movedReason(seriesID: "S"))
        XCTAssertTrue(got.text.contains("Nothing was created or modified"), got.text)
    }
}
