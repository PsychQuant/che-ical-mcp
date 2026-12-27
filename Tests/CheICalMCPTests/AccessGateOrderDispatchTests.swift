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
/// - Every undo record kind (`RecordKind`, mapped by a switch the compiler checks and a pin that each
///   case maps to the kind of its own name) has fixtures, driven through undo, undo with
///   `keep_later_edits`, undo with `restore_available`, redo, and the server's `undo` and `redo` tools,
///   with both entities refused, and again with only the fixture's own entity refused when it reads one
///   entity. Every `RecurringUpdateKind` and `CalendarOperationKind` has a fixture, as does
///   `completeReminder` with `wasRecurring` true, and every record kind is driven as a batch member (#609).
/// - The delete-undo arms run on `RestoreCalendarOnlyStore`: its `restoreCalendar` is the manager's own,
///   as production's `EventKitSeriesExceptionsStore.restoreCalendar` is, and every other member stops the
///   process. Building production's store only takes the reference (its `init` calls no EventKit API),
///   but the guard checks the `eventStore` accessor, so it cannot be built here.
/// - `delete_reminder`'s handler reaches `EventKitManager.shared`, which no test may use, so its order is
///   pinned from the source: the handler uses no injected source and the manager only for the call, and
///   the call opens with the gate.
///
/// Not exercised: `EventKitSeriesExceptionsStore` itself and the manager's dispatch to it when no test
/// store is given (pinned from the source instead, `testProductionDeleteUndoStoreDoesNothingBeforeTheCalendarRead`),
/// an item's own `refresh()` (the guard does not intercept it; such an item comes only from an earlier
/// store read), the state a long-lived manager carries between calls (the series-listing memo, a write
/// lease held across calls), argument cases not listed here, and branches after the gate. Associated
/// values other than the kinds named above are driven on the values the fixtures hold only (for example
/// `completeReminder` only with `wasCompleted` false and `requestedCompleted` true, `moveEvent` and
/// `moveByCopy` with the flags listed, batches of one or two members). The two synthetic undo batches that
/// hold both an event and a reminder (the deletes and the creates; no tool records either) run only with
/// both entities refused (with one granted, a correct run would use that entity's store and stop at the
/// guard). Through the server's
/// `redo` tool, only the completion fixtures (the records whose redo writes) reach `executeRedo`; the
/// others are answered by the history without it.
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

    /// Every case of `UndoOperation`. `recordKind` switches over them with no default, so a new case does
    /// not compile until it is mapped here. `testEveryRecordKindMapsToItsOwnName` (#609) reads that switch
    /// and fails unless every arm maps a case to the kind of the same name, so a new case needs a new kind;
    /// `testEveryRecordKindHasAFixture` then asks for a fixture of every `RecordKind` (`allCases`).
    private enum RecordKind: String, CaseIterable {
        case createEvent, deleteEvent, deleteOccurrence, deleteFollowingOccurrences, updateEvent, updateRecurringEvent
        case updateSeries, createReminder, deleteReminder, updateReminder, completeReminder, completeRecurringReminder
        case moveEvent, moveByCopy, calendarOperation, batch
    }

    /// #609: every `RecurringUpdateKind`, mapped by the same-name switch below (checked like `recordKind`);
    /// each has an undo fixture.
    private enum RecurringKind: String, CaseIterable {
        case occurrence, future, rulesAdded, rulesRemoved, series
    }

    private static func recurringKind(_ kind: RecurringUpdateKind) -> RecurringKind {
        switch kind {
        case .occurrence: return .occurrence
        case .future: return .future
        case .rulesAdded: return .rulesAdded
        case .rulesRemoved: return .rulesRemoved
        case .series: return .series
        }
    }

    /// #609: every `CalendarOperationKind`, mapped and checked the same way; each has an undo fixture.
    private enum CalendarKind: String, CaseIterable {
        case created, updated, deleted
    }

    private static func calendarKind(_ kind: CalendarOperationKind) -> CalendarKind {
        switch kind {
        case .created: return .created
        case .updated: return .updated
        case .deleted: return .deleted
        }
    }

    private static func recordKind(_ operation: UndoOperation) -> RecordKind {
        switch operation {
        case .createEvent: return .createEvent
        case .deleteEvent: return .deleteEvent
        case .deleteOccurrence: return .deleteOccurrence
        case .deleteFollowingOccurrences: return .deleteFollowingOccurrences
        case .updateEvent: return .updateEvent
        case .updateRecurringEvent: return .updateRecurringEvent
        case .updateSeries: return .updateSeries
        case .createReminder: return .createReminder
        case .deleteReminder: return .deleteReminder
        case .updateReminder: return .updateReminder
        case .completeReminder: return .completeReminder
        case .completeRecurringReminder: return .completeRecurringReminder
        case .moveEvent: return .moveEvent
        case .moveByCopy: return .moveByCopy
        case .calendarOperation: return .calendarOperation
        case .batch: return .batch
        }
    }

    /// Fixtures for every record kind, with what undo answers and what redo answers. Only delete batches
    /// are recorded by tools: `delete_events_batch` (`deleteEventsBatch` and `deleteEventSeriesBatch`, events
    /// only: whole events, or with span this or future an occurrence and the following occurrences), and
    /// `delete_reminders_batch` and `cleanup_completed_reminders` (`reminderBatchDelete`, reminders only).
    /// `move_events_batch` records one move per row, not a batch. The other batches here are synthetic
    /// shapes no tool records: the batch of an event delete and a reminder delete, the batch of creates, the
    /// completion batches, and one batch for each remaining member kind (#609), so every `RecordKind` is
    /// driven as a batch member as well.
    private typealias Record = (name: String, operation: UndoOperation, undo: Outcome, redo: Outcome)

    private var records: [Record] {
        let event = UndoSnapshotFixtures.event(title: "E")
        let series = UndoSnapshotFixtures.event(title: "S", weeklyOccurrences: 3)
        let reminder = UndoSnapshotFixtures.reminder(title: "R")
        let completion = ReminderCompletionSnapshot(id: "r", title: "R", calendarID: "c", sourceID: "s", isCompleted: false,
                                                    hasRecurrence: true, due: nil, rules: [], completionDate: nil)
        let complete = UndoOperation.completeReminder(id: "r", wasCompleted: false, requestedCompleted: true, completionDate: nil,
                                                      title: "R", redoCompletionDate: nil, wasRecurring: false)
        let completeWasRecurring = UndoOperation.completeReminder(id: "r", wasCompleted: false, requestedCompleted: true, completionDate: nil,
                                                                  title: "R", redoCompletionDate: nil, wasRecurring: true)
        let followingRefusal = "Cannot undo the delete of the recurring event"
        let listed: [Record] = [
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
            // #609: the associated values not driven above, and a batch of every other member kind (synthetic).
            ("complete reminder (was recurring)", completeWasRecurring, .access, .access),
            ("batch: update event", .batch([.updateEvent(id: "e", oldSnapshot: event, saved: UndoSnapshotFixtures.event(title: "E2"))]), .access, .redoWritesNothing),
            ("batch: update recurring", .batch([.updateRecurringEvent(id: "e/RID=1", title: "S", kind: .occurrence)]),
             .refusal("Cannot undo the update of the recurring event"), .redoWritesNothing),
            ("batch: update series", .batch([UndoSnapshotFixtures.seriesUpdate()]), .access, .redoWritesNothing),
            ("batch: update reminder", .batch([.updateReminder(id: "r", oldSnapshot: reminder, saved: UndoSnapshotFixtures.reminder(title: "R2"))]), .access, .redoWritesNothing),
            ("batch: complete recurring", .batch([.completeRecurringReminder(before: completion, requestedCompleted: true, redoCompletionDate: nil)]), .access, .access),
            ("batch: move event", .batch([.moveEvent(id: "e", fromCalendarIdentifier: "a", toCalendarIdentifier: "b", title: "E", isSeries: false)]), .access, .redoWritesNothing),
            ("batch: move by copy", .batch([.moveByCopy(original: event, isSplit: true, notCarriedOver: [], copyID: "c", copy: event)]), .access, .redoWritesNothing),
            ("batch: calendar operation", .batch([.calendarOperation(kind: .deleted, title: "C")]), .refusal("Cannot undo the deletion of a calendar"), .redoWritesNothing),
            ("batch: nested batch", .batch([.batch([.deleteEvent(id: "e", snapshot: event)])]), .access, .redoWritesNothing),
        ]
        // #613: the kinds generated below are listed by hand, not taken from `allCases`, so a case added to
        // a mirror enum without a fixture leaves `testEveryRecurringUpdateAndCalendarOperationKindHasAFixture` red.
        let generatedRecurring: [RecurringKind] = [.future, .rulesAdded, .rulesRemoved, .series]
        let generatedCalendar: [CalendarKind] = [.updated, .deleted]
        let recurring = generatedRecurring.map { kind -> Record in
            ("update recurring (\(kind.rawValue))", .updateRecurringEvent(id: "e", title: "S", kind: RecurringUpdateKind(rawValue: kind.rawValue)!),
             .refusal("Cannot undo the update of the recurring event"), .redoWritesNothing)
        }
        let calendarOperations = generatedCalendar.map { kind -> Record in
            let operation = CalendarOperationKind(rawValue: kind.rawValue)!
            return ("calendar operation (\(kind.rawValue))", .calendarOperation(kind: operation, title: "C"),
                    .refusal("Cannot undo the \(operation.noun) of a calendar"), .redoWritesNothing)
        }
        return listed + recurring + calendarOperations
    }

    /// The access a record's undo and redo check: one entity, or nil for a batch of both (whose run with
    /// only one entity refused would legitimately use the store of the other) and for the kinds whose
    /// undo refuses before any lookup.
    private static func entity(of operation: UndoOperation) -> Entity? {
        switch recordKind(operation) {
        case .createEvent, .deleteEvent, .deleteOccurrence, .updateEvent, .updateSeries, .moveEvent, .moveByCopy: return .calendar
        case .createReminder, .deleteReminder, .updateReminder, .completeReminder, .completeRecurringReminder: return .reminders
        case .deleteFollowingOccurrences, .updateRecurringEvent, .calendarOperation: return nil
        case .batch:
            guard case .batch(let members) = operation else { return nil }
            let entities = Set(members.map { entity(of: $0) })
            guard entities.count == 1, let only = entities.first else { return nil }
            return only
        }
    }

    private func refusedOnly(_ entity: Entity) -> (calendar: EKAuthorizationStatus, reminders: EKAuthorizationStatus, type: String) {
        entity == .reminders ? (.fullAccess, .denied, "Reminders") : (.denied, .fullAccess, "Calendar")
    }

    private func checkDenied(_ type: String, _ label: String, _ run: () async throws -> String) async {
        do {
            let answer = try await run()
            XCTFail("\(label) answered without an error: \(answer.prefix(200))")
        } catch EventKitError.accessDenied(type: let denied, isSSH: _, isNonInteractive: _, deniedByStatus: _) {
            XCTAssertEqual(denied, type, label)
        } catch {
            XCTFail("\(label) threw \(error), not \(type) access denied")
        }
    }

    /// With only a record's own entity refused (the other granted), each undo and redo entry stops at
    /// that entity's gate, through the manager and through the server's tools.
    func testEveryUndoAndRedoArmChecksTheGateOfItsOwnEntity() async throws {
        for record in records {
            guard let entity = Self.entity(of: record.operation) else { continue }
            let probe = refusedOnly(entity)
            let label = "\(record.name), only \(probe.type) refused"
            if case .access = record.undo {
                let m1 = await manager(calendar: probe.calendar, reminders: probe.reminders, history: CalendarUndoManager())
                await checkDenied(probe.type, "undo \(label)") { try await m1.executeUndo(record.operation) }
                let m2 = await manager(calendar: probe.calendar, reminders: probe.reminders, history: CalendarUndoManager())
                await checkDenied(probe.type, "undo \(label) (keep_later_edits)") { try await m2.executeUndoKeepingLaterEdits(record.operation) }
                let m3 = await manager(calendar: probe.calendar, reminders: probe.reminders, history: CalendarUndoManager())
                await checkDenied(probe.type, "undo \(label) (restore_available)") { try await m3.executeUndo(record.operation, restoreAvailable: true) }
                let history = CalendarUndoManager()
                await history.record(record.operation)
                let answer = text(try await server(calendar: probe.calendar, reminders: probe.reminders, history: history)
                    .handleToolCallForTesting(name: "undo", arguments: [:]))
                XCTAssertTrue(answer.contains("\(probe.type) access denied"), "undo tool, \(label): \(answer.prefix(200))")
            }
            if case .access = record.redo {
                let m = await manager(calendar: probe.calendar, reminders: probe.reminders, history: CalendarUndoManager())
                await checkDenied(probe.type, "redo \(label)") { try await m.executeRedo(record.operation) }
                let history = CalendarUndoManager()
                await history.record(record.operation)
                let begun = try await history.beginUndo()
                await history.finishHistoryOperation(try XCTUnwrap(begun))
                let answer = text(try await server(calendar: probe.calendar, reminders: probe.reminders, history: history)
                    .handleToolCallForTesting(name: "redo", arguments: [:]))
                XCTAssertTrue(answer.contains("\(probe.type) access denied"), "redo tool, \(label): \(answer.prefix(200))")
            }
        }
    }

    func testEveryRecordKindHasAFixture() {
        let kinds = Set(records.map { Self.recordKind($0.operation) })
        XCTAssertEqual(kinds, Set(RecordKind.allCases), "a record kind without a fixture")
    }

    /// #609: the three mirror switches map every case to the case of the same name, with no `default`.
    /// #613: the only lines read past are `}` and the `switch` line written exactly, so an arm on any
    /// other line is read.
    /// Read from this file: a new `UndoOperation` case mapped to an existing `RecordKind` would compile
    /// and find that kind's fixtures, leaving the new case without one. Each fixture's case name, read
    /// through `Mirror`, is also the name of the kind it is counted under.
    func testEveryRecordKindMapsToItsOwnName() throws {
        let own = try String(contentsOfFile: #filePath, encoding: .utf8)
        let switches: [(declaration: String, names: [String])] = [
            ("private static func recordKind(_ operation: UndoOperation) -> RecordKind {", RecordKind.allCases.map(\.rawValue)),
            ("private static func recurringKind(_ kind: RecurringUpdateKind) -> RecurringKind {", RecurringKind.allCases.map(\.rawValue)),
            ("private static func calendarKind(_ kind: CalendarOperationKind) -> CalendarKind {", CalendarKind.allCases.map(\.rawValue)),
        ]
        let arm = try NSRegularExpression(pattern: "^case \\.(\\w+): return \\.(\\w+)$")
        for (declaration, names) in switches {
            let start = try XCTUnwrap(own.range(of: declaration), declaration)
            let end = try XCTUnwrap(own.range(of: "\n    }\n", range: start.upperBound..<own.endIndex), declaration)
            var mapped: [String] = []
            for line in own[start.upperBound..<end.lowerBound].split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) })
            where !line.isEmpty && line != "}" && !["switch operation {", "switch kind {"].contains(line) {
                let range = NSRange(line.startIndex..., in: line)
                guard let match = arm.firstMatch(in: line, range: range),
                      let from = Range(match.range(at: 1), in: line), let to = Range(match.range(at: 2), in: line) else {
                    XCTFail("\(declaration): not a same-name arm: \(line)")
                    continue
                }
                XCTAssertEqual(line[from], line[to], "\(declaration): \(line)")
                mapped.append(String(line[from]))
            }
            XCTAssertEqual(mapped.sorted(), names.sorted(), declaration)
        }
        for record in records {
            XCTAssertEqual(Mirror(reflecting: record.operation).children.first?.label, Self.recordKind(record.operation).rawValue, record.name)
        }
    }

    /// #609: every `RecurringUpdateKind` and every `CalendarOperationKind` has a fixture of its own.
    /// #613: and `completeReminder` has one with `wasRecurring` false and one with it true.
    func testEveryRecurringUpdateAndCalendarOperationKindHasAFixture() {
        var recurring: Set<RecurringKind> = []
        var calendar: Set<CalendarKind> = []
        var wasRecurring: Set<Bool> = []
        for record in records {
            if case .updateRecurringEvent(_, _, let kind) = record.operation { recurring.insert(Self.recurringKind(kind)) }
            if case .calendarOperation(let kind, _) = record.operation { calendar.insert(Self.calendarKind(kind)) }
            if case .completeReminder(_, _, _, _, _, _, let flag) = record.operation { wasRecurring.insert(flag) }
        }
        XCTAssertEqual(recurring, Set(RecurringKind.allCases))
        XCTAssertEqual(calendar, Set(CalendarKind.allCases))
        XCTAssertEqual(wasRecurring, [false, true], "completeReminder fixtures by wasRecurring")
    }

    /// #613: two fixtures are batches whose members read both entities (the deletes and the creates), and
    /// the Not-covered texts count them as two.
    func testTheTextsCountTheTwoBatchesOfBothEntities() throws {
        let both = records.filter { record in
            guard case .batch(let members) = record.operation else { return false }
            return Set(members.compactMap { Self.entity(of: $0) }) == [.calendar, .reminders]
        }.map(\.name)
        XCTAssertEqual(both, ["batch: event and reminder deletes", "batch: creates"])
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        let spec = try String(contentsOf: root.appendingPathComponent("openspec/specs/test-store-isolation/spec.md"), encoding: .utf8)
        for (name, text) in [("CHANGELOG [Unreleased]", unreleased), ("test-store-isolation spec", spec)] {
            XCTAssertEqual(text.components(separatedBy: "the two synthetic undo batches holding both entities (the deletes and the creates;").count - 1, 1, name)
            XCTAssertNil(text.range(of: "the synthetic undo batch holding both entities"), name)
        }
    }

    /// #609: every record kind, a batch included, is driven as the member of a batch fixture.
    func testEveryRecordKindIsDrivenAsABatchMember() {
        var members: Set<RecordKind> = []
        for record in records {
            if case .batch(let inner) = record.operation { members.formUnion(inner.map(Self.recordKind)) }
        }
        XCTAssertEqual(members, Set(RecordKind.allCases), "a record kind with no batch fixture holding it")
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
        // None of the server's injected sources, no store, and no other manager (`EventKitManager.shared`,
        // #609) is used in the handler at all.
        let sources = ["reminderCleanupSource", "eventCopySource", "eventWriteSource", "eventDeletionSource", "calendarDeletionSource",
                       "calendarWriteSource", "eventBatchDeletionSource", "duplicateSearchSource", "eventRangeReadSource",
                       "calendarListSource", "reminderWriteSource", "reminderReadSource", "undoManager", "undoExecutionSource",
                       "reminderCompletionSource", "eventStore", "EKEventStore", "EventKitManager"]
        for name in sources {
            XCTAssertEqual(SourcePins.ranges(ofPattern: "\\b\(name)\\b", in: handler).count, 0, name)
        }
        let body = try XCTUnwrap(SourcePins.body(of: "func deleteReminder(identifier: String) async throws",
                                                 in: try SourcePins.source("EventKit/EventKitManager.swift")))
        let afterBrace = body[body.index(after: try XCTUnwrap(body.firstIndex(of: "{")))...]
        XCTAssertTrue(afterBrace.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("try await ensureReminderAccess()"),
                      String(afterBrace.prefix(120)))
    }

    /// The delete-undo arms above run on `RestoreCalendarOnlyStore`. Production's dispatch to its own
    /// store is pinned here: it builds `EventKitSeriesExceptionsStore` (whose `init` only stores the
    /// reference and the closures, and whose getter calls no store member) and passes it to the same
    /// generic arms, whose first statement is the gated calendar read. That read is the store's
    /// `restoreCalendar`, whose body only calls the closure `init` stored, which the getter builds as a
    /// call of the manager's own `restoreCalendar(for:kind:)` (#609); the arms here run that same
    /// method, so its gate is checked at run time.
    func testProductionDeleteUndoStoreDoesNothingBeforeTheCalendarRead() throws {
        let extensionSource = try SourcePins.source("EventKit/EventKitManager+SeriesExceptions.swift")
        let getter = try XCTUnwrap(SourcePins.body(of: "var seriesExceptionsStore: EventKitSeriesExceptionsStore", in: extensionSource))
        XCTAssertEqual(SourcePins.ranges(of: "EventKitSeriesExceptionsStore(eventStore: eventStore,", in: getter).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"\beventStore\s*\."#, in: getter).count, 0, "no store member in the getter")
        let eventArm = try XCTUnwrap(SourcePins.body(of: "func undoDeletedEvent(_ snapshot: EventSnapshot, removedID: String?", in: extensionSource))
        XCTAssertEqual(SourcePins.ranges(of: "undone = try await undoDeletedEvent(snapshot, kind: kind, on: seriesExceptionsStore)", in: eventArm).count, 1)
        let occurrenceArm = try XCTUnwrap(SourcePins.body(of: "func undoDeletedOccurrence(_ snapshot: EventSnapshot, notCarriedOver: [String],", in: extensionSource))
        XCTAssertEqual(SourcePins.ranges(of: "notCarriedOver: notCarriedOver, kind: kind, on: seriesExceptionsStore)", in: occurrenceArm).count, 1)
        for declaration in ["private func undoDeletedEvent<Store: SeriesExceptionsStoreSource>(",
                            "private func undoDeletedOccurrence<Store: SeriesExceptionsStoreSource>("] {
            let body = try XCTUnwrap(SourcePins.body(of: declaration, in: extensionSource), declaration)
            let afterBrace = body[body.index(after: try XCTUnwrap(body.firstIndex(of: "{")))...]
            XCTAssertTrue(afterBrace.trimmingCharacters(in: .whitespacesAndNewlines)
                .hasPrefix("let calendar = try await store.restoreCalendar(for: snapshot, kind: kind)"), declaration)
        }
        let storeSource = try SourcePins.source("EventKit/SeriesExceptionsStoreSource.swift")
        let initBody = try XCTUnwrap(SourcePins.body(of: "    init(eventStore: EKEventStore,", in: storeSource))
        let statements = initBody[initBody.index(after: try XCTUnwrap(initBody.firstIndex(of: "{")))...].dropLast()
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        XCTAssertFalse(statements.isEmpty)
        for statement in statements {
            XCTAssertNotNil(statement.range(of: #"^self\.\w+ = \w+$"#, options: .regularExpression), "init does only assignments: \(statement)")
        }
        // #609: the calendar read the arms open with reaches the manager's gated read with nothing before
        // it: the getter's closure, `init`'s assignment and the store's method only pass the call on.
        XCTAssertEqual(SourcePins.ranges(of: "restoreCalendar:", in: getter).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"restoreCalendar: \{ try await self\.restoreCalendar\(for: \$0, kind: \$1\) \},"#,
                                         in: getter).count, 1, "the getter's restoreCalendar closure")
        XCTAssertEqual(SourcePins.ranges(of: "self.readRestoreCalendar = restoreCalendar", in: initBody).count, 1)
        let method = try XCTUnwrap(SourcePins.body(of: "func restoreCalendar(for snapshot: EventSnapshot, kind: EventRestoreKind) async throws -> EKCalendar {",
                                                   in: storeSource))
        let methodBody = method[method.index(after: try XCTUnwrap(method.firstIndex(of: "{")))...].dropLast()
        XCTAssertEqual(methodBody.trimmingCharacters(in: .whitespacesAndNewlines), "try await readRestoreCalendar(snapshot, kind)")
    }
}

/// The calendar goes from the manager to the store it asked, and back to the manager.
private struct HandedCalendar: @unchecked Sendable { let calendar: EKCalendar }
private extension EventKitManager {
    func handedCalendar(for snapshot: EventSnapshot, kind: EventRestoreKind) async throws -> HandedCalendar {
        HandedCalendar(calendar: try await restoreCalendar(for: snapshot, kind: kind))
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

    nonisolated(nonsending) func restoreCalendar(for snapshot: EventSnapshot, kind: EventRestoreKind) async throws -> EKCalendar {
        guard let manager else { used("restoreCalendar without a manager") }
        return try await manager.handedCalendar(for: snapshot, kind: kind).calendar
    }

    func identifiers(of event: EKEvent) -> UndoPostState.OccurrenceIDs { used("identifiers") }
    func hasCalendar(_ event: EKEvent) -> Bool { used("hasCalendar") }
    func seriesEnd(of series: EKEvent) -> SeriesExceptionsPlanner.SeriesEnd { used("seriesEnd") }
    func anyRuleEndsByCount(of series: EKEvent) -> Bool { used("anyRuleEndsByCount") }
    var hostZone: TimeZone { used("hostZone") }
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
    func renamedAliases(of recorded: UndoPostState.OccurrenceIDs, in calendar: EKCalendar) -> [UndoPostState.OccurrenceIDs] { used("renamedAliases") }
    func eventIdentifiers(of recorded: UndoPostState.OccurrenceIDs) -> [String] { used("eventIdentifiers"); return [] }
    func otherCalendars(of identifiers: [String], than calendar: EKCalendar) -> [(calendar: EKCalendar, externalIdentifiers: Set<String>)] { used("otherCalendars"); return [] }
}
