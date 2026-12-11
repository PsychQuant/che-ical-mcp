import MCP
import XCTest
@testable import CheICalMCP

/// #628: `travel_time_minutes` on `create_event`, `create_events_batch` and `update_event`, driven
/// through `FakeEventWriteSource` (Helpers/), which keeps the minutes asked for, refuses a create
/// titled `no-key` as `TRAVEL_TIME_UNSUPPORTED`, and reports 15 minutes for an existing duplicate.
final class EventTravelTimeHandlerTests: XCTestCase {
    private func object(_ raw: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    private func create(_ server: CheICalMCPServer, title: String, minutes: Value) async throws -> [String: Any] {
        try object(await server.executeToolCall(name: "create_event", arguments: [
            "title": .string(title), "calendar_name": .string("Work"),
            "start_time": .string("2027-05-10T09:00:00+08:00"), "end_time": .string("2027-05-10T10:00:00+08:00"),
            "travel_time_minutes": minutes]))
    }

    // spec-example: event-travel-time / thirty minutes on a create
    func testCreatePassesTheMinutesAndReportsWhatWasSaved() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try await create(server, title: "Visit", minutes: .int(30))
        XCTAssertEqual(result["travel_time_minutes"] as? Int, 30)
        XCTAssertNil(result["travel_time_note"])
        let creates = await fake.creates
        XCTAssertEqual(creates.map(\.travelTimeMinutes), [30])
    }

    // spec-example: event-travel-time / a missing key writes nothing
    func testAMissingKeyIsRefusedWithItsCode() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        do {
            _ = try await create(server, title: "no-key", minutes: .int(30))
            XCTFail("expected TRAVEL_TIME_UNSUPPORTED")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("TRAVEL_TIME_UNSUPPORTED"), "\(error)")
        }
    }

    // spec-example: event-travel-time / a value out of range
    func testAValueOutOfRangeIsRefusedAndNothingIsCreated() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        for value: Value in [.int(-5), .int(1441)] {
            do {
                _ = try await create(server, title: "Bad", minutes: value)
                XCTFail("\(value) was accepted")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("from 0 to 1440"), "\(error)")
            }
        }
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    func testASkippedDuplicateReportsTheExistingValue() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, title: "duplicate", minutes: .int(30))
        XCTAssertEqual(result["action"] as? String, "skipped")
        XCTAssertEqual(result["travel_time_minutes"] as? Int, 15)
        XCTAssertTrue((result["travel_time_note"] as? String)?.contains("wrote nothing") == true)
    }

    func testABatchRowOutOfRangeFailsAlone() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        func row(_ title: String, _ minutes: Int) -> Value {
            .object(["title": .string(title), "calendar_name": .string("Work"), "travel_time_minutes": .int(minutes),
                     "start_time": .string("2027-05-10T09:00:00+08:00"), "end_time": .string("2027-05-10T10:00:00+08:00")])
        }
        let batch = try object(await server.executeToolCall(name: "create_events_batch", arguments: [
            "events": .array([row("A", 20), row("B", 9999)])]))
        let rows = try XCTUnwrap(batch["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [true, false])
        XCTAssertEqual(rows[0]["travel_time_minutes"] as? Int, 20)
        XCTAssertTrue((rows[1]["error"] as? String)?.contains("from 0 to 1440") == true, "\(rows[1])")
        let creates = await fake.creates
        XCTAssertEqual(creates.map(\.title), ["A"])
    }

    func testUpdatePassesTheMinutesAndItsKey() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try object(await server.executeToolCall(name: "update_event", arguments: [
            "event_id": .string("event-1"), "travel_time_minutes": .int(0)]))
        XCTAssertEqual(result["travel_time_minutes"] as? Int, 0)
        let updates = await fake.updates
        XCTAssertEqual(updates.map(\.travelTimeMinutes), [0])
        XCTAssertEqual(updates.first?.fields, ["event_id", "travel_time_minutes"])
    }

    // spec-example: event-travel-time / a read with travel time, and one without
    func testReadsCarryPositiveMinutesOnly() async throws {
        let server = try await TestServer.make()
        XCTAssertEqual(server.formatEventDict(FakeFormattableEvent())["travel_time_minutes"] as? Int, 30)
        var none = FakeFormattableEvent()
        none.formatTravelTimeMinutes = 0
        XCTAssertNil(server.formatEventDict(none)["travel_time_minutes"])
        none.formatTravelTimeMinutes = nil
        XCTAssertNil(server.formatEventDict(none)["travel_time_minutes"])
        XCTAssertNil(server.formatEventDict(FakeFormattableEvent(), detailLevel: "summary")["travel_time_minutes"])
    }
}
