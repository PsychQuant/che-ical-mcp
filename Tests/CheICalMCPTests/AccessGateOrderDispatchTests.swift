import EventKit
import Foundation
import MCP
import XCTest
@testable import CheICalMCP

/// #602: every tool, and every undo and redo arm, checks Calendar or Reminders access before it uses
/// the EventKit store. In production a store call made before the gate runs without access (it reads
/// nothing, or a stale view) and can answer "not found" or an empty result instead of access denied.
///
/// One `forTesting` manager whose probe never grants access stands behind every source. The #600
/// guard (`LiveStoreGuard`) is on, so any use of the manager's store before the gate stops the test
/// process with the call stack: a regression here ends the run rather than failing one assertion.
/// Each manager is marked stale first, as a long-lived production manager is after a write; without
/// that, a `refreshIfNeeded()` placed before the gate returns without touching the store and is not
/// seen (the class PR #603 fixed in `undoSeriesUpdate`).
///
/// The delete-undo arms run on `RestoreCalendarOnlyStore`: its `restoreCalendar` is the manager's own,
/// as production's `EventKitSeriesExceptionsStore.restoreCalendar` is, and every other member stops the
/// process. Building production's store only takes the reference (its `init` calls no EventKit API),
/// but the guard checks the `eventStore` accessor, so it cannot be built here.
///
/// Not driven: `delete_reminder`, whose handler reaches `EventKitManager.shared` (pinned from the
/// source below), and redo through the server's `redo` tool (its arms are driven on the manager).
final class AccessGateOrderDispatchTests: XCTestCase {
    private final class Probe: AuthorizationStatusSource {
        let status: EKAuthorizationStatus
        init(_ status: EKAuthorizationStatus) { self.status = status }
        func authorizationStatus(for: EKEntityType) -> EKAuthorizationStatus { status }
        func requestFullAccess(for: EKEntityType, isolation: isolated (any Actor)?) async throws -> Bool { false }
    }

    /// The three statuses without full access: the gate refuses each before any store use.
    private static let statuses: [EKAuthorizationStatus] = [.denied, .writeOnly, .notDetermined]

    private var keptStores: [RestoreCalendarOnlyStore] = []

    private func manager(_ status: EKAuthorizationStatus, history: CalendarUndoManager) async -> EventKitManager {
        let store = RestoreCalendarOnlyStore()
        let manager = EventKitManager.forTesting(probe: Probe(status), seriesExceptionsStore: store, undoHistory: history)
        store.manager = manager
        keptStores.append(store)
        await manager.markNeedsRefresh()
        return manager
    }

    private func server(_ status: EKAuthorizationStatus, history: CalendarUndoManager = CalendarUndoManager()) async throws -> CheICalMCPServer {
        let m = await manager(status, history: history)
        return try await TestServer.make(reminderCleanupSource: m, reminderReadSource: m, eventCopySource: m, eventWriteSource: m,
                                         eventDeletionSource: m, calendarDeletionSource: m, calendarWriteSource: m,
                                         eventBatchDeletionSource: m, duplicateSearchSource: m, eventRangeReadSource: m,
                                         calendarListSource: m, reminderWriteSource: m, undoManager: history,
                                         reminderCompletionSource: m, undoExecutionSource: m)
    }

    private func text(_ result: CallTool.Result) -> String {
        guard case let .text(text, _, _)? = result.content.first else { return "" }
        return text
    }

    /// What the gate answers for a status without full access (`AuthorizationGate.ensureAccess`).
    private func isAccessRefusal(_ text: String) -> Bool {
        text.contains("access denied") || text.contains("write-only")
    }

    private let start: Value = "2030-01-07T10:00:00+08:00"
    private let end: Value = "2030-01-07T11:00:00+08:00"
    private let id: Value = "X1"

    /// Every tool that reads or writes the store, some with the variants that take another path to it.
    private var toolCalls: [(String, [String: Value])] {
        [
            ("list_calendars", [:]),
            ("list_calendars", ["type": "reminder"]),
            ("create_calendar", ["title": "Probe", "type": "event"]),
            ("create_calendar", ["title": "Probe", "type": "reminder"]),
            ("update_calendar", ["id": id, "title": "x"]),
            ("update_calendar", ["id": id, "color": "#FF0000"]),
            ("delete_calendar", ["id": id]),
            ("delete_calendar", ["id": id, "require_empty": true]),
            ("list_events", ["start_date": start, "end_date": end]),
            ("create_event", ["title": "t", "start_time": start, "end_time": end]),
            ("create_event", ["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe"]),
            ("create_event", ["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe",
                              "recurrence": .object(["frequency": "weekly", "occurrence_count": 3,
                                                     "excluded_occurrence_dates": .array(["2030-01-14"])])]),
            ("update_event", ["event_id": id, "title": "x"]),
            ("update_event", ["event_id": id, "title": "x", "span": "all"]),
            ("update_event", ["event_id": id, "title": "x", "occurrence_date": "2030-01-07", "span": "future"]),
            ("update_event", ["event_id": id, "calendar_name": "Probe"]),
            ("update_event", ["event_id": id, "start_time": start, "end_time": end, "span": "all"]),
            ("delete_event", ["event_id": id]),
            ("delete_event", ["event_id": id, "span": "all"]),
            ("delete_event", ["event_id": id, "occurrence_date": "2030-01-07", "span": "this"]),
            ("list_reminders", [:]),
            ("list_reminders", ["calendar_name": "Probe", "filter": "all"]),
            ("create_reminder", ["title": "t"]),
            ("create_reminder", ["title": "t", "calendar_name": "Probe", "due_date": start]),
            ("update_reminder", ["reminder_id": id, "title": "x"]),
            ("update_reminder", ["reminder_id": id, "due_date": start, "calendar_name": "Probe"]),
            ("complete_reminder", ["reminder_id": id]),
            ("search_reminders", ["keyword": "x"]),
            ("search_events", ["keyword": "x"]),
            ("list_events_quick", ["range": "today"]),
            ("create_events_batch", ["events": .array([.object(["title": "t", "start_time": start, "end_time": end, "calendar_name": "Probe"])])]),
            ("check_conflicts", ["start_time": start, "end_time": end]),
            ("check_conflicts", ["start_time": start, "end_time": end, "calendar_name": "Probe"]),
            ("copy_event", ["event_id": id, "target_calendar": "Probe"]),
            ("copy_event", ["event_id": id, "target_calendar": "Probe", "delete_original": true]),
            ("move_events_batch", ["event_ids": .array([id]), "target_calendar": "Probe"]),
            ("move_events_batch", ["event_ids": .array([id]), "target_calendar": "Probe", "span": "this",
                                   "occurrence_dates": .array(["2030-01-07"])]),
            ("delete_events_batch", ["event_ids": .array([id])]),
            ("delete_events_batch", ["event_ids": .array([id]), "dry_run": false]),
            ("delete_events_batch", ["event_ids": .array([id]), "span": "future", "dry_run": false]),
            ("delete_events_batch", ["calendar_name": "Probe", "after_date": start, "before_date": end]),
            ("delete_events_batch", ["calendar_name": "Probe", "after_date": start, "before_date": end, "dry_run": false]),
            ("find_duplicate_events", ["start_date": start, "end_date": end, "calendar_names": .array(["Probe"])]),
            ("create_reminders_batch", ["reminders": .array([.object(["title": "t"])])]),
            ("delete_reminders_batch", ["reminder_ids": .array([id])]),
            ("list_reminder_tags", [:]),
            ("cleanup_completed_reminders", [:]),
            ("cleanup_completed_reminders", ["dry_run": false]),
        ]
    }

    /// The tools covered elsewhere in this file, or that touch no store.
    private static let toolsNotCalledHere: Set<String> = ["delete_reminder", "undo", "redo", "undo_history"]

    func testEveryDeclaredToolHasACaseHere() {
        let declared = Set(CheICalMCPServer.defineTools().map(\.name))
        let called = Set(toolCalls.map(\.0))
        XCTAssertEqual(declared.subtracting(called).subtracting(Self.toolsNotCalledHere), [],
                       "a new tool needs a case in toolCalls, or a reason in toolsNotCalledHere")
        XCTAssertEqual(called.subtracting(declared), [], "a case names a tool that is not declared")
    }

    func testEveryToolChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for (name, arguments) in toolCalls {
                let result = try await server(status).handleToolCallForTesting(name: name, arguments: arguments)
                let answer = text(result)
                XCTAssertTrue(isAccessRefusal(answer), "\(name) \(arguments.keys.sorted()) under \(status.rawValue): \(answer.prefix(200))")
            }
        }
    }

    // MARK: - Undo and redo

    private enum Outcome {
        case access
        case refusal(String)
        case redoWritesNothing
    }

    /// Every record kind, with what undo answers (`undoOutcome`) and what redo answers (`redoOutcome`).
    private var records: [(name: String, operation: UndoOperation, undo: Outcome, redo: Outcome)] {
        let event = UndoSnapshotFixtures.event(title: "E")
        let series = UndoSnapshotFixtures.event(title: "S", weeklyOccurrences: 3)
        let reminder = UndoSnapshotFixtures.reminder(title: "R")
        let completion = ReminderCompletionSnapshot(id: "r", title: "R", calendarID: "c", sourceID: "s", isCompleted: false,
                                                    hasRecurrence: true, due: nil, rules: [], completionDate: nil)
        let complete = UndoOperation.completeReminder(id: "r", wasCompleted: false, requestedCompleted: true, completionDate: nil,
                                                      title: "R", redoCompletionDate: nil, wasRecurring: false)
        return [
            ("create event", .createEvent(id: "e", title: "E", created: event), .access, .redoWritesNothing),
            ("create series", .createEvent(id: "e", title: "S", created: series), .access, .redoWritesNothing),
            ("delete event", .deleteEvent(id: "e", snapshot: event), .access, .redoWritesNothing),
            ("delete series", .deleteEvent(id: "e", snapshot: series), .access, .redoWritesNothing),
            ("delete occurrence", .deleteOccurrence(snapshot: event, notCarriedOver: []), .access, .redoWritesNothing),
            ("delete following", .deleteFollowingOccurrences(title: "S"), .refusal("Cannot undo the delete of the recurring event"), .redoWritesNothing),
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
            ("batch: creates", .batch([.createEvent(id: "e", title: "E", created: event), .createReminder(id: "r", title: "R", created: reminder)]), .access, .redoWritesNothing),
            ("batch: completion", .batch([complete]), .access, .access),
        ]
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
                let m1 = await manager(status, history: CalendarUndoManager())
                await check(record.undo, label) { try await m1.executeUndo(record.operation) }
                let m2 = await manager(status, history: CalendarUndoManager())
                await check(record.undo, label + " (keep_later_edits)") { try await m2.executeUndoKeepingLaterEdits(record.operation) }
                let m3 = await manager(status, history: CalendarUndoManager())
                await check(record.undo, label + " (restore_available)") { try await m3.executeUndo(record.operation, restoreAvailable: true) }
            }
        }
    }

    func testEveryRedoArmChecksAccessBeforeItUsesTheStore() async throws {
        for status in Self.statuses {
            for record in records {
                let m = await manager(status, history: CalendarUndoManager())
                await check(record.redo, "redo \(record.name) under \(status.rawValue)") { try await m.executeRedo(record.operation) }
            }
        }
    }

    func testTheUndoToolChecksAccessBeforeItUsesTheStore() async throws {
        for record in records {
            let history = CalendarUndoManager()
            await history.record(record.operation)
            let answer = text(try await server(.denied, history: history).handleToolCallForTesting(name: "undo", arguments: [:]))
            switch record.undo {
            case .access: XCTAssertTrue(isAccessRefusal(answer), "undo tool, \(record.name): \(answer.prefix(200))")
            case .refusal(let words): XCTAssertTrue(answer.contains(words), "undo tool, \(record.name): \(answer.prefix(200))")
            case .redoWritesNothing: XCTFail("no undo record answers like a redo")
            }
        }
    }

    /// `delete_reminder` reaches `EventKitManager.shared`, which no test may use, so its order is read
    /// from the source: the Reminders gate is the first statement of `deleteReminder`.
    func testDeleteReminderChecksAccessFirst() throws {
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
