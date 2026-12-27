import MCP
import XCTest
@testable import CheICalMCP

/// `create_event` and `create_events_batch` driven through `FakeEventWriteSource` (Helpers/).
final class EventCreateHandlerTests: XCTestCase {
    private func object(_ raw: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
    }

    private func create(_ server: CheICalMCPServer, title: String = "Trip", allDay: Bool,
                        start: String, end: String) async throws -> [String: Any] {
        try object(await server.executeToolCall(name: "create_event", arguments: [
            "title": .string(title), "calendar_name": .string("Work"), "all_day": .bool(allDay),
            "start_time": .string(start), "end_time": .string(end)]))
    }

    private var shiftedEnd: String { FakeEventWriteSource.behindHost("2027-04-11", "23:30:00") }

    // Fixed to the 2028 Havana transition used by the #546 report and device cells.
    func testAllDayCreateUsesTheGapsFirstInstantInTheProcessZone() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try await create(server, allDay: true, start: "2028-03-12", end: "2028-03-12")
        XCTAssertEqual(result["action"] as? String, "created")
        let requests = await fake.creates
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.startDate, request.endDate)
        if TimeZone.current.identifier == "America/Havana" {
            XCTAssertEqual(request.startDate, ISO8601DateFormatter().date(from: "2028-03-12T05:00:00Z"))
        }
    }

    func testTimedCreateStillRefusesTheGapAsADateOnlyEndpoint() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        do {
            _ = try await server.executeToolCall(name: "create_event", arguments: [
                "title": .string("Timed gap"), "timezone": .string("America/Havana"),
                "start_time": .string("2028-03-12"), "end_time": .string("2028-03-12T02:00:00")])
            XCTFail("Expected timed endpoint to keep the existing refusal")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("2028-03-12"), String(describing: error))
        }
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    func testImplicitlyTimedEndpointsStillRefuseTheGapWithoutATimeZone() async throws {
        try TestZones.requireHavanaProcess()
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        // Match the reported 2028 Havana transition used by the device cells.
        let timed: [String: Value] = [
            "title": .string("Timed gap"), "start_time": .string("2028-03-12"),
            "end_time": .string("2028-03-12T02:00:00")
        ]
        do {
            _ = try await server.executeToolCall(name: "create_event", arguments: timed)
            XCTFail("Expected the date-only endpoint to be refused")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("'2028-03-12' has no 00:00 in America/Havana"), error.localizedDescription)
        }
        let batch = try object(await server.executeToolCall(name: "create_events_batch",
                                                           arguments: ["events": .array([.object(timed)])]))
        let rows = try XCTUnwrap(batch["results"] as? [[String: Any]])
        XCTAssertEqual(rows.first?["success"] as? Bool, false)
        XCTAssertTrue((rows.first?["error"] as? String)?.contains("'2028-03-12' has no 00:00 in America/Havana") == true)
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    // spectra-scenario: skipped-wall-time / A date alone where an instant is needed / a date alone whose midnight is skipped
    func testAQueryBoundAndALastDaySayWhatToSend() async throws {
        try TestZones.requireHavanaProcess()
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let series: [String: Value] = [
            "title": .string("Daily"), "calendar_name": .string("Work"), "start_time": .string("2028-03-11T10:00:00"),
            "end_time": .string("2028-03-11T11:00:00"),
            "recurrence": .object(["frequency": .string("daily"), "end_date": .string("2028-03-12")])]
        for (tool, arguments, end) in [
            ("list_events", ["start_date": .string("2028-03-12"), "end_date": .string("2028-03-13")] as [String: Value], "its first one is 2028-03-12T01:00:00"),
            ("create_event", series, "its last one is 2028-03-12T23:59:59")] {
            do {
                _ = try await server.executeToolCall(name: tool, arguments: arguments)
                XCTFail("Expected \(tool) to refuse the date")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("'2028-03-12' has no 00:00 in America/Havana"), error.localizedDescription)
                XCTAssertTrue(error.localizedDescription.hasSuffix(end), error.localizedDescription)
            }
        }
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    /// #638: with no `timezone` in the call, the refusals name the zone of this process, which they were read in.
    func testWithoutATimezoneTheRefusalNamesTheZoneOfTheProcess() async throws {
        try TestZones.requireHavanaProcess()
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        for (start, expected) in [("2028-03-12T00:30:00", "'2028-03-12T00:30:00' does not exist in America/Havana"),
                                  ("2028-03-12", "'2028-03-12' has no 00:00 in America/Havana")] {
            do {
                _ = try await server.executeToolCall(name: "create_event", arguments: [
                    "title": .string("Gap"), "start_time": .string(start), "end_time": .string("2028-03-12T02:00:00")])
                XCTFail("Expected \(start) to be refused")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains(expected), error.localizedDescription)
            }
        }
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    /// #567: a timed start inside the zone's skipped interval is refused as a time that does not
    /// exist in the `timezone` the call names, and nothing is written; a batch row says the same.
    func testATimedStartInsideAGapIsRefusedAsNotExistingInTheCallsZone() async throws {
        let gap = try XCTUnwrap(SkippedWallTimeTests.transition("America/Los_Angeles", forward: true))
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let row: [String: Value] = [
            "title": .string("Gap"), "calendar_name": .string("Work"), "timezone": .string("America/Los_Angeles"),
            "start_time": .string(gap.middle), "end_time": .string(gap.firstAfter)]
        let expected = FlexibleDate.skippedWallTime(gap.middle, zone: gap.zone).localizedDescription
        do {
            _ = try await server.executeToolCall(name: "create_event", arguments: row)
            XCTFail("Expected a start inside the gap to be refused")
        } catch {
            XCTAssertEqual(error.localizedDescription, expected)
        }
        let batch = try object(await server.executeToolCall(name: "create_events_batch",
                                                           arguments: ["events": .array([.object(row)])]))
        let rows = try XCTUnwrap(batch["results"] as? [[String: Any]])
        XCTAssertEqual(rows.first?["success"] as? Bool, false)
        XCTAssertEqual(rows.first?["error"] as? String, expected)
        let creates = await fake.creates
        XCTAssertTrue(creates.isEmpty)
    }

    func testBatchCreateAcceptsTheGapInAllDayRowsAndRefusesTimedRows() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let result = try object(await server.executeToolCall(name: "create_events_batch", arguments: [
            "events": .array([
                .object(["title": .string("All-day"), "all_day": .bool(true),
                         "start_time": .string("2028-03-11"), "end_time": .string("2028-03-12")]),
                .object(["title": .string("Timed"), "timezone": .string("America/Havana"),
                         "start_time": .string("2028-03-12"), "end_time": .string("2028-03-12T02:00:00")])
            ])]))
        let rows = try XCTUnwrap(result["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [true, false])
        let requests = await fake.creates
        let create = try XCTUnwrap(requests.first)
        XCTAssertEqual(requests.count, 1)
        XCTAssertTrue(create.isAllDay)
        if TimeZone.current.identifier == "America/Havana" {
            XCTAssertEqual(create.endDate, ISO8601DateFormatter().date(from: "2028-03-12T05:00:00Z"))
        }
    }

    func testARecurrenceEndKeepsStrictParsingWhileAnExclusionCanNameTheGap() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        let args: [String: Value] = [
            "title": .string("Recurrence"), "timezone": .string("America/Havana"),
            "start_time": .string("2028-03-11T10:00:00"), "end_time": .string("2028-03-11T11:00:00")
        ]
        do {
            _ = try await server.executeToolCall(name: "create_event", arguments: args.merging([
                "recurrence": .object(["frequency": .string("daily"), "end_date": .string("2028-03-12")])
            ]) { _, value in value })
            XCTFail("Expected a recurrence end date to keep the existing refusal")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("2028-03-12"), String(describing: error))
        }
        let result = try object(await server.executeToolCall(name: "create_event", arguments: args.merging([
            "recurrence": .object(["frequency": .string("daily"), "occurrence_count": .int(3),
                                   "excluded_occurrence_dates": .array([.string("2028-03-12")])])
        ]) { _, value in value }))
        XCTAssertEqual(result["exclusion_count"] as? Int, 1)
        let requests = await fake.creates
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.last?.recurrenceRule?.excludedOccurrenceDates,
                       [try XCTUnwrap(ISO8601DateFormatter().date(from: "2028-03-12T05:00:00Z"))])
    }

    // MARK: - #372 create_event

    func testAnAllDayCreateWithAnEndWhoseOffsetMovesTheDayWarns() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, allDay: true, start: "2027-04-10", end: shiftedEnd)
        XCTAssertEqual(result["action"] as? String, "created")
        XCTAssertEqual(result["id"] as? String, "created-1")
        let warnings = try XCTUnwrap(result["warnings"] as? [[String: Any]])
        XCTAssertEqual(warnings.count, 1)
        XCTAssertEqual(warnings[0]["field"] as? String, "end_time")
        XCTAssertEqual(warnings[0]["written_day"] as? String, "2027-04-11")
        XCTAssertEqual(warnings[0]["host_day"] as? String, "2027-04-12")
    }

    /// A duplicate `skipped` answer carries the warning too, so created and skipped stay congruent.
    func testASkippedDuplicateCarriesTheWarning() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, title: "duplicate", allDay: true, start: "2027-04-10", end: shiftedEnd)
        XCTAssertEqual(result["action"] as? String, "skipped")
        let warnings = try XCTUnwrap(result["warnings"] as? [[String: Any]])
        XCTAssertEqual(warnings.count, 1)
        try assertSkippedWording(warnings[0])
    }

    /// Verify round 3: on a skipped duplicate the days are the request's, not the existing event's
    /// (whose end differs here), so the message says the request would be written that way and the
    /// existing event was not changed.
    private func assertSkippedWording(_ warning: [String: Any], file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(warning["written_day"] as? String, "2027-04-11", file: file, line: line)
        XCTAssertEqual(warning["host_day"] as? String, "2027-04-12", file: file, line: line)
        let message = try XCTUnwrap(warning["message"] as? String, file: file, line: line)
        XCTAssertTrue(message.contains("the request's dates would be written ending on 2027-04-12"), message, file: file, line: line)
        XCTAssertTrue(message.contains("the existing event was not changed"), message, file: file, line: line)
        XCTAssertFalse(message.contains("the event ends on"), message, file: file, line: line)
    }

    func testACreatedEventsWarningSaysTheEventEndsOnTheHostDay() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, allDay: true, start: "2027-04-10", end: shiftedEnd)
        let message = try XCTUnwrap((result["warnings"] as? [[String: Any]])?.first?["message"] as? String)
        XCTAssertTrue(message.contains("the event ends on 2027-04-12"), message)
        XCTAssertFalse(message.contains("not changed"), message)
    }

    func testATimedCreateDoesNotWarn() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, allDay: false,
                                      start: FakeEventWriteSource.behindHost("2027-04-11", "22:30:00"), end: shiftedEnd)
        XCTAssertEqual(result["action"] as? String, "created")
        XCTAssertNil(result["warnings"])
    }

    func testAnAllDayCreateWithoutOffsetsDoesNotWarn() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        let result = try await create(server, allDay: true, start: "2027-04-10", end: "2027-04-12")
        XCTAssertNil(result["warnings"])
    }

    func testTheCreateRequestCarriesTheCallsFields() async throws {
        let fake = FakeEventWriteSource()
        let server = try await TestServer.make(eventWriteSource: fake)
        _ = try await create(server, allDay: true, start: "2027-04-10", end: "2027-04-12")
        let creates = await fake.creates
        let request = try XCTUnwrap(creates.first)
        XCTAssertEqual(request.title, "Trip")
        XCTAssertEqual(request.calendarName, "Work")
        XCTAssertTrue(request.isAllDay)
    }

    // MARK: - #372 create_events_batch

    func testBatchItemsCarryTheirOwnWarnings() async throws {
        let server = try await TestServer.make(eventWriteSource: FakeEventWriteSource())
        func item(_ title: String, allDay: Bool, end: String) -> Value {
            .object(["title": .string(title), "calendar_name": .string("Work"), "all_day": .bool(allDay),
                     "start_time": .string("2027-04-10"), "end_time": .string(end)])
        }
        let result = try object(await server.executeToolCall(name: "create_events_batch", arguments: [
            "events": .array([item("shifted", allDay: true, end: shiftedEnd),
                              item("plain", allDay: true, end: "2027-04-12"),
                              item("timed", allDay: false, end: shiftedEnd),
                              item("duplicate", allDay: true, end: shiftedEnd)])]))
        let rows = try XCTUnwrap(result["results"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["success"] as? Bool }, [true, true, true, true])
        let warnings = rows.map { ($0["warnings"] as? [[String: Any]])?.map { $0["field"] as? String } }
        XCTAssertEqual(warnings[0], ["end_time"])
        XCTAssertNil(warnings[1])
        XCTAssertNil(warnings[2])
        XCTAssertEqual(warnings[3], ["end_time"])
        XCTAssertEqual(rows[3]["skipped"] as? Bool, true)
        try assertSkippedWording(try XCTUnwrap((rows[3]["warnings"] as? [[String: Any]])?.first))
        let created = try XCTUnwrap((rows[0]["warnings"] as? [[String: Any]])?.first?["message"] as? String)
        XCTAssertFalse(created.contains("not changed"), created)
    }
}
