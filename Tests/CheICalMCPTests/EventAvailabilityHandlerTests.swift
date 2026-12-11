import MCP
import XCTest
@testable import CheICalMCP

/// #657: `availability` on `create_event`, `create_events_batch` and `update_event`, driven through
/// `FakeEventWriteSource` (Helpers/), which saves the value asked for except on an event titled or
/// identified `unsupported`, where it keeps `busy`, and reports `busy` for an existing duplicate.
final class EventAvailabilityHandlerTests: XCTestCase {
    private func object(_ raw: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    private func create(_ server: CheICalMCPServer, title: String, availability: Value) async throws -> [String: Any] {
        try object(await server.executeToolCall(name: "create_event", arguments: [
            "title": .string(title), "calendar_name": .string("Work"), "all_day": .bool(true),
            "start_time": .string("2027-05-10"), "end_time": .string("2027-05-10"), "availability": availability]))
    }

    // spec-example: event-availability / free on an all-day create
    func testCreatePassesTheValueAndReportsWhatWasSaved() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try await create(server, title: "On call", availability: .string("free"))
        XCTAssertEqual(result["action"] as? String, "created")
        XCTAssertEqual(result["availability"] as? String, "free")
        XCTAssertNil(result["availability_note"])
        let creates = await fake.creates
        XCTAssertEqual(creates.map(\.availability), ["free"])
    }

    func testCreateWithoutTheArgumentPassesNothingAndAddsNoField() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try object(await server.executeToolCall(name: "create_event", arguments: [
            "title": .string("Plain"), "calendar_name": .string("Work"),
            "start_time": .string("2027-05-10T09:00:00+08:00"), "end_time": .string("2027-05-10T10:00:00+08:00")]))
        XCTAssertNil(result["availability"])
        let creates = await fake.creates
        XCTAssertEqual(creates.map(\.availability), [nil])
    }

    // spec-example: event-availability / tentative where the calendar keeps busy
    func testAValueTheCalendarDidNotKeepIsNoted() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, title: "unsupported", availability: .string("tentative"))
        XCTAssertEqual(result["availability"] as? String, "busy")
        XCTAssertTrue((result["availability_note"] as? String)?.contains("does not support tentative") == true)
    }

    // spec-example: event-availability / a retry with another value
    func testASkippedDuplicateReportsTheExistingValue() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, title: "duplicate", availability: .string("free"))
        XCTAssertEqual(result["action"] as? String, "skipped")
        XCTAssertEqual(result["availability"] as? String, "busy")
        XCTAssertTrue((result["availability_note"] as? String)?.contains("wrote nothing") == true)
    }

    // spec-example: event-availability / an unknown value writes nothing
    func testAnUnknownValueIsRefusedAndNothingIsCreated() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        for value: Value in [.string("FREE"), .string("out of office")] {
            do {
                _ = try await create(server, title: "Bad", availability: value)
                XCTFail("\(value) was accepted")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("availability must be one of busy, free, tentative, unavailable"), "\(error)")
            }
        }
        // A value that is not a string is refused by the schema check before the handler reads it.
        do {
            _ = try await create(server, title: "Bad", availability: .int(0))
            XCTFail("0 was accepted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("availability must be a string"), "\(error)")
        }
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    // spec-example: event-availability / one batch row with an unknown value
    func testABatchRowWithAnUnknownValueFailsAloneAndTheOthersCarryTheirValues() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        func row(_ title: String, _ availability: String?) -> Value {
            var item: [String: Value] = ["title": .string(title), "calendar_name": .string("Work"), "all_day": .bool(true),
                                         "start_time": .string("2027-05-10"), "end_time": .string("2027-05-10")]
            if let availability { item["availability"] = .string(availability) }
            return .object(item)
        }
        let batch = try object(await server.executeToolCall(name: "create_events_batch", arguments: [
            "events": .array([row("Hunt 1", "free"), row("Hunt 2", "freee"), row("Hunt 3", nil)])]))
        let rows = try XCTUnwrap(batch["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [true, false, true])
        XCTAssertEqual(rows[0]["availability"] as? String, "free")
        XCTAssertTrue((rows[1]["error"] as? String)?.contains("availability must be") == true, "\(rows[1])")
        XCTAssertNil(rows[2]["availability"])
        let creates = await fake.creates
        XCTAssertEqual(creates.map(\.title), ["Hunt 1", "Hunt 3"])
        XCTAssertEqual(creates.map(\.availability), ["free", nil])
    }

    func testUpdatePassesTheValueAndItsKeyAndReportsWhatWasSaved() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try object(await server.executeToolCall(name: "update_event", arguments: [
            "event_id": .string("event-1"), "availability": .string("free")]))
        XCTAssertEqual(result["availability"] as? String, "free")
        XCTAssertNil(result["availability_note"])
        let updates = await fake.updates
        XCTAssertEqual(updates.map(\.availability), ["free"])
        // The call's keys reach the manager's closed lists (#416, #263), which refuse or do not
        // restore a key they have not classified.
        XCTAssertEqual(updates.first?.fields, ["event_id", "availability"])

        let kept = try object(await server.executeToolCall(name: "update_event", arguments: [
            "event_id": .string("unsupported"), "availability": .string("unavailable")]))
        XCTAssertEqual(kept["availability"] as? String, "busy")
        XCTAssertTrue((kept["availability_note"] as? String)?.contains("does not support unavailable") == true)
    }

    func testAnUpdateWithAnUnknownValueWritesNothing() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        do {
            _ = try await server.executeToolCall(name: "update_event", arguments: [
                "event_id": .string("event-1"), "availability": .string("away")])
            XCTFail("an unknown value was accepted")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("availability must be"), "\(error)")
        }
        let updates = await fake.updates
        XCTAssertTrue(updates.isEmpty)
    }

    // spec-example: event-availability / free on a read, and none
    func testEventReadsCarryTheValueAndLeaveItOutWhenTheCalendarKeepsNone() async throws {
        let server = try await TestServer.make()
        XCTAssertEqual(server.formatEventDict(FakeFormattableEvent())["availability"] as? String, "free")
        var none = FakeFormattableEvent()
        none.formatAvailability = nil
        XCTAssertNil(server.formatEventDict(none)["availability"])
        XCTAssertNil(server.formatEventDict(FakeFormattableEvent(), detailLevel: "summary")["availability"])
        XCTAssertEqual(server.formatEventDict(FakeFormattableEvent(), fields: ["availability"]).keys.sorted(), ["availability", "id"])
    }
}
