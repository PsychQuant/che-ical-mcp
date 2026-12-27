import EventKit
import MCP
import XCTest
@testable import CheICalMCP

private actor CopyFake: EventCopySource {
    enum Failure: Error { case failed }
    let history: CalendarUndoManager
    init(history: CalendarUndoManager) { self.history = history }
    func copyEventValue(identifier: String, toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?, deleteOriginal: Bool) async throws -> EventCopyValue {
        if deleteOriginal {
            // copy_event delete_original goes through the move path (#226).
            let moved = try await moveEventValue(identifier: identifier, occurrenceDate: nil, span: .this,
                                                 toCalendarName: toCalendarName, toCalendarSource: toCalendarSource, toCalendarID: toCalendarID)
            return EventCopyValue(eventIdentifier: moved.result.eventIdentifier, title: moved.title, move: moved.result)
        }
        if identifier == "save-fail" { throw Failure.failed }
        if identifier == "reminder-id" { throw EventKitError.eventNotFound(identifier: identifier) }
        if identifier == "refused-alarms" { throw EventKitError.copyRefused(code: "eventkit_error_1", alarmKinds: ["location_alarms"]) }
        if identifier == "free-to-busy-only" {
            return EventCopyValue(eventIdentifier: "copy-" + identifier, title: identifier, notCarriedOver: ["availability"])
        }
        return EventCopyValue(eventIdentifier: "copy-" + identifier, title: identifier)
    }

    func eventTimeZone(identifier: String) async throws -> TimeZone? {
        if identifier == "denied" { throw EventKitError.accessDenied(type: "calendar") }
        if identifier == "lookup-failed" { throw EventKitError.eventLookupFailed(identifier: identifier) }
        if identifier.hasPrefix("gap-series") { return TimeZone(identifier: "America/Havana") }
        return identifier.hasPrefix("ny-") ? TestZones.eventZone(differingFromHostAt: TestZones.noonUTC("2026-10-21")) : nil
    }

    struct MoveCall: Equatable { let identifier: String; let occurrenceDate: Date?; let span: EventMovePolicy.Span }
    private(set) var moveCalls: [MoveCall] = []

    /// #226: the move path. Identifiers select the outcome.
    func moveEventValue(identifier: String, occurrenceDate: Date?, span: EventMovePolicy.Span,
                        toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?) async throws -> EventMoveValue {
        moveCalls.append(MoveCall(identifier: identifier, occurrenceDate: occurrenceDate, span: span))
        switch identifier {
        case "save-fail", "delete-fail": throw Failure.failed
        case "reminder-id": throw EventKitError.eventNotFound(identifier: identifier)
        case "refused": throw EventKitError.moveRefused(reason: "fixed refusal reason")
        case "refused-alarms": throw EventKitError.copyRefused(code: "eventkit_error_1", alarmKinds: ["location_alarms", "email_alarms"])
        case "gap-series", "gap-series/RID=858124800":
            // In-memory EKEvent normalizes on assignment. Supply the raw pair as returned by the store.
            let start = ISO8601DateFormatter().date(from: "2028-03-12T05:00:00Z")!
            let end = start.addingTimeInterval(86_399)
            let havana = Calendar.gregorian(in: TimeZone(identifier: "America/Havana")!)
            let result = try EventMoveExecutor.run(
                .init(isRecurring: true, span: span, hasOccurrenceDate: occurrenceDate != nil, attendeeCount: 0),
                currentIdentifier: identifier,
                inPlace: { throw Failure.failed }, restore: {}, copy: { throw Failure.failed },
                split: {
                    try AllDayRange.validateCopy(start: start, end: end, isAllDay: true, eventZone: nil, calendar: havana)
                    return ("copy-" + identifier, [])
                })
            return EventMoveValue(result: result, title: identifier)
        case "cross-account":
            return EventMoveValue(result: .init(method: .inPlace, eventIdentifier: "moved-" + identifier, notCarriedOver: []), title: identifier)
        case "fallback":
            return EventMoveValue(result: .init(method: .copied, eventIdentifier: "copy-" + identifier, notCarriedOver: ["structured_location"]), title: identifier)
        case "same-calendar":
            return EventMoveValue(result: .init(method: .unchanged, eventIdentifier: identifier, notCarriedOver: []), title: identifier)
        default:
            await history.record(.moveEvent(id: identifier, fromCalendarIdentifier: "from", toCalendarIdentifier: "to", title: identifier, isSeries: false))
            return EventMoveValue(result: .init(method: .inPlace, eventIdentifier: identifier, notCarriedOver: []), title: identifier)
        }
    }
}
final class EventCopyHandlerTests: XCTestCase {
    func testBatchMixedFailuresCountOnlySuccessfulSourceDeletion() async throws {
        let history = CalendarUndoManager()
        let server = try await TestServer.make(eventCopySource: CopyFake(history: history))
        let raw = try await server.executeToolCall(name: "move_events_batch", arguments: ["target_calendar": .string("Work"), "target_calendar_source": .string("Other"), "event_ids": .array([.string("save-fail"), .string("good"), .string("delete-fail")])])
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        XCTAssertEqual(result["succeeded"] as? Int, 1)
        XCTAssertEqual(result["failed"] as? Int, 2)
        let rows = try XCTUnwrap(result["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [false, true, false])
        let recorded = await history.history()
        XCTAssertEqual(recorded.count, 1)
        XCTAssertTrue(recorded[0].description.contains("good"))
    }
    // MARK: - #226 move response and parameters

    private func move(_ server: CheICalMCPServer, _ args: [String: Value]) async throws -> [[String: Any]] {
        var arguments = args
        arguments["target_calendar"] = .string("Work")
        let raw = try await server.executeToolCall(name: "move_events_batch", arguments: arguments)
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        return try XCTUnwrap(result["results"] as? [[String: Any]])
    }

    func testABatchSplitRefusesTheGapPairForEverySelectorSpelling() async throws {
        // The fake supplies the raw EventKit pair and the split refusal. The wiring test
        // pins the production copy call; this test checks selector parsing and row reporting.
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        let ids = ["gap-series", "gap-series", "gap-series/RID=858124800"]
        let selectors = ["2028-03-12", "2028-03-12T01:00:00-04:00", "2028-03-12"]
        let rows = try await move(server, [
            "event_ids": .array(ids.map(Value.string)), "span": .string("this"),
            "occurrence_dates": .array(selectors.map(Value.string))
        ])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [false, false, false])
        XCTAssertTrue(rows.allSatisfy { ($0["error"] as? String)?.contains("#568") == true })
        XCTAssertTrue(rows.allSatisfy { ($0["error"] as? String)?.contains("The original event remains in its calendar.") == true })
        XCTAssertTrue(rows.allSatisfy { $0["new_event_id"] == nil })
        let calls = await fake.moveCalls
        let expected = try XCTUnwrap(ISO8601DateFormatter().date(from: "2028-03-12T05:00:00Z"))
        // An all-day RID encodes the civil date at UTC midnight, separately from the selector instant.
        let civilDate = try XCTUnwrap(ISO8601DateFormatter().date(from: "2028-03-12T00:00:00Z"))
        let occurrenceID = try XCTUnwrap(ids.last)
        XCTAssertTrue(occurrenceID.hasSuffix("/RID=\(Int(civilDate.timeIntervalSinceReferenceDate))"))
        XCTAssertEqual(calls.map(\.identifier), ids)
        XCTAssertEqual(calls.map(\.occurrenceDate), Array(repeating: expected, count: 3))
    }

    func testInPlaceMoveKeepsTheIdentifierAndSaysSo() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("good")])])[0]
        XCTAssertEqual(row["method"] as? String, "in_place")
        XCTAssertEqual(row["id_changed"] as? Bool, false)
        XCTAssertNil(row["new_event_id"], "new_event_id only when the identifier changed")
        XCTAssertNil(row["not_carried_over"])
    }

    func testMoveAcrossAccountsReportsTheNewIdentifier() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("cross-account")])])[0]
        XCTAssertEqual(row["method"] as? String, "in_place")
        XCTAssertEqual(row["id_changed"] as? Bool, true)
        XCTAssertEqual(row["new_event_id"] as? String, "moved-cross-account")
    }

    func testFallbackCopyListsTheFieldsItDidNotKeep() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("fallback")])])[0]
        XCTAssertEqual(row["method"] as? String, "copied")
        XCTAssertEqual(row["id_changed"] as? Bool, true)
        XCTAssertEqual(row["not_carried_over"] as? [String], ["structured_location"])
    }

    func testRefusalReasonIsReportedForThatItem() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("refused")])])[0]
        XCTAssertEqual(row["success"] as? Bool, false)
        XCTAssertEqual(row["error"] as? String, "fixed refusal reason")
    }

    /// #253 verify round 2, D1: a copy the target refused names the alarm kinds it carried.
    func testARefusedCopyNamesItsAlarmKindsInTheRow() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("refused-alarms")])])[0]
        XCTAssertEqual(row["success"] as? Bool, false)
        let error = try XCTUnwrap(row["error"] as? String)
        XCTAssertTrue(error.contains("location_alarms, email_alarms"), error)
        XCTAssertTrue(error.contains("eventkit_error_1"), error)
    }

    /// Verify round 3 #7: a plain copy_event returns the refusal message as it is.
    func testARefusedPlainCopyReturnsTheMessageVerbatim() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let result = await server.handleToolCallForTesting(name: "copy_event", arguments: [
            "event_id": .string("refused-alarms"), "target_calendar": .string("Work")])
        XCTAssertEqual(result.isError, true)
        guard case let .text(text, _, _)? = result.content.first else { return XCTFail("no text content") }
        let expected = try XCTUnwrap(EventKitError.copyRefused(code: "eventkit_error_1", alarmKinds: ["location_alarms"]).errorDescription)
        XCTAssertTrue(text.contains(expected), text)
    }

    /// #260: since `EventLookup` the manager answers a reminder's id with not found instead of
    /// aborting. The fake answers the same way, so this pins how copy_event reports it (the
    /// envelope), not the guard itself (`EventLookupTests`).
    func testCopyEventGivenAnIdThatIsNotAnEventReportsNotFound() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let result = await server.handleToolCallForTesting(name: "copy_event", arguments: [
            "event_id": .string("reminder-id"), "target_calendar": .string("Work")])
        XCTAssertEqual(result.isError, true)
        guard case let .text(text, _, _)? = result.content.first else { return XCTFail("no text content") }
        XCTAssertTrue(text.contains("Event not found: reminder-id"), text)
    }

    /// #288: a failed lookup while reading a date is about that event, so that row fails and the
    /// others run; it does not reach the move. An access error is about every row, and stops the call.
    func testMoveEventsBatchFailsOnlyTheRowWhoseZoneLookupFailed() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        let raw = try await server.executeToolCall(name: "move_events_batch", arguments: [
            "target_calendar": .string("Work"),
            "event_ids": .array([.string("first"), .string("lookup-failed"), .string("last")]),
            "occurrence_dates": .array([.string("2026-10-21"), .string("2026-10-21"), .string("2026-10-21")])])
        let response = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        XCTAssertEqual(response["succeeded"] as? Int, 2)
        XCTAssertEqual(response["failed"] as? Int, 1)
        let results = try XCTUnwrap(response["results"] as? [[String: Any]])
        XCTAssertEqual(results.map { $0["event_id"] as? String }, ["first", "lookup-failed", "last"], "the rows keep their order")
        let error = try XCTUnwrap(results[1]["error"] as? String)
        XCTAssertTrue(error.contains("may still exist"), error)
        let calls = await fake.moveCalls
        XCTAssertEqual(calls.map(\.identifier), ["first", "last"])
    }

    func testMoveEventsBatchStopsOnAnAccessErrorWhileReadingADate() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        do {
            _ = try await server.executeToolCall(name: "move_events_batch", arguments: [
                "target_calendar": .string("Work"),
                "event_ids": .array([.string("first"), .string("denied")]),
                "occurrence_dates": .array([.string("2026-10-21"), .string("2026-10-21")])])
            XCTFail("an access error stops the call")
        } catch {
            XCTAssertTrue(error is EventKitError, "\(error)")
        }
        let calls = await fake.moveCalls
        XCTAssertTrue(calls.isEmpty)
    }

    /// #260: in move_events_batch the not-found row fails on its own and the rows after it still
    /// run (envelope only, as above); before the fix the process aborted there with earlier rows
    /// already moved.
    func testMoveBatchReportsANotFoundRowAndMovesTheRest() async throws {
        let history = CalendarUndoManager()
        let server = try await TestServer.make(eventCopySource: CopyFake(history: history))
        let rows = try await move(server, ["event_ids": .array([.string("reminder-id"), .string("good")])])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [false, true])
        XCTAssertEqual(rows[0]["error"] as? String, "Event not found: reminder-id")
        let recorded = await history.history()
        XCTAssertEqual(recorded.count, 1)
    }

    func testSpanAndIndexAlignedOccurrenceDatesReachTheSource() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        _ = try await move(server, ["event_ids": .array([.string("a"), .string("b")]),
                                    "span": .string("all"),
                                    "occurrence_dates": .array([.string("2026-10-21T10:00:00+08:00"), .null])])
        let calls = await fake.moveCalls
        XCTAssertEqual(calls.map(\.identifier), ["a", "b"])
        XCTAssertEqual(calls.map(\.span), [.all, .all])
        XCTAssertEqual(calls[0].occurrenceDate, ISO8601DateFormatter().date(from: "2026-10-21T02:00:00Z"))
        XCTAssertNil(calls[1].occurrenceDate)
    }

    func testSpanDefaultsToThis() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        _ = try await move(server, ["event_ids": .array([.string("a")])])
        let calls = await fake.moveCalls
        XCTAssertEqual(calls.map(\.span), [.this])
    }

    func testOccurrenceDatesOfTheWrongLengthAreRejectedBeforeAnyWrite() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        do {
            _ = try await move(server, ["event_ids": .array([.string("a"), .string("b")]),
                                        "occurrence_dates": .array([.string("2026-10-21")])])
            XCTFail("length mismatch must be rejected")
        } catch {}
        let calls = await fake.moveCalls
        XCTAssertEqual(calls, [])
    }

    func testUnknownSpanIsRejected() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        do { _ = try await move(server, ["event_ids": .array([.string("a")]), "span": .string("future")]); XCTFail("span") } catch {}
    }

    private func copyMove(_ id: String) async throws -> [String: Any] {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let raw = try await server.executeToolCall(name: "copy_event", arguments: [
            "event_id": .string(id), "target_calendar": .string("Work"), "delete_original": .bool(true)])
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    func testCopyEventMoveReportsWhetherTheIdentifierChanged() async throws {
        let result = try await copyMove("cross-account")
        XCTAssertEqual(result["action"] as? String, "moved")
        XCTAssertEqual(result["id_changed"] as? Bool, true)
    }

    /// Round 1 #11: the headline case — an in-place move keeps the identifier.
    func testCopyEventInPlaceMoveKeepsTheIdentifier() async throws {
        let result = try await copyMove("good")
        XCTAssertEqual(result["method"] as? String, "in_place")
        XCTAssertEqual(result["id_changed"] as? Bool, false)
        XCTAssertEqual(result["new_id"] as? String, "good")
    }

    /// Round 1 #2: a fallback copy through copy_event discloses what it did not keep.
    func testCopyEventFallbackCopyReportsMethodAndNotCarriedOver() async throws {
        let result = try await copyMove("fallback")
        XCTAssertEqual(result["method"] as? String, "copied")
        XCTAssertEqual(result["not_carried_over"] as? [String], ["structured_location"])
    }

    private func plainCopy(_ id: String) async throws -> [String: Any] {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let raw = try await server.executeToolCall(name: "copy_event", arguments: [
            "event_id": .string(id), "target_calendar": .string("Work")])
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    /// #272: a plain copy that could not keep availability (the target calendar does not support
    /// the value) says so, with the same key as a move.
    func testPlainCopyReportsNotCarriedOver() async throws {
        let result = try await plainCopy("free-to-busy-only")
        XCTAssertEqual(result["action"] as? String, "copied")
        XCTAssertEqual(result["not_carried_over"] as? [String], ["availability"])
        XCTAssertNil(result["method"], "method and id_changed are for a move")
    }

    /// #272: a plain copy that kept everything lists nothing.
    func testPlainCopyThatKeptEverythingListsNothing() async throws {
        let result = try await plainCopy("good")
        XCTAssertEqual(result["action"] as? String, "copied")
        XCTAssertNil(result["not_carried_over"])
    }

    /// Round 2 #5: copy_event to the event's own calendar did nothing; say so.
    func testCopyEventMoveToTheCurrentCalendarReportsUnchanged() async throws {
        let result = try await copyMove("same-calendar")
        XCTAssertEqual(result["action"] as? String, "unchanged")
        XCTAssertEqual(result["method"] as? String, "unchanged")
        XCTAssertEqual(result["id_changed"] as? Bool, false)
    }

    /// Round 2 #3: non-string ids would shift occurrence_dates onto the wrong event.
    func testNonStringEventIdsAreRejected() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        do {
            _ = try await move(server, ["event_ids": .array([.string("a"), .int(1), .string("b")]),
                                        "occurrence_dates": .array([.string("2026-10-21"), .string("2026-10-28")])])
            XCTFail("a non-string event id must be rejected")
        } catch {}
        let calls = await fake.moveCalls
        XCTAssertEqual(calls, [])
    }

    /// Round 1 #1: an event already in the target calendar is reported unchanged.
    func testMoveToTheCurrentCalendarIsReportedUnchanged() async throws {
        let server = try await TestServer.make(eventCopySource: CopyFake(history: CalendarUndoManager()))
        let row = try await move(server, ["event_ids": .array([.string("same-calendar")])])[0]
        XCTAssertEqual(row["method"] as? String, "unchanged")
        XCTAssertEqual(row["id_changed"] as? Bool, false)
    }

    /// Round 1 #4: a date-only occurrence date is read in the event's own time zone, as
    /// delete_event does.
    func testDateOnlyOccurrenceDateUsesTheEventsTimeZone() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        _ = try await move(server, ["event_ids": .array([.string("ny-series")]),
                                    "occurrence_dates": .array([.string("2026-10-21")])])
        // Round 4: the fake's zone differs from the host's on any host (New York, or Tokyo).
        let zone = TestZones.eventZone(differingFromHostAt: TestZones.noonUTC("2026-10-21"))
        let calls = await fake.moveCalls
        XCTAssertEqual(calls.first?.occurrenceDate, TestZones.midnight("2026-10-21", in: zone))
    }

    /// #270 round 3: an access error from the zone lookup reaches the caller before any move.
    func testAnAccessErrorFromTheZoneLookupStopsTheBatchBeforeAnyMove() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        do {
            _ = try await move(server, ["event_ids": .array([.string("good"), .string("denied")]),
                                        "occurrence_dates": .array([.null, .string("2026-10-21")])])
            XCTFail("the access error must surface")
        } catch let error as EventKitError {
            guard case .accessDenied = error else { return XCTFail("\(error)") }
        }
        let calls = await fake.moveCalls
        XCTAssertEqual(calls, [])
    }

    /// Round 1 #10: a present but non-array occurrence_dates is rejected, not ignored.
    func testNonArrayOccurrenceDatesIsRejected() async throws {
        let fake = CopyFake(history: CalendarUndoManager())
        let server = try await TestServer.make(eventCopySource: fake)
        do {
            _ = try await move(server, ["event_ids": .array([.string("a")]), "occurrence_dates": .string("2026-10-21")])
            XCTFail("a string occurrence_dates must be rejected")
        } catch {}
        let calls = await fake.moveCalls
        XCTAssertEqual(calls, [])
    }

    func testCopyOnlyLeavesHistoryUntouched() async throws {
        let history = CalendarUndoManager()
        let server = try await TestServer.make(eventCopySource: CopyFake(history: history))
        let raw = try await server.executeToolCall(name: "copy_event", arguments: ["event_id": .string("good"), "target_calendar": .string("Work")])
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        XCTAssertEqual(result["action"] as? String, "copied")
        let count = await history.undoCount
        XCTAssertEqual(count, 0)
    }
}
