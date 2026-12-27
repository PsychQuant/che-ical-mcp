import EventKit
import MCP
import XCTest
@testable import CheICalMCP

/// #605: the id argument of the tools #604 left without one, from the tool call to the source it reaches.
/// The recorder notes what a source is asked for and runs the lookup the manager runs (`CalendarLookup.one`)
/// on calendars of its own, so a refusal comes back through the tool; past the lookup it stops, so nothing
/// is read or written.
final class CalendarIDEveryToolHandlerTests: XCTestCase {
    private struct Asked: Equatable { let name: String?; let source: String?; let id: String? }

    private actor Recorder: EventKitManaging, ReminderReadSource, EventCopySource, EventBatchDeletionSource, ReminderWriteSource,
        EventWriteSource, EventRangeReadSource {
        struct Stop: Error {}
        private(set) var asked: [Asked] = []
        private(set) var selected: [String] = []
        /// Whether a reminder whose list was found is answered as created, instead of stopping.
        private let creates: Bool
        init(creates: Bool = false) { self.creates = creates }

        /// Two calendars of one name in one account, as event calendars and as reminder lists.
        private func note(_ name: String?, _ source: String?, _ id: String?, _ arguments: CalendarArguments = .calendar) throws -> Never {
            asked.append(Asked(name: name, source: source, id: id))
            selected.append(try CalendarLookup.one(kind: .event, candidates: { _ in ["A1B2-C3", "D4E5-F6"] }, name: name, source: source, id: id,
                                                   arguments: arguments, identifier: { $0 }, title: { _ in "Work" }, sourceTitle: { _ in "iCloud" }))
            throw Stop()
        }
        func listCompletedReminderIdentifiers(calendarName: String?, calendarSource: String?, calendarID: String?) async throws -> [String] {
            try note(calendarName, calendarSource, calendarID)
        }
        func deleteRemindersBatch(identifiers: [String], onlyCompleted: Bool) async throws -> BatchDeleteResult { throw Stop() }
        func listReminderPage(completed: Bool?, calendarName: String?, calendarSource: String?, calendarID: String?, query: ReminderPageQuery) async throws -> ReminderPage {
            try note(calendarName, calendarSource, calendarID)
        }
        func searchReminderPage(keywords: [String], matchMode: String, calendarName: String?, calendarSource: String?, calendarID: String?, completed: Bool?,
                                query: ReminderPageQuery) async throws -> ReminderPage {
            try note(calendarName, calendarSource, calendarID)
        }
        func listReminderSnapshots(completed: Bool?, calendarName: String?, calendarSource: String?, calendarID: String?) async throws -> [ReminderReadSnapshot] {
            try note(calendarName, calendarSource, calendarID)
        }
        func searchReminderSnapshots(keywords: [String], matchMode: String, calendarName: String?, calendarSource: String?, calendarID: String?,
                                     completed: Bool?) async throws -> [ReminderReadSnapshot] { throw Stop() }
        func createReminder(_ request: ReminderCreateRequest) async throws -> EventKitManager.CreateReminderResult {
            // As the manager does, before its lookup.
            try CalendarLookup.requireNameOrID(name: request.calendarName, id: request.calendarID, creating: "reminders")
            do { try note(request.calendarName, request.calendarSource, request.calendarID) } catch is Stop where creates {}
            return .init(reminder: ReminderWriteSnapshot(id: "saved", title: request.title, notes: nil), isDuplicate: false, storeDiffers: [])
        }
        func updateReminder(_ request: ReminderUpdateRequest) async throws -> ReminderUpdateResult {
            try note(request.calendarName, request.calendarSource, request.calendarID)
        }
        func getReminder(identifier: String) async throws -> ReminderWriteSnapshot { throw Stop() }
        func listEventsForDeletion(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?,
                                   calendarID: String?) async throws -> [BatchDeletionListedEvent] {
            try note(calendarName, calendarSource, calendarID)
        }
        func deleteEventsBatch(items: [(identifier: String, occurrenceDate: Date?)], span: EKSpan, slots: [Date?]?) async throws -> BatchDeleteResult { throw Stop() }
        func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult { throw Stop() }
        func previewEventDeletion(identifier: String, span: EKSpan, spanAll: Bool, namedInTheCall: Set<String>, goneInTheCall: Set<String>,
                                  forecast: BatchDeletionForecastContext?) async throws -> BatchDeletionPreviewRow { throw Stop() }
        func copyEventValue(identifier: String, toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?, deleteOriginal: Bool) async throws -> EventCopyValue {
            try note(toCalendarName, toCalendarSource, toCalendarID, .target)
        }
        func moveEventValue(identifier: String, occurrenceDate: Date?, span: EventMovePolicy.Span, toCalendarName: String?, toCalendarSource: String?,
                            toCalendarID: String?) async throws -> EventMoveValue {
            try note(toCalendarName, toCalendarSource, toCalendarID, .target)
        }
        func eventTimeZone(identifier: String) async throws -> TimeZone? { nil }

        // The event tools of #604.
        func updateEventValue(_ request: EventUpdateRequest) async throws -> EventWriteValue { try note(request.calendarName, request.calendarSource, request.calendarID) }
        func createEventValue(_ request: EventCreateRequest) async throws -> EventCreateValue { try note(request.calendarName, request.calendarSource, request.calendarID) }
        func similarEventValues(title: String, calendarIdentifier: String, excluding: Set<String>, limit: Int) async throws -> [SimilarEventValue] { [] }
        func occurrenceDateTimeZone(identifier: String) async throws -> TimeZone? { nil }
        func listEventValues<Info: Sendable>(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?,
                                             pick: EventRowPick<Info>) async throws -> EventRowsPicked<Info> { try note(calendarName, calendarSource, nil) }
        func searchEventValues<Info: Sendable>(keywords: [String], matchMode: String, startDate: Date?, endDate: Date?, calendarName: String?, calendarSource: String?,
                                               pick: EventRowPick<Info>) async throws -> EventRowsPicked<Info> { try note(calendarName, calendarSource, nil) }
        func checkConflictValues(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?,
                                 excludeEventId: String?) async throws -> [EventReadValue] { try note(calendarName, calendarSource, nil) }
    }

    /// Runs one tool on a recorder: what its source was asked for, and the reply.
    private func run(_ tool: String, _ arguments: [String: Value]) async throws -> (asked: [Asked], selected: [String], reply: String, isError: Bool) {
        let recorder = Recorder()
        let server = try await TestServer.make(reminderCleanupSource: recorder, reminderReadSource: recorder, eventCopySource: recorder,
                                               eventWriteSource: recorder, eventBatchDeletionSource: recorder, eventRangeReadSource: recorder, reminderWriteSource: recorder)
        let result = await server.handleToolCallForTesting(name: tool, arguments: arguments)
        guard case .text(let text, _, _) = try XCTUnwrap(result.content.first) else { XCTFail("text expected"); return ([], [], "", true) }
        return (await recorder.asked, await recorder.selected, text, result.isError ?? false)
    }

    /// Runs `create_reminders_batch` on rows given without their title: what the source was asked for, and each row's answer.
    private func rows(_ rows: [[String: Value]]) async throws -> (asked: [Asked], success: [Bool], errors: [String?]) {
        let recorder = Recorder(creates: true)
        let server = try await TestServer.make(reminderWriteSource: recorder)
        let raw = try await server.executeToolCall(name: "create_reminders_batch", arguments: [
            "reminders": .array(rows.map { .object($0.merging(["title": .string("t")]) { $1 }) })])
        let results = try XCTUnwrap((JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])?["results"] as? [[String: Any]], raw)
        return (await recorder.asked, results.compactMap { $0["success"] as? Bool }, results.map { $0["error"] as? String })
    }

    /// The least a call of each tool needs besides the calendar.
    private static let tools: [(tool: String, prefix: String, arguments: [String: Value])] = [
        ("list_reminders", "", [:]), ("search_reminders", "", ["keyword": .string("x")]), ("list_reminder_tags", "", [:]),
        ("cleanup_completed_reminders", "", [:]), ("create_reminder", "", ["title": .string("t")]),
        ("update_reminder", "", ["reminder_id": .string("r")]),
        ("delete_events_batch", "", ["after_date": .string("2027-04-10"), "before_date": .string("2027-04-11")]),
        ("copy_event", "target_", ["event_id": .string("e")]), ("move_events_batch", "target_", ["event_ids": .array([.string("e")])])
    ]
    private static func key(_ prefix: String, _ name: String) -> String { prefix.isEmpty ? "calendar_" + name : name == "name" ? "target_calendar" : "target_calendar_" + name }

    // spectra-scenario: calendar-resolution / Every tool hands the id to its lookup / the id reaches the lookup of each tool
    func testEveryToolHandsItsIDToItsSource() async throws {
        let alone = [Asked(name: nil, source: nil, id: "A1B2-C3")]
        for row in Self.tools {
            let answer = try await run(row.tool, row.arguments.merging([Self.key(row.prefix, "id"): .string("A1B2-C3")]) { $1 })
            XCTAssertEqual(answer.asked, alone, "\(row.tool): \(answer.reply)")
            XCTAssertEqual(answer.selected, ["A1B2-C3"], row.tool)
        }
        let batch = try await run("create_reminders_batch", ["reminders": .array([.object(["title": .string("t"), "calendar_id": .string("A1B2-C3")])])])
        XCTAssertEqual(batch.asked, alone, batch.reply)
        XCTAssertEqual(batch.selected, ["A1B2-C3"])
    }

    /// The name and the source go along, so the lookup compares them with the calendar the id selects.
    func testTheNameAndTheSourceReachTheSourceBesideTheID() async throws {
        for row in Self.tools {
            let answer = try await run(row.tool, row.arguments.merging([
                Self.key(row.prefix, "name"): .string("Work"), Self.key(row.prefix, "source"): .string("iCloud"), Self.key(row.prefix, "id"): .string("A1B2-C3")]) { $1 })
            XCTAssertEqual(answer.asked, [Asked(name: "Work", source: "iCloud", id: "A1B2-C3")], "\(row.tool): \(answer.reply)")
        }
    }

    // spectra-scenario: calendar-resolution / A wrong id never widens a call / ids that are refused
    func testAnIDThatSelectsNothingDoesNotWidenADeletion() async throws {
        for row in Self.tools where ["cleanup_completed_reminders", "delete_events_batch"].contains(row.tool) {
            // With a name beside it too: a wrong id is not left out in favour of the name.
            for beside in [[:], ["calendar_name": .string("Work")]] as [[String: Value]] {
                let number = try await run(row.tool, row.arguments.merging(beside) { $1 }.merging(["calendar_id": .int(5)]) { $1 })
                XCTAssertTrue(number.isError, number.reply)
                XCTAssertTrue(number.reply.contains("calendar_id must be a string"), number.reply)
                XCTAssertEqual(number.asked, [], row.tool)
            }
            for (id, shown) in [("", "(empty calendar_id)"), ("NOPE", "NOPE")] {
                let unknown = try await run(row.tool, row.arguments.merging(["calendar_id": .string(id)]) { $1 })
                XCTAssertEqual(unknown.asked, [Asked(name: nil, source: nil, id: id)], "\(row.tool): the lookup is given the id, not nothing")
                XCTAssertEqual(unknown.selected, [], row.tool)
                XCTAssertTrue(unknown.isError, unknown.reply)
                XCTAssertTrue(unknown.reply.contains("Calendar not found: \(shown)"), unknown.reply)
            }
        }
        // JSON null counts as not given: the cleanup refuses it, and the batch deletion has then no calendar unless it is named.
        let cleanup = try await run("cleanup_completed_reminders", ["calendar_id": .null])
        XCTAssertTrue(cleanup.isError)
        XCTAssertEqual(cleanup.asked, [])
        let range: [String: Value] = ["after_date": .string("2027-04-10"), "before_date": .string("2027-04-11"), "calendar_id": .null]
        let unnamed = try await run("delete_events_batch", range)
        XCTAssertTrue(unnamed.isError)
        XCTAssertEqual(unnamed.asked, [])
        let named = try await run("delete_events_batch", range.merging(["calendar_name": .string("Work")]) { $1 })
        XCTAssertEqual(named.asked, [Asked(name: "Work", source: nil, id: nil)])
    }

    // spectra-scenario: calendar-resolution / The arguments that select a calendar are checked / arguments that are refused
    func testArgumentsOfAnotherTypeAndMissingOnesAreRefused() async throws {
        // Another type, in the call and in a row, whatever stands beside it.
        for row in Self.tools {
            for name in ["name", "source", "id"] {
                var arguments = row.arguments.merging([Self.key(row.prefix, "name"): .string("Work"), Self.key(row.prefix, "id"): .string("A1B2-C3")]) { $1 }
                arguments[Self.key(row.prefix, name)] = .int(5)
                let answer = try await run(row.tool, arguments)
                XCTAssertTrue(answer.reply.contains("\(Self.key(row.prefix, name)) must be a string"), "\(row.tool): \(answer.reply)")
                XCTAssertEqual(answer.asked, [], row.tool)
            }
        }
        // In a batch only the row with the wrong argument fails, and the one after it is written.
        let wrong: [(key: String, row: [String: Value])] = [
            ("calendar_name", ["calendar_name": .int(5), "calendar_id": .string("A1B2-C3")]),
            ("calendar_source", ["calendar_name": .string("Work"), "calendar_source": .int(5), "calendar_id": .string("A1B2-C3")]),
            ("calendar_id", ["calendar_name": .string("Work"), "calendar_id": .int(5)])
        ]
        for (key, row) in wrong {
            let batch = try await rows([row, ["calendar_id": .string("A1B2-C3")]])
            XCTAssertEqual(batch.success, [false, true], key)
            XCTAssertEqual(batch.errors[0], "Row 0: \(key) must be a string.")
            XCTAssertEqual(batch.asked, [Asked(name: nil, source: nil, id: "A1B2-C3")], key)
        }
        let null = try await rows([["calendar_name": .string("Work"), "calendar_id": .null]])
        XCTAssertEqual(null.asked, [Asked(name: "Work", source: nil, id: nil)])
        // JSON null: refused by the reminder reads and the cleanup, not given for the others.
        for row in Self.tools {
            let answer = try await run(row.tool, row.arguments.merging([Self.key(row.prefix, "name"): .string("Work"), Self.key(row.prefix, "id"): .null]) { $1 })
            let refuses = ["list_reminders", "search_reminders", "list_reminder_tags", "cleanup_completed_reminders"].contains(row.tool)
            XCTAssertEqual(answer.asked, refuses ? [] : [Asked(name: "Work", source: nil, id: nil)], "\(row.tool): \(answer.reply)")
            if refuses {
                XCTAssertTrue(answer.isError, row.tool)
                XCTAssertTrue(answer.reply.contains("calendar_id must be a string"), "\(row.tool): \(answer.reply)")
            }
        }
        let ids = try await run("cleanup_completed_reminders", ["reminder_ids": .array([.string("r")]), "calendar_id": .int(5)])
        XCTAssertTrue(ids.reply.contains("calendar_id must be a string"), ids.reply)
        // Neither the name nor the id.
        for (tool, arguments) in [("copy_event", ["event_id": .string("e")]), ("move_events_batch", ["event_ids": .array([.string("e")])])] as [(String, [String: Value])] {
            let answer = try await run(tool, arguments)
            XCTAssertTrue(answer.reply.contains("target_calendar or target_calendar_id is required"), answer.reply)
            XCTAssertEqual(answer.asked, [])
        }
        let create = try await run("create_reminder", ["title": .string("t")])
        XCTAssertTrue(create.isError)
        XCTAssertTrue(create.reply.contains("calendar_name is required for creating reminders (or calendar_id)"), create.reply)
        XCTAssertEqual(create.asked, [])
        let batch = try await rows([[:], ["calendar_id": .string("A1B2-C3")]])
        XCTAssertEqual(batch.success, [false, true])
        XCTAssertTrue(batch.errors[0]?.contains("calendar_name is required for creating reminders (or calendar_id)") ?? false, "\(batch.errors)")
        XCTAssertEqual(batch.asked, [Asked(name: nil, source: nil, id: "A1B2-C3")])
        let delete = try await run("delete_events_batch", ["after_date": .string("2027-04-10"), "before_date": .string("2027-04-11")])
        XCTAssertTrue(delete.isError)
        XCTAssertTrue(delete.reply.contains("Either event_ids or calendar_name or calendar_id"), delete.reply)
        XCTAssertEqual(delete.asked, [])
        let manager = SourceScan.collapsingWhitespace(try SourcePins.source("EventKit/EventKitManager.swift"))
        for type in ["events", "reminders"] {
            XCTAssertEqual(SourcePins.ranges(of: "try CalendarLookup.requireNameOrID(name: calendarName, id: calendarID, creating: \"\(type)\")", in: manager).count, 1, type)
        }
    }

    // spectra-scenario: calendar-resolution / The refusal names the arguments of the tool / the remedy follows the tool
    func testTheRefusalOfTwoCalendarsNamesTheToolsArguments() async throws {
        for row in Self.tools {
            let answer = try await run(row.tool, row.arguments.merging([Self.key(row.prefix, "name"): .string("Work")]) { $1 })
            XCTAssertTrue(answer.reply.contains("2 calendars match and \(Self.key(row.prefix, "name")) and \(Self.key(row.prefix, "source")) cannot tell them apart"), "\(row.tool): \(answer.reply)")
            XCTAssertTrue(answer.reply.contains("Pass \(Self.key(row.prefix, "id")) to choose one"), "\(row.tool): \(answer.reply)")
            XCTAssertEqual(answer.selected, [], row.tool)
        }
        let day: [String: Value] = ["start_date": .string("2027-04-10"), "end_date": .string("2027-04-11")]
        let time: [String: Value] = ["start_time": .string("2027-04-10T09:00:00"), "end_time": .string("2027-04-10T10:00:00")]
        for (tool, arguments) in [("create_event", time.merging(["title": .string("t")]) { $1 }), ("update_event", ["event_id": .string("e")]), ("list_events", day),
                                  ("list_events_quick", ["range": .string("today")]), ("search_events", ["keyword": .string("x")]), ("check_conflicts", time),
                                  ("create_events_batch", ["events": .array([.object(time.merging(["title": .string("t"), "calendar_name": .string("Work")]) { $1 })])])] as [(String, [String: Value])] {
            let answer = try await run(tool, tool == "create_events_batch" ? arguments : arguments.merging(["calendar_name": .string("Work")]) { $1 })
            XCTAssertTrue(answer.reply.contains("2 calendars match and calendar_name and calendar_source cannot tell them apart"), "\(tool): \(answer.reply)")
            XCTAssertTrue(answer.reply.contains("Pass calendar_id to choose one"), "\(tool): \(answer.reply)")
        }
        let batch = try await run("create_reminders_batch", ["reminders": .array([.object(["title": .string("t"), "calendar_name": .string("Work")])])])
        XCTAssertTrue(batch.reply.contains("2 calendars match and calendar_name and calendar_source cannot tell them apart"), batch.reply)
        XCTAssertTrue(batch.reply.contains("Pass calendar_id to choose one"), batch.reply)
    }

    // spectra-scenario: calendar-resolution / A calendar named by its id alone / the answer and the calendar
    /// The answer of a deletion by date range repeats the name and the id the call gave.
    func testTheBatchDeletionAnswersWithTheCalendarTheCallNamed() async throws {
        let empty = EmptyRange()
        for (name, id) in [("Work", nil), (nil, "A1"), ("Work", "A1")] as [(String?, String?)] {
            for dryRun in [true, false] {
                var arguments: [String: Value] = ["after_date": .string("2027-04-10"), "before_date": .string("2027-04-11"), "dry_run": .bool(dryRun)]
                if let name { arguments["calendar_name"] = .string(name) }
                if let id { arguments["calendar_id"] = .string(id) }
                let raw = try await TestServer.make(eventBatchDeletionSource: empty).executeToolCall(name: "delete_events_batch", arguments: arguments)
                let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any], raw)
                XCTAssertEqual(fields["calendar"] as? String, name, raw)
                XCTAssertEqual(fields["calendar_id"] as? String, id, raw)
                XCTAssertEqual(fields.keys.contains("calendar"), name != nil, raw)
                XCTAssertEqual(fields.keys.contains("calendar_id"), id != nil, raw)
            }
        }
    }

    private struct EmptyRange: EventBatchDeletionSource {
        func listEventsForDeletion(startDate: Date, endDate: Date, calendarName: String?, calendarSource: String?, calendarID: String?) async throws -> [BatchDeletionListedEvent] { [] }
        func deleteEventsBatch(items: [(identifier: String, occurrenceDate: Date?)], span: EKSpan, slots: [Date?]?) async throws -> BatchDeleteResult {
            BatchDeleteResult(successCount: 0, failedCount: 0, failures: [])
        }
        func deleteEventSeriesBatch(identifiers: [String]) async throws -> BatchDeleteResult { BatchDeleteResult(successCount: 0, failedCount: 0, failures: []) }
        func previewEventDeletion(identifier: String, span: EKSpan, spanAll: Bool, namedInTheCall: Set<String>, goneInTheCall: Set<String>,
                                  forecast: BatchDeletionForecastContext?) async throws -> BatchDeletionPreviewRow { .refused("not used") }
    }

    /// A source alone is refused as before; beside an id it is compared, not refused.
    func testASourceAloneIsStillRefusedByTheReminderReads() async throws {
        for tool in ["list_reminders", "list_reminder_tags", "cleanup_completed_reminders"] {
            let alone = try await run(tool, ["calendar_source": .string("iCloud")])
            XCTAssertTrue(alone.isError)
            XCTAssertEqual(alone.asked, [], tool)
            let beside = try await run(tool, ["calendar_source": .string("iCloud"), "calendar_id": .string("A1")])
            XCTAssertEqual(beside.asked, [Asked(name: nil, source: "iCloud", id: "A1")], tool)
        }
    }

    // spectra-scenario: calendar-resolution / A target named by its id alone / the answer and the target
    func testTheAnswerRepeatsTheTargetTheCallGave() async throws {
        for (name, id) in [("Work", nil), (nil, "A1B2-C3"), ("Work", "A1B2-C3"), (nil, nil)] as [(String?, String?)] {
            var target: [String: Value] = [:]
            if let name { target["target_calendar"] = .string(name) }
            if let id { target["target_calendar_id"] = .string(id) }
            let server = try await TestServer.make(eventCopySource: Copies())
            for (tool, event) in [("move_events_batch", ["event_ids": .array([.string("e")])]), ("copy_event", ["event_id": .string("e")])] as [(String, [String: Value])] {
                let result = await server.handleToolCallForTesting(name: tool, arguments: target.merging(event) { $1 })
                guard case .text(let reply, _, _) = try XCTUnwrap(result.content.first) else { return XCTFail("text expected") }
                guard name != nil || id != nil else {
                    XCTAssertTrue(reply.contains("target_calendar or target_calendar_id is required"), reply)
                    continue
                }
                let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any], reply)
                XCTAssertEqual(fields["target_calendar"] as? String, name)
                XCTAssertEqual(fields["target_calendar_id"] as? String, id)
                XCTAssertEqual(fields.keys.contains("target_calendar"), name != nil, reply)
                XCTAssertEqual(fields.keys.contains("target_calendar_id"), id != nil, reply)
                XCTAssertFalse(result.isError ?? false, reply)
                if tool == "move_events_batch" { XCTAssertEqual(fields["succeeded"] as? Int, 1, reply) }
            }
        }
    }

    private struct Copies: EventCopySource {
        func copyEventValue(identifier: String, toCalendarName: String?, toCalendarSource: String?, toCalendarID: String?, deleteOriginal: Bool) async throws -> EventCopyValue {
            EventCopyValue(eventIdentifier: "new", title: "t")
        }
        func moveEventValue(identifier: String, occurrenceDate: Date?, span: EventMovePolicy.Span, toCalendarName: String?, toCalendarSource: String?,
                            toCalendarID: String?) async throws -> EventMoveValue { EventMoveValue(result: EventMoveResult(method: .inPlace, eventIdentifier: identifier, notCarriedOver: []), title: "t") }
        func eventTimeZone(identifier: String) async throws -> TimeZone? { nil }
    }

    /// The schemas declare the id, and require no name any more.
    func testTheSchemasTakeTheIDInPlaceOfTheName() throws {
        let tools = CheICalMCPServer.defineTools()
        for row in Self.tools {
            let schema = try XCTUnwrap(tools.first { $0.name == row.tool }?.inputSchema.objectValue, row.tool)
            XCTAssertEqual(schema["properties"]?.objectValue?[Self.key(row.prefix, "id")]?.objectValue?["type"]?.stringValue, "string", row.tool)
            let required = schema["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
            XCTAssertFalse(required.contains(Self.key(row.prefix, "name")), row.tool)
        }
        let batch = try XCTUnwrap(tools.first { $0.name == "create_reminders_batch" }?.inputSchema.objectValue)
        let item = batch["properties"]?.objectValue?["reminders"]?.objectValue?["items"]?.objectValue
        XCTAssertNotNil(item?["properties"]?.objectValue?["calendar_id"])
        XCTAssertEqual(item?["required"]?.arrayValue?.compactMap(\.stringValue), ["title"])
        XCTAssertFalse(tools.contains { "\($0)".contains("takes no calendar_id") })
        // Where a calendar is required, the text of each argument says it, as the schema has no condition.
        func text(_ properties: Value?, _ key: String) -> String { properties?.objectValue?[key]?.objectValue?["description"]?.stringValue ?? "" }
        let create = tools.first { $0.name == "create_reminder" }?.inputSchema.objectValue?["properties"]
        for properties in [create, item?["properties"]] {
            XCTAssertTrue(text(properties, "calendar_name").contains("required unless calendar_id is given"))
            XCTAssertTrue(text(properties, "calendar_id").contains("required unless calendar_name is given"))
        }
        let range = tools.first { $0.name == "delete_events_batch" }?.inputSchema.objectValue?["properties"]
        XCTAssertTrue(text(range, "calendar_name").contains("required in this mode unless calendar_id is given"))
        XCTAssertTrue(text(range, "calendar_id").contains("required in this mode unless calendar_name is given"))
        for tool in ["copy_event", "move_events_batch"] {
            let properties = tools.first { $0.name == tool }?.inputSchema.objectValue?["properties"]
            XCTAssertTrue(text(properties, "target_calendar").contains("required unless target_calendar_id is given"), tool)
            XCTAssertTrue(text(properties, "target_calendar_id").contains("required unless target_calendar is given"), tool)
        }
    }

    /// The manager cannot run without a store: each lookup gets the id, and a target is refused in the target's words.
    func testTheManagerHandsTheIDToItsLookups() throws {
        func count(_ needle: String, in file: String) throws -> Int {
            SourcePins.ranges(of: needle, in: SourceScan.collapsingWhitespace(SourceScan.strippingComments(try SourcePins.source(file)))).count
        }
        let manager = "EventKit/EventKitManager.swift"
        XCTAssertEqual(try count("findCalendars(name: calendarName, source: calendarSource, id: calendarID, entityType: .reminder)", in: manager), 2)
        XCTAssertEqual(try count("findCalendar(name: calendarName, source: calendarSource, id: calendarID, entityType: .reminder)", in: manager), 2)
        XCTAssertEqual(try count("if calendarName != nil || calendarID != nil { calendars = try findCalendars(", in: manager), 5, "three event reads and two reminder reads")
        XCTAssertEqual(try count("findCalendar(name: name, source: source, id: id, arguments: .target, entityType: .event)", in: manager), 1)
        XCTAssertEqual(try count("writableTargetCalendar(name: toCalendarName, source: toCalendarSource, id: toCalendarID)", in: manager), 2)
        XCTAssertEqual(try count("calendarName: calendarName, calendarSource: calendarSource, calendarID: calendarID", in: "EventBatchDeletionSource.swift"), 1)
        XCTAssertEqual(try count("toCalendarName: toCalendarName, toCalendarSource: toCalendarSource, toCalendarID: toCalendarID", in: "EventCopySource.swift"), 3)
        XCTAssertEqual(try count("calendarSource: request.calendarSource, calendarID: request.calendarID", in: "ReminderWriteSource.swift"), 2)
    }
}
