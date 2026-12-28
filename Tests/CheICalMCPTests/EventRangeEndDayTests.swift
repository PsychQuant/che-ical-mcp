import EventKit
import MCP
import XCTest
@testable import CheICalMCP

/// #786: a date-only `end_date` of `list_events`, `search_events` and `find_duplicate_events` includes that
/// day. The handlers' reads go to a recorder, so no test reads the live Calendar store.
final class EventRangeEndDayTests: XCTestCase {
    private actor Recorder: EventRangeReadSource, DuplicateSearchSource {
        struct Range: Equatable { let start: Date?; let end: Date? }
        private(set) var ranges: [Range] = []

        func listEventValues<Info: Sendable>(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?,
                                             pick: EventRowPick<Info>) async throws -> EventRowsPicked<Info> {
            ranges.append(Range(start: startDate, end: endDate))
            return EventRowsPicked.picking([EKEvent](), pick)
        }
        func searchEventValues<Info: Sendable>(keywords: [String], matchMode: String, startDate: Date?, endDate: Date?,
                                               calendarName: String?, calendarSource: String?,
                                               pick: EventRowPick<Info>) async throws -> EventRowsPicked<Info> {
            ranges.append(Range(start: startDate, end: endDate))
            return EventRowsPicked.picking([EKEvent](), pick)
        }
        func checkConflictValues(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?,
                                 excludeEventId: String?) async throws -> [EventReadValue] {
            ranges.append(Range(start: startDate, end: endDate))
            return []
        }
        func findDuplicateEvents(calendarNames: [String]?, startDate: Date, endDate: Date,
                                 toleranceMinutes: Int) async throws -> DuplicateSearchValue {
            ranges.append(Range(start: startDate, end: endDate))
            return DuplicateSearchValue(calendarsChecked: ["A", "B"], pairs: [])
        }
    }

    private static let tools: [(name: String, extra: [String: Value])] = [
        ("list_events", [:]), ("search_events", ["keyword": .string("lunch")]), ("find_duplicate_events", [:])]

    /// The one range `tool` read for these two values, and its response.
    private func read(_ tool: String, _ extra: [String: Value], from start: String, to end: String) async throws -> (Recorder.Range, [String: Any]) {
        let recorder = Recorder()
        let server = try await TestServer.make(duplicateSearchSource: recorder, eventRangeReadSource: recorder)
        let raw = try await server.executeToolCall(name: tool, arguments: extra.merging(
            ["start_date": .string(start), "end_date": .string(end)]) { $1 })
        let ranges = await recorder.ranges
        XCTAssertEqual(ranges.count, 1, tool)
        let response = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
        return (try XCTUnwrap(ranges.first, tool), try XCTUnwrap(response, tool))
    }

    func testADateOnlyEndReadsThatWholeDay() async throws {
        let first = TestZones.midnight("2027-04-10", in: .current)
        let lastSecond = TestZones.midnight("2027-04-12", in: .current).addingTimeInterval(-1)
        for tool in Self.tools {
            let (range, response) = try await read(tool.name, tool.extra, from: "2027-04-10", to: "2027-04-11")
            XCTAssertEqual(range, Recorder.Range(start: first, end: lastSecond), tool.name)
            if tool.name == "search_events" {
                let searched = try XCTUnwrap(response["searched_range"] as? [String: Any])
                XCTAssertEqual((searched["end"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }, lastSecond)
            }
        }
    }

    /// One day given as both ends is that day; it was an empty range.
    func testTheSameDayAsBothEndsIsThatDay() async throws {
        let day = Recorder.Range(start: TestZones.midnight("2027-04-10", in: .current),
                                 end: TestZones.midnight("2027-04-11", in: .current).addingTimeInterval(-1))
        for tool in Self.tools {
            let (range, _) = try await read(tool.name, tool.extra, from: "2027-04-10", to: "2027-04-10")
            XCTAssertEqual(range, day, tool.name)
        }
    }

    /// An end with a time is the instant given, midnight included.
    func testAnEndWithATimeIsTheInstantGiven() async throws {
        let midnight = TestZones.midnight("2027-04-11", in: .current)
        for tool in Self.tools {
            for (text, expected) in [("2027-04-11T00:00:00", midnight),
                                     ("2027-04-11T00:00:00+08:00", ISO8601DateFormatter().date(from: "2027-04-11T00:00:00+08:00")!)] {
                let (range, _) = try await read(tool.name, tool.extra, from: "2027-04-09", to: text)
                XCTAssertEqual(range.end, expected, "\(tool.name) \(text)")
            }
        }
    }

    /// `check_conflicts` takes two instants, not days: a date alone is still its midnight.
    func testCheckConflictsStillReadsADateAsItsMidnight() async throws {
        let recorder = Recorder()
        let server = try await TestServer.make(eventRangeReadSource: recorder)
        _ = try await server.executeToolCall(name: "check_conflicts", arguments: [
            "start_time": .string("2027-04-10"), "end_time": .string("2027-04-11")])
        let ranges = await recorder.ranges
        XCTAssertEqual(ranges.map(\.end), [TestZones.midnight("2027-04-11", in: .current)])
    }

    func testTheSchemasSayThatADateOnlyIncludesTheDay() throws {
        let tools = CheICalMCPServer.defineTools()
        for (name, _) in Self.tools {
            let schema = try XCTUnwrap(tools.first { $0.name == name }?.inputSchema.objectValue, name)
            let text = try XCTUnwrap(schema["properties"]?.objectValue?["end_date"]?.objectValue?["description"]?.stringValue, name)
            XCTAssertTrue(text.contains("A date only (YYYY-MM-DD) includes that whole day in this Mac's time zone"), "\(name): \(text)")
        }
    }
}
