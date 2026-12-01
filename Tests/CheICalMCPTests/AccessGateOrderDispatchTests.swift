import EventKit
import Foundation
import MCP
import XCTest
@testable import CheICalMCP

/// #602: on the argument cases and entry points driven here, each tool, undo arm and redo arm checks
/// Calendar or Reminders access before it uses the EventKit store. In production a store call made
/// before the gate runs without access (it reads nothing, or a stale view) and can answer "not found"
/// or an empty result instead of access denied.
///
/// A `forTesting` manager whose probe withholds access stands behind every source. The #600 guard
/// (`LiveStoreGuard`) is on, so any use of the manager's store before the gate stops the test process
/// with the call stack: a regression here ends the run rather than failing one assertion. Each manager
/// is marked stale first, as a long-lived production manager is after a write; without that, a
/// `refreshIfNeeded()` placed before the gate returns without touching the store and is not seen (the
/// class PR #603 fixed in `undoSeriesUpdate`).
///
/// - Every tool runs with both entities refused (denied, write-only, not determined), and again with
///   only its own entity refused, so a gate of the wrong entity, or a missing second gate on an entry
///   that reads both (`list_calendars` with no type, `update_calendar`, `delete_calendar`), lets the
///   store be reached and stops the run.
/// - Every undo record kind (`recordKind`, a switch the compiler checks) has fixtures, driven through
///   undo, undo with `keep_later_edits`, undo with `restore_available`, redo, and the server's `undo`
///   and `redo` tools.
/// - The delete-undo arms run on `RestoreCalendarOnlyStore`: its `restoreCalendar` is the manager's own,
///   as production's `EventKitSeriesExceptionsStore.restoreCalendar` is, and every other member stops the
///   process. Building production's store only takes the reference (its `init` calls no EventKit API),
///   but the guard checks the `eventStore` accessor, so it cannot be built here.
/// - `delete_reminder`'s handler reaches `EventKitManager.shared`, which no test may use, so its order is
///   pinned from the source: the handler's only manager use is the call, and the call opens with the gate.
///
/// Not exercised: `EventKitSeriesExceptionsStore` itself (production's delete-undo store), an item's own
/// `refresh()` (the guard does not intercept it; such an item comes only from an earlier store read),
/// the state a long-lived manager carries between calls (the series-listing memo, a write lease held
/// across calls), argument cases not listed here, and branches after the gate.
final class AccessGateOrderDispatchTests: XCTestCase {
    private final class Probe: AuthorizationStatusSource {
        let calendar: EKAuthorizationStatus
        let reminders: EKAuthorizationStatus
        init(calendar: EKAuthorizationStatus, reminders: EKAuthorizationStatus) {
            self.calendar = calendar
            self.reminders = reminders
        }
        func authorizationStatus(for entity: EKEntityType) -> EKAuthorizationStatus { entity == .reminder ? reminders : calendar }
        func requestFullAccess(for: EKEntityType, isolation: isolated (any Actor)?) async throws -> Bool { false }
    }

    /// The three statuses without full access: the gate refuses each before any store use.
    private static let statuses: [EKAuthorizationStatus] = [.denied, .writeOnly, .notDetermined]

    private var keptStores: [RestoreCalendarOnlyStore] = []

    private func manager(calendar: EKAuthorizationStatus, reminders: EKAuthorizationStatus,
                         history: CalendarUndoManager) async -> EventKitManager {
        let store = RestoreCalendarOnlyStore()
        let manager = EventKitManager.forTesting(probe: Probe(calendar: calendar, reminders: reminders),
                                                 seriesExceptionsStore: store, undoHistory: history)
        store.manager = manager
        keptStores.append(store)
        await manager.markNeedsRefresh()
        return manager
    }

    private func manager(_ status: EKAuthorizationStatus, history: CalendarUndoManager = CalendarUndoManager()) async -> EventKitManager {
        await manager(calendar: status, reminders: status, history: history)
    }

    private func server(calendar: EKAuthorizationStatus, reminders: EKAuthorizationStatus,
                        history: CalendarUndoManager = CalendarUndoManager()) async throws -> CheICalMCPServer {
        let m = await manager(calendar: calendar, reminders: reminders, history: history)
        return try await TestServer.make(reminderCleanupSource: m, reminderReadSource: m, eventCopySource: m, eventWriteSource: m,
                                         eventDeletionSource: m, calendarDeletionSource: m, calendarWriteSource: m,
                                         eventBatchDeletionSource: m, duplicateSearchSource: m, eventRangeReadSource: m,
                                         calendarListSource: m, reminderWriteSource: m, undoManager: history,
                                         reminderCompletionSource: m, undoExecutionSource: m)
    }

    private func server(_ status: EKAuthorizationStatus, history: CalendarUndoManager = CalendarUndoManager()) async throws -> CheICalMCPServer {
        try await server(calendar: status, reminders: status, history: history)
    }

    private func text(_ result: CallTool.Result) -> String {
        guard case let .text(text, _, _)? = result.content.first else { return "" }
        return text
    }

    /// What the gate answers for a status without full access (`AuthorizationGate.ensureAccess`).
    private func isAccessRefusal(_ text: String) -> Bool {
        text.contains("access denied") || text.contains("write-only")
    }

    // MARK: - Tools

    /// The access a tool call checks: one entity, or both (an entry that reads calendars and lists).
    private enum Entity { case calendar, reminders, both }

    private let start: Value = "2030-01-07T10:00:00+08:00"
    private let end: Value = "2030-01-07T11:00:00+08:00"
    private let id: Value = "X1"

    /// Every tool that reads or writes the store, some with the argument cases that take another path to it.
    private var toolCalls: [(name: String, arguments: [String: Value], entity: Entity)] {
        [
            ("list_calendars", [:], .both),
            ("list_calendars", ["type": "event"], .calendar),
            ("list_calendars", ["type": "reminder"], .reminders),
            ("create_calendar", ["title": "Probe", "type": "event"], .calendar),
            ("create_calendar", ["title": "Probe", "type": "reminder"], .reminders),
            ("update_calendar", ["id": id, "title": "x"], .both),
            ("update_calendar", ["id": id, "color": "#FF0000"], .both),
            ("delete_calendar", ["id": id], .both),
            ("delete_calendar", ["id": id, "require_empty": true], .both),
            ("list_events", ["start_date": start, "end_date": end], .calendar),
            ("create_event", ["title": "t", "start_time": start, "end_time": end], .calendar),
            ("create_event", ["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe"], .calendar),
            ("create_event", ["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe",
                              "recurrence": .object(["frequency": "weekly", "occurrence_count": 3,
                                                     "excluded_occurrence_dates": .array(["2030-01-14"])])], .calendar),
            ("update_event", ["event_id": id, "title": "x"], .calendar),
            ("update_event", ["event_id": id, "title": "x", "span": "all"], .calendar),
            ("update_event", ["event_id": id, "title": "x", "occurrence_date": "2030-01-07", "span": "this"], .calendar),
            ("update_event", ["event_id": id, "title": "x", "occurrence_date": "2030-01-07", "span": "future"], .calendar),
            ("update_event", ["event_id": id, "calendar_name": "Probe"], .calendar),
            ("update_event", ["event_id": id, "start_time": start, "end_time": end, "span": "all"], .calendar),
            ("update_event", ["event_id": id, "recurrence": .object(["frequency": "weekly", "end_date": "2030-03-01"])], .calendar),
            ("delete_event", ["event_id": id], .calendar),
            ("delete_event", ["event_id": id, "span": "all"], .calendar),
            ("delete_event", ["event_id": id, "occurrence_date": "2030-01-07", "span": "this"], .calendar),
            ("list_reminders", [:], .reminders),
            ("list_reminders", ["calendar_name": "Probe", "filter": "all"], .reminders),
            ("create_reminder", ["title": "t"], .reminders),
            ("create_reminder", ["title": "t", "calendar_name": "Probe", "due_date": start], .reminders),
            ("update_reminder", ["reminder_id": id, "title": "x"], .reminders),
            ("update_reminder", ["reminder_id": id, "notes": "n"], .reminders),
            ("update_reminder", ["reminder_id": id, "tags": .array(["a"])], .reminders),
            ("update_reminder", ["reminder_id": id, "clear_tags": true], .reminders),
            ("update_reminder", ["reminder_id": id, "due_date": start, "calendar_name": "Probe"], .reminders),
            ("complete_reminder", ["reminder_id": id], .reminders),
            ("search_reminders", ["keyword": "x"], .reminders),
            ("search_events", ["keyword": "x"], .calendar),
            ("list_events_quick", ["range": "today"], .calendar),
            ("create_events_batch", ["events": .array([.object(["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe"])])], .calendar),
            ("check_conflicts", ["start_time": start, "end_time": end], .calendar),
            ("check_conflicts", ["start_time": start, "end_time": end, "calendar_name": "Probe"], .calendar),
            ("copy_event", ["event_id": id, "target_calendar": "Probe"], .calendar),
            ("copy_event", ["event_id": id, "target_calendar": "Probe", "delete_original": true], .calendar),
            ("move_events_batch", ["event_ids": .array([id]), "target_calendar": "Probe"], .calendar),
            ("move_events_batch", ["event_ids": .array([id]), "target_calendar": "Probe", "span": "this",
                                   "occurrence_dates": .array(["2030-01-07"])], .calendar),
            ("delete_events_batch", ["event_ids": .array([id])], .calendar),
            ("delete_events_batch", ["event_ids": .array([id]), "dry_run": false], .calendar),
            ("delete_events_batch", ["event_ids": .array([id]), "span": "all"], .calendar),
            ("delete_events_batch", ["event_ids": .array([id]), "span": "all", "dry_run": false], .calendar),
            ("delete_events_batch", ["event_ids": .array([id]), "span": "future", "dry_run": false], .calendar),
            ("delete_events_batch", ["calendar_name": "Probe", "after_date": start, "before_date": end], .calendar),
            ("delete_events_batch", ["calendar_name": "Probe", "after_date": start, "before_date": end, "dry_run": false], .calendar),
            ("delete_events_batch", ["calendar_name": "Probe", "after_date": start, "before_date": end, "span": "all"], .calendar),
            ("find_duplicate_events", ["start_date": start, "end_date": end, "calendar_names": .array(["Probe"])], .calendar),
            ("create_reminders_batch", ["reminders": .array([.object(["title": "t"])])], .reminders),
            ("delete_reminders_batch", ["reminder_ids": .array([id])], .reminders),
            ("list_reminder_tags", [:], .reminders),
            ("cleanup_completed_reminders", [:], .reminders),
            ("cleanup_completed_reminders", ["dry_run": false], .reminders),
        ]
    }

    /// The tools covered elsewhere in this file, or that touch no store.
    private static let toolsNotCalledHere: Set<String> = ["delete_reminder", "undo", "redo", "undo_history"]

    func testEveryDeclaredToolHasACaseHere() {
        let declared = Set(CheICalMCPServer.defineTools().map(\.name))
        let called = Set(toolCalls.map(\.name))
        XCTAssertEqual(declared.subtracting(called).subtracting(Self.toolsNotCalledHere), [],
                       "a new tool needs a case in toolCalls, or a reason in toolsNotCalledHere")
        XCTAssertEqual(called.subtracting(declared), [], "a case names a tool that is not declared")
    }

    func testEveryToolChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for call in toolCalls {
                let answer = text(try await server(status).handleToolCallForTesting(name: call.name, arguments: call.arguments))
                XCTAssertTrue(isAccessRefusal(answer), "\(call.name) \(call.arguments.keys.sorted()) under \(status.rawValue): \(answer.prefix(200))")
            }
        }
    }

    /// With only one entity refused, a call must still stop at that entity's gate: a gate of the other
    /// entity, or a missing second gate, lets it reach the store (the probe grants the other entity).
    func testEveryToolChecksTheGateOfTheEntityItReads() async throws {
        for call in toolCalls {
            var directions: [(calendar: EKAuthorizationStatus, reminders: EKAuthorizationStatus, refused: String)] = []
            if call.entity != .reminders { directions.append((.denied, .fullAccess, "Calendar access denied")) }
            if call.entity != .calendar { directions.append((.fullAccess, .denied, "Reminders access denied")) }
            for direction in directions {
                let server = try await server(calendar: direction.calendar, reminders: direction.reminders)
                let answer = text(await server.handleToolCallForTesting(name: call.name, arguments: call.arguments))
                XCTAssertTrue(answer.contains(direction.refused),
                              "\(call.name) \(call.arguments.keys.sorted()), expected \(direction.refused): \(answer.prefix(200))")
            }
        }
    }

    // MARK: - Undo and redo

    private enum Outcome {
        case access
        case refusal(String)
        case redoWritesNothing
    }

    /// Every case of `UndoOperation`, by name. The switch has no default, so a new case does not
    /// compile until it is named here, and `testEveryRecordKindHasAFixture` then asks for a fixture.
    private static func recordKind(_ operation: UndoOperation) -> String {
        switch operation {
        case .createEvent: return "createEvent"
        case .deleteEvent: return "deleteEvent"
        case .deleteOccurrence: return "deleteOccurrence"
        case .deleteFollowingOccurrences: return "deleteFollowingOccurrences"
        case .updateEvent: return "updateEvent"
        case .updateRecurringEvent: return "updateRecurringEvent"
        case .updateSeries: return "updateSeries"
        case .createReminder: return "createReminder"
        case .deleteReminder: return "deleteReminder"
        case .updateReminder: return "updateReminder"
        case .completeReminder: return "completeReminder"
        case .completeRecurringReminder: return "completeRecurringReminder"
        case .moveEvent: return "moveEvent"
        case .moveByCopy: return "moveByCopy"
        case .calendarOperation: return "calendarOperation"
        case .batch: return "batch"
        }
    }

    private static let allRecordKinds: Set<String> = [
        "createEvent", "deleteEvent", "deleteOccurrence", "deleteFollowingOccurrences", "updateEvent", "updateRecurringEvent",
        "updateSeries", "createReminder", "deleteReminder", "updateReminder", "completeReminder", "completeRecurringReminder",
        "moveEvent", "moveByCopy", "calendarOperation", "batch",
    ]

    /// Fixtures for every record kind, with what undo answers and what redo answers. The batches are
    /// the shapes the tools record: `delete_events_batch` by events (whole events, or with span this or
    /// future an occurrence and the following occurrences), `delete_reminders_batch`, and one batch of
    /// creates and one of a completion. `move_events_batch` records one move per row, not a batch.
    private var records: [(name: String, operation: UndoOperation, undo: Outcome, redo: Outcome)] {
        let event = UndoSnapshotFixtures.event(title: "E")
        let series = UndoSnapshotFixtures.event(title: "S", weeklyOccurrences: 3)
        let reminder = UndoSnapshotFixtures.reminder(title: "R")
        let completion = ReminderCompletionSnapshot(id: "r", title: "R", calendarID: "c", sourceID: "s", isCompleted: false,
                                                    hasRecurrence: true, due: nil, rules: [], completionDate: nil)
        let complete = UndoOperation.completeReminder(id: "r", wasCompleted: false, requestedCompleted: true, completionDate: nil,
                                                      title: "R", redoCompletionDate: nil, wasRecurring: false)
        let followingRefusal = "Cannot undo the delete of the recurring event"
        return [
            ("create event", .createEvent(id: "e", title: "E", created: event), .access, .redoWritesNothing),
            ("create series", .createEvent(id: "e", title: "S", created: series), .access, .redoWritesNothing),
            ("delete event", .deleteEvent(id: "e", snapshot: event), .access, .redoWritesNothing),
            ("delete series", .deleteEvent(id: "e", snapshot: series), .access, .redoWritesNothing),
            ("delete occurrence", .deleteOccurrence(snapshot: event, notCarriedOver: []), .access, .redoWritesNothing),
            ("delete following", .deleteFollowingOccurrences(title: "S"), .refusal(followingRefusal), .redoWritesNothing),
            ("update event", .updateEvent(id: "e", oldSnapshot: event, saved: UndoSnapshotFixtures.event(title: "E2")), .access, .redoWritesNothing),
            ("update recurring", .updateRecurringEvent(id: "e/RID=1", title: "S", kind: .occurrence),
             .refusal("Cannot undo the update of the recurring event"), .redoWritesNothing),
            ("update series", UndoSnapshotFixtures.seriesUpdate(), .access, .redoWritesNothing),
            ("move event", .moveEvent(id: "e", fromCalendarIdentifier: "a", toCalendarIdentifier: "b", title: "E", isSeries: false), .access, .redoWritesNothing),
            ("move series", .moveEvent(id: "e", fromCalendarIdentifier: "a", toCalendarIdentifier: "b", title: "S", isSeries: true), .access, .redoWritesNothing),
            ("move by copy", .moveByCopy(original: event, isSplit: false, notCarriedOver: [], copyID: "c", copy: event), .access, .redoWritesNothing),
            ("split move by copy", .moveByCopy(original: event, isSplit: true, notCarriedOver: [], copyID: "c", copy: event), .access, .redoWritesNothing),
            ("create reminder", .createReminder(id: "r", title: "R", created: reminder), .access, .redoWritesNothing),
            ("delete reminder", .deleteReminder(id: "r", snapshot: reminder), .access, .redoWritesNothing),
            ("update reminder", .updateReminder(id: "r", oldSnapshot: reminder, saved: UndoSnapshotFixtures.reminder(title: "R2")), .access, .redoWritesNothing),
            ("complete reminder", complete, .access, .access),
            ("complete recurring", .completeRecurringReminder(before: completion, requestedCompleted: true, redoCompletionDate: nil), .access, .access),
            ("calendar operation", .calendarOperation(kind: .created, title: "C"), .refusal("Cannot undo the creation of a calendar"), .redoWritesNothing),
            ("batch: event and reminder deletes", .batch([.deleteEvent(id: "e", snapshot: event), .deleteReminder(id: "r", snapshot: reminder)]), .access, .redoWritesNothing),
            ("batch: delete_events_batch by events", .batch([.deleteEvent(id: "e", snapshot: event), .deleteEvent(id: "f", snapshot: series)]), .access, .redoWritesNothing),
            ("batch: delete_events_batch span this", .batch([.deleteOccurrence(snapshot: event, notCarriedOver: []), .deleteOccurrence(snapshot: series, notCarriedOver: [])]), .access, .redoWritesNothing),
            ("batch: delete_events_batch span future", .batch([.deleteOccurrence(snapshot: event, notCarriedOver: []), .deleteFollowingOccurrences(title: "S")]),
             .refusal("Cannot undo this batch: it deleted an occurrence"), .redoWritesNothing),
            ("batch: delete_reminders_batch", UndoOperation.reminderBatchDelete([(id: "r", snapshot: reminder), (id: "q", snapshot: reminder)])!, .access, .redoWritesNothing),
            ("batch: creates", .batch([.createEvent(id: "e", title: "E", created: event), .createReminder(id: "r", title: "R", created: reminder)]), .access, .redoWritesNothing),
            ("batch: completion", .batch([complete]), .access, .access),
        ]
    }

    func testEveryRecordKindHasAFixture() {
        let kinds = Set(records.map { Self.recordKind($0.operation) })
        XCTAssertEqual(kinds, Self.allRecordKinds, "a record kind without a fixture, or a name missing from allRecordKinds")
    }

    private func check(_ outcome: Outcome, _ label: String, _ run: () async throws -> String) async {
        do {
            let answer = try await run()
            guard case .redoWritesNothing = outcome else { return XCTFail("\(label) answered without an error: \(answer.prefix(200))") }
            XCTAssertTrue(answer.hasPrefix("Cannot redo"), "\(label): \(answer.prefix(200))")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            switch outcome {
            case .access:
                guard let gate = error as? EventKitError else { return XCTFail("\(label) threw \(error)") }
                switch gate {
                case .accessDenied, .insufficientAccess: break
                default: XCTFail("\(label) threw \(gate), not the access gate's error")
                }
            case .refusal(let words):
                XCTAssertTrue(message.contains(words), "\(label): \(message.prefix(200))")
            case .redoWritesNothing:
                XCTFail("\(label) threw on redo: \(message.prefix(200))")
            }
        }
    }

    func testEveryUndoArmChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for record in records {
                let label = "undo \(record.name) under \(status.rawValue)"
                let m1 = await manager(status)
                await check(record.undo, label) { try await m1.executeUndo(record.operation) }
                let m2 = await manager(status)
                await check(record.undo, label + " (keep_later_edits)") { try await m2.executeUndoKeepingLaterEdits(record.operation) }
                let m3 = await manager(status)
                await check(record.undo, label + " (restore_available)") { try await m3.executeUndo(record.operation, restoreAvailable: true) }
            }
        }
    }

    func testEveryRedoArmChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for record in records {
                let m = await manager(status)
                await check(record.redo, "redo \(record.name) under \(status.rawValue)") { try await m.executeRedo(record.operation) }
            }
        }
    }

    func testTheUndoToolChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for record in records {
                let history = CalendarUndoManager()
                await history.record(record.operation)
                let answer = text(try await server(status, history: history).handleToolCallForTesting(name: "undo", arguments: [:]))
                let label = "undo tool, \(record.name) under \(status.rawValue)"
                switch record.undo {
                case .access: XCTAssertTrue(isAccessRefusal(answer), "\(label): \(answer.prefix(200))")
                case .refusal(let words): XCTAssertTrue(answer.contains(words), "\(label): \(answer.prefix(200))")
                case .redoWritesNothing: XCTFail("no undo record answers like a redo")
                }
            }
        }
    }

    /// The record is put on the redo stack as a finished undo leaves it, then the server's `redo` runs.
    func testTheRedoToolChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for record in records {
                let history = CalendarUndoManager()
                await history.record(record.operation)
                let begun = try await history.beginUndo()
                await history.finishHistoryOperation(try XCTUnwrap(begun))
                let redoCount = await history.historySnapshot().redoCount
                XCTAssertEqual(redoCount, 1)
                let answer = text(try await server(status, history: history).handleToolCallForTesting(name: "redo", arguments: [:]))
                let label = "redo tool, \(record.name) under \(status.rawValue)"
                switch record.redo {
                case .access: XCTAssertTrue(isAccessRefusal(answer), "\(label): \(answer.prefix(200))")
                case .redoWritesNothing: XCTAssertTrue(answer.contains("Cannot redo"), "\(label): \(answer.prefix(200))")
                case .refusal: XCTFail("no redo answer is an undo refusal")
                }
            }
        }
    }

    /// `delete_reminder` reaches `EventKitManager.shared`, which no test may use, so its order is read
    /// from the source: the handler uses the manager once, for the call, and the call opens with the gate.
    func testDeleteReminderChecksAccessFirst() throws {
        let handler = try XCTUnwrap(SourcePins.body(of: "private func handleDeleteReminder(arguments: [String: Value]) async throws -> String",
                                                    in: try SourcePins.source("Server.swift")))
        XCTAssertEqual(SourcePins.ranges(of: "eventKitManager", in: handler).count, 1, "the handler's only manager use")
        XCTAssertEqual(SourcePins.ranges(of: "try await eventKitManager.deleteReminder(identifier: reminderId)", in: handler).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"\bundoManager\b|\beventStore\b|EKEventStore"#, in: handler).count, 0)
        let body = try XCTUnwrap(SourcePins.body(of: "func deleteReminder(identifier: String) async throws",
                                                 in: try SourcePins.source("EventKit/EventKitManager.swift")))
        let afterBrace = body[body.index(after: try XCTUnwrap(body.firstIndex(of: "{")))...]
        XCTAssertTrue(afterBrace.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("try await ensureReminderAccess()"),
                      String(afterBrace.prefix(120)))
    }
}

/// #602: a series-exceptions store for the delete-undo arms whose `restoreCalendar` is the manager's
/// own (production's `EventKitSeriesExceptionsStore.restoreCalendar` is that closure). Any other member
/// is a store use the arm makes before its calendar read, and stops the test process.
final class RestoreCalendarOnlyStore: SeriesExceptionsStoreSource {
    typealias Event = EKEvent
    typealias Calendar = EKCalendar
    weak var manager: EventKitManager?

    private func used(_ member: String) -> Never {
        preconditionFailure("#602: the delete-undo arm used the store (\(member)) before its calendar read")
    }

    func restoreCalendar(for snapshot: EventSnapshot, kind: EventRestoreKind) async throws -> EKCalendar {
        guard let manager else { used("restoreCalendar without a manager") }
        return try await manager.restoreCalendar(for: snapshot, kind: kind)
    }

    func identifiers(of event: EKEvent) -> UndoPostState.OccurrenceIDs { used("identifiers") }
    func hasCalendar(_ event: EKEvent) -> Bool { used("hasCalendar") }
    func seriesEnd(of series: EKEvent) -> SeriesExceptionsPlanner.SeriesEnd { used("seriesEnd") }
    func startDate(of event: EKEvent) -> Date { used("startDate") }
    func slot(of occurrence: EKEvent) -> Date { used("slot") }
    func observed(_ occurrence: EKEvent) -> SeriesExceptionsPlanner.ObservedOccurrence { used("observed") }
    func events(in range: DateInterval, inCalendarOf event: EKEvent) -> [EKEvent] { used("events") }
    func makeEvent() -> EKEvent { used("makeEvent") }
    func calendarNow(for snapshot: EventSnapshot, kind: EventRestoreKind) throws -> EKCalendar { used("calendarNow") }
    func apply(_ snapshot: EventSnapshot, to event: EKEvent, calendar: EKCalendar) { used("apply") }
    func save(_ event: EKEvent) throws { used("save") }
    func remove(_ event: EKEvent, span: EKSpan) throws { used("remove") }
    func isStored(_ event: EKEvent) throws -> Bool { used("isStored") }
    func markNeedsRefresh() { used("markNeedsRefresh") }
    func slotHolders(at slot: Date, length: TimeInterval, in calendar: EKCalendar) -> [OccurrenceSlotGuard.SeriesHolder] { used("slotHolders") }
    func noteRecreation(of recorded: UndoPostState.OccurrenceIDs, as recreated: UndoPostState.OccurrenceIDs) { used("noteRecreation") }
    func recreations(of recorded: UndoPostState.OccurrenceIDs) -> [UndoPostState.OccurrenceIDs] { used("recreations") }
}
