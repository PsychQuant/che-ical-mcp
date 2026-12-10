import EventKit
import Foundation
import MCP
import XCTest
@testable import CheICalMCP

/// #560 (strategy W; refusals kept from the decision of 2026-12-07): the five refused shapes (the two premise refusals
/// added in verify r9, r8 row 20) through the `undo` tool, the undo history, its listing and the delete's advance note. The executor runs the production undo arm (`SeriesExceptionsUndo.undoDeleteEvent`) on an in-memory store, in
/// three host zones. Each refusal writes nothing, keeps the entry on top of the history, names its reason without a
/// calendar name or an identifier, ends with the repo's way on, and `discard_id` then removes the entry.
final class CollisionRefusalHandlerTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]
    private let seriesID = "SERIES-ID-560"
    private let calendarTitle = "Team Calendar 560"
    private let seriesUID = "SERIES-UID-560"

    private final class DeniedProbe: AuthorizationStatusSource {
        func authorizationStatus(for: EKEntityType) -> EKAuthorizationStatus { .denied }
        func requestFullAccess(for: EKEntityType, isolation: isolated (any Actor)?) async throws -> Bool { false }
    }

    /// The production arms on one in-memory store (verify r6 row 6): a single record through the manager's delete-undo
    /// arm (`undoBatchMember`, which reaches `undoDeletedEvent(_:removedID:)` with the record's identifier), a batch
    /// through the manager's own `undoBatch`, which checks the batch before reading a calendar or writing (row 1).
    private actor StoreExecutor: UndoExecutionSource {
        let store: FakeSeriesExceptionsStore
        let manager: EventKitManager
        init(zone: TimeZone, history: CalendarUndoManager) {
            store = FakeSeriesExceptionsStore()
            store.zone = zone
            manager = EventKitManager.forTesting(probe: DeniedProbe(), seriesExceptionsStore: store, undoHistory: history)
        }
        func setSlots(_ slots: [Date]) { store.seriesSlots = slots }
        func setMissing(_ calendars: Set<String>) { store.missingCalendars = calendars }
        func storeLog() -> [String] { store.log }
        func written() -> (events: Int, writes: [String]) {
            (store.events.count, store.log.filter { $0.hasPrefix("save") || $0.hasPrefix("remove") })
        }
        func executeUndo(_ operation: UndoOperation) async throws -> String {
            try await executeUndo(operation, restoreAvailable: false)
        }
        func executeUndo(_ operation: UndoOperation, restoreAvailable: Bool) async throws -> String {
            switch operation {
            case .batch(let ops): return try await manager.undoBatch(ops, restoreAvailable: restoreAvailable).message
            default: return try await manager.undoBatchMember(operation).text
            }
        }
        func executeRedo(_ operation: UndoOperation) async throws -> String { "" }
        /// The production batch runner over the manager's real delete-undo arm, with no pre-check: what the arm
        /// itself does inside a batch (verify r6 rows 6, 18).
        func runBatchThroughTheArm(_ members: [UndoOperation]) async throws {
            _ = try await UndoBatchExecution.run(members, verb: .undo, check: { _ in },
                                                 restore: { try await self.manager.undoBatchMember($0) },
                                                 describe: { EventKitErrorSanitizer.writeFailureLog(handler: "undo", identifier: "batch member", error: $0) })
        }
    }

    private func weekly(_ count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
    }

    private func edited(_ slot: Date, startingAt start: Date) -> DetachedOccurrence {
        DetachedOccurrence(slot: slot, snapshot: UndoSnapshotFixtures.event(title: "C edited", startDate: start))
    }

    /// The three shapes: the recorded exceptions, the recorded start, the rule's end, the recreated series' slots.
    private func shapes(in zone: TimeZone) -> [(CollisionYield.Refusal, SeriesExceptions, Date, EKRecurrenceEnd, [Date])] {
        let s = weekly(7, in: zone)
        let window = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[6].addingTimeInterval(86_400))
        // Every slot of the rule kept: C's own slot cannot be anywhere, so the record cannot be restored as it stands.
        let ambiguous = SeriesExceptions(window: window, keptSlots: Array(s[0..<6]),
                                         detached: [edited(s[0], startingAt: s[1].addingTimeInterval(1800))])
        // Read through a stand-in (the second; the first deleted on its own) with a rule ending by count.
        var count = SeriesExceptions(window: window, keptSlots: [s[1], s[3], s[4], s[5]], detached: [edited(s[1], startingAt: s[2])])
        count.readThroughStandIn = true
        count.anyRuleEndsByCount = true
        // Read through a stand-in, the colliding edit an hour before it, a rule ending by date.
        var before = SeriesExceptions(window: window, keptSlots: [s[1], s[2], s[3], s[4], s[5]], detached: [edited(s[1], startingAt: s[1].addingTimeInterval(-3600))])
        before.readThroughStandIn = true
        // Verify r8 row 20 (r9 row 4): the two premise refusals through the same tool, batch, history and forecast checks.
        // The colliding occurrence starts two days past the window's end (the window ends a day after the seventh slot),
        // the second slot unaccounted for (verify r10 row 7: the fixture now builds the two days its Example names).
        let outside = SeriesExceptions(window: window, keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited(s[0], startingAt: window.end.addingTimeInterval(2 * 86_400))])
        // Read through a stand-in (the second; the first deleted on its own), a rule ending by date, the colliding
        // occurrence starting an hour after the third slot, the only one unaccounted for.
        var offMissing = SeriesExceptions(window: window, keptSlots: [s[1], s[3], s[4], s[5]], detached: [edited(s[1], startingAt: s[2].addingTimeInterval(3600))])
        offMissing.readThroughStandIn = true
        return [(.noUnaccountedSlot, ambiguous, s[0], EKRecurrenceEnd(occurrenceCount: 6), Array(s[0..<6])),
                (.countRuleThroughStandIn, count, s[1], EKRecurrenceEnd(occurrenceCount: 5), Array(s[1..<6])),
                (.editBeforeStandIn, before, s[1], EKRecurrenceEnd(end: s[5].addingTimeInterval(3600)), Array(s[1..<6])),
                (.editedStartOutsideWindows, outside, s[0], EKRecurrenceEnd(occurrenceCount: 6), Array(s[0..<6])),
                (.standInEditOffMissingSlot, offMissing, s[1], EKRecurrenceEnd(end: s[5].addingTimeInterval(3600)), Array(s[1..<6]))]
    }

    private func message(_ result: CallTool.Result) throws -> String {
        guard case let .text(raw, _, _) = try XCTUnwrap(result.content.first) else { return "" }
        if result.isError == true { return raw.hasPrefix("Error: ") ? String(raw.dropFirst(7)) : raw }
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        return try XCTUnwrap(object["message"] as? String)
    }

    // spec-example: undo-history-discard / #560 a refused undo keeps its entry and discard_id removes it
    // spec-example: undo-history-discard / #560 no unaccounted slot is refused
    func testEachRefusedShapeWritesNothingKeepsTheEntryAndDiscardIdRemovesIt() async throws {
        for zone in zones {
            for (refusal, exceptions, start, end, slots) in shapes(in: zone) {
                let label = "\(zone.identifier), \(refusal)"
                // The record's identifier, series identity and calendar reach the production arm (verify r6 rows 6, 11).
                let snapshot = UndoSnapshotFixtures.event(title: "Standup", calendarTitle: calendarTitle, startDate: start,
                                                          recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end), timeZone: zone)
                    .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: seriesID, externalIdentifier: seriesUID))
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .refuse(refusal), label)
                // The delete's advance note says the same refusal (verify r8 row 20).
                let forecast = RulesAloneOnUndo.collisionForecast(of: snapshot, host: zone)
                XCTAssertEqual(forecast, RulesAloneOnUndo(edits: 0, collision: .refuse(refusal)), label)
                XCTAssertEqual(forecast.map(CheICalMCPServer.rulesAloneUndoNote),
                               "Undo of this series is refused, writing nothing and keeping its entry: " + CollisionYield.reason(refusal) + ".", label)
                for asBatch in [false, true] {
                    let label = "\(label)\(asBatch ? ", a batch member" : "")"
                    let history = CalendarUndoManager()
                    await history.record(.createEvent(id: "older", title: "Older", created: UndoSnapshotFixtures.event(title: "Older")))
                    let record = UndoOperation.deleteEvent(id: seriesID, snapshot: snapshot)
                    await history.record(asBatch ? .batch([.createEvent(id: "other", title: "Other", created: UndoSnapshotFixtures.event(title: "Other")), record]) : record)
                    let before = await history.historySnapshot()
                    let topID = try XCTUnwrap(before.entries.first?.id)
                    // undo_history lists the entry as one whose undo will be refused (verify r8 row 20).
                    XCTAssertEqual(before.entries.first?.description, asBatch
                        ? "Batch (2 operations; undo will be refused, writing nothing, because in one of its series " + CollisionYield.reason(refusal) + "; discard_id gives up every item of this entry)"
                        : "Deleted event: Standup (undo will be refused, writing nothing: " + CollisionYield.reason(refusal) + "; discard_id gives this entry up)", label)
                    let executor = StoreExecutor(zone: zone, history: history)
                    await executor.setSlots(slots)
                    let server = try await TestServer.make(undoManager: history, undoExecutionSource: executor)

                    let result = await server.handleToolCallForTesting(name: "undo", arguments: [:])
                    XCTAssertEqual(result.isError, true, label)
                    let answer = try message(result)
                    XCTAssertEqual(answer, asBatch ? CollisionYield.batchRefusal(refusal, title: "Standup", items: 2).message
                                                   : CollisionYield.refusal(refusal, title: "Standup").message, label)
                    XCTAssertTrue(answer.hasSuffix(" " + SeriesUpdateUndo.wayOn), label)
                    XCTAssertTrue(answer.contains(CollisionYield.reason(refusal)), label)
                    XCTAssertFalse(answer.contains(calendarTitle), label)
                    XCTAssertFalse(answer.contains(seriesID), label)
                    XCTAssertFalse(answer.contains(seriesUID), label)
                    XCTAssertFalse(answer.contains(snapshot.calendarIdentifier), label)
                    let written = await executor.written()
                    XCTAssertEqual(written.events, 0, label)
                    XCTAssertEqual(written.writes, [], label)
                    let after = await history.historySnapshot()
                    XCTAssertEqual(after.entries.first?.id, topID, "the entry stays on top, \(label)")
                    XCTAssertEqual(after.undoCount, before.undoCount, label)
                    XCTAssertEqual(after.redoCount, 0, label)

                    if asBatch {
                        // The real delete-undo arm under the production batch runner, without the pre-check: the arm
                        // refuses the member before it writes, so the batch writes nothing either.
                        let arm = StoreExecutor(zone: zone, history: CalendarUndoManager())
                        await arm.setSlots(slots)
                        do {
                            try await arm.runBatchThroughTheArm([.createEvent(id: "other", title: "Other", created: UndoSnapshotFixtures.event(title: "Other")), record])
                            XCTFail("the arm must refuse, \(label)")
                        } catch {
                            XCTAssertTrue(error.localizedDescription.contains(CollisionYield.reason(refusal)), "\(error), \(label)")
                        }
                        let armWritten = await arm.written()
                        XCTAssertEqual(armWritten.events, 0, label)
                        XCTAssertEqual(armWritten.writes, [], label)
                    }

                    _ = await server.handleToolCallForTesting(name: "undo", arguments: ["discard_id": .string(topID)])
                    let discarded = await history.historySnapshot()
                    XCTAssertEqual(discarded.undoCount, before.undoCount - 1, label)
                    XCTAssertEqual(discarded.entries.first?.description, "Created event: Older", label)
                }
            }
        }
    }

    /// Verify r6 row 1: the manager's own `undoBatch`, plain and with `restore_available`, on a mixed batch: a restorable
    /// one-off member and the refused member, whose calendar is missing. The collision refusal is the answer in both, before
    /// any calendar is read or anything written (the store logs no calendar read, no save, no remove), and the entry is
    /// kept: the handler leaves it on top. What this shows is the order: with the refusal moved below the split (mutant
    /// G5), the `restore_available` half answers the access gate of this manager's denied probe, which the destination
    /// read and the split meet first; it does not show what `restore_available` would have written past a real missing
    /// calendar, which needs a live store (the fake's missing calendar is read only by the delete-undo arm).
    // spec-example: undo-history-discard / #560 a refused member refuses the batch before any calendar read and restore_available
    func testAMixedBatchIsRefusedBeforeTheDestinationsAndRestoreAvailable() async throws {
        for zone in zones {
            let (refusal, exceptions, start, end, slots) = shapes(in: zone)[0]
            let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: start,
                                                      recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end), timeZone: zone)
                .withExceptions(exceptions)
            let oneOff = UndoSnapshotFixtures.event(title: "Lunch", startDate: start.addingTimeInterval(3600))
            for restoreAvailable in [false, true] {
                let label = "\(zone.identifier), restore_available \(restoreAvailable)"
                let history = CalendarUndoManager()
                await history.record(.batch([.deleteEvent(id: "lunch", snapshot: oneOff), .deleteEvent(id: seriesID, snapshot: snapshot)]))
                let before = await history.historySnapshot()
                let executor = StoreExecutor(zone: zone, history: history)
                await executor.setSlots(slots)
                await executor.setMissing([snapshot.calendarIdentifier])
                let server = try await TestServer.make(undoManager: history, undoExecutionSource: executor)
                let result = await server.handleToolCallForTesting(name: "undo", arguments: restoreAvailable ? ["restore_available": .bool(true)] : [:])
                XCTAssertEqual(result.isError, true, label)
                XCTAssertEqual(try message(result), CollisionYield.batchRefusal(refusal, title: "Standup", items: 2).message, label)
                let log = await executor.storeLog()
                XCTAssertEqual(log, [], "no calendar read, no write, \(label)")
                let after = await history.historySnapshot()
                XCTAssertEqual(after.entries.first?.id, before.entries.first?.id, label)
                XCTAssertEqual(after.undoCount, before.undoCount, label)
            }
        }
    }

    /// Verify r6 row 18: inside a batch, a member decided to be written back whose recreated series leaves no slot
    /// unaccounted for is deleted again after a member that ran before it was written. The batch answer is the partial undo (#282), and the failed
    /// item's error it carries is the #560 refusal verbatim, not a sanitized code; the entry is narrowed to that member.
    // spec-example: undo-history-discard / #560 a refusal after the write inside a batch
    func testInABatchTheNetAfterTheWriteNamesTheRefusalInThePartialAnswer() async throws {
        let zone = zones[0]
        let s = weekly(7, in: zone)
        let window = DateInterval(start: s[0].addingTimeInterval(-86_400), end: s[6].addingTimeInterval(86_400))
        let exceptions = SeriesExceptions(window: window, keptSlots: [s[0], s[2], s[3], s[4], s[5]], detached: [edited(s[0], startingAt: s[1])])
        let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: s[0],
                                                  recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6)), timeZone: zone)
            .withExceptions(exceptions)
        XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .writeBack)
        let series = UndoOperation.deleteEvent(id: seriesID, snapshot: snapshot)
        let lunch = UndoOperation.deleteEvent(id: "lunch", snapshot: UndoSnapshotFixtures.event(title: "Lunch", startDate: s[0].addingTimeInterval(7200)))
        let arm = StoreExecutor(zone: zone, history: CalendarUndoManager())
        await arm.setSlots([s[0], s[2], s[3], s[4], s[5]])
        do {
            try await arm.runBatchThroughTheArm([series, lunch])
            XCTFail("the series member must be refused after the write")
        } catch let partial as UndoBatchPartiallyUndoneError {
            XCTAssertEqual(partial.restoredCount, 1)
            XCTAssertEqual(partial.remaining.count, 1)
            // Verify r7 row 6: the member kept is the series member (the handler narrows the entry to `remaining`, #248).
            guard case .deleteEvent(let id, _) = partial.remaining.first else { return XCTFail("\(partial.remaining)") }
            XCTAssertEqual(id, seriesID)
            XCTAssertEqual(partial.memberError, CollisionYield.unresolvedRefusal.message)
            XCTAssertTrue(partial.message.hasSuffix(CollisionYield.unresolvedRefusal.message), partial.message)
        }
        let written = await arm.written()
        XCTAssertEqual(written.events, 1, "only the one-off, the recreated series deleted again")
    }

    /// The batch runner (`UndoBatchExecution.run`) with a collision check injected by the test: it runs the check for every
    /// member before the first write. Production does not pass such a check (`undoBatch` refuses the batch before the
    /// runner, and `verifyHistoryTarget` has no collision check since verify r7 row 7); this shows only the runner's
    /// order, check before execute. With the check, a refused member anywhere in
    /// the batch, first or last, stops it with nothing written, and the refusal comes out unwrapped, so the entry is kept
    /// (`UndoFailureDisposition.restore`). `undoBatch`'s own order is pinned in
    /// `SeriesDeleteForecastWiringTests.testABatchRefusalPrecedesEveryWrite`.
    func testTheBatchRunnerChecksEveryMemberBeforeTheFirstWrite() async throws {
        let zone = zones[0]
        let refused = shapes(in: zone)[0]
        let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: refused.2,
                                                  recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: refused.3), timeZone: zone)
            .withExceptions(refused.1)
        let member = UndoOperation.deleteEvent(id: seriesID, snapshot: snapshot)
        let plain = UndoOperation.createEvent(id: "other", title: "Other", created: UndoSnapshotFixtures.event(title: "Other"))
        for members in [[plain, plain, member], [member, plain, plain]] {
            var writes = 0
            do {
                _ = try await UndoBatchExecution.run(
                    members, verb: .undo,
                    check: { if let refusal = $0.collisionUndoRefusal(host: zone) { throw refusal } },
                    execute: { _ in writes += 1; return "written" },
                    describe: { _ in "failed" })
                XCTFail("the batch must be refused")
            } catch let refusal as SeriesCollisionUndoRefusal {
                XCTAssertEqual(refusal.message, CollisionYield.refusal(.noUnaccountedSlot, title: "Standup").message)
                XCTAssertEqual(UndoFailureDisposition.of(refusal), .restore)
            }
            XCTAssertEqual(writes, 0)
        }
    }

    /// The batch's pre-check finds the refused member wherever it sits, and nothing in a batch without one.
    func testTheBatchPreCheckFindsARefusedMember() {
        let zone = zones[0]
        let refused = shapes(in: zone)[0]
        let snapshot = UndoSnapshotFixtures.event(title: "Standup", startDate: refused.2,
                                                  recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: refused.3), timeZone: zone)
            .withExceptions(refused.1)
        let member = UndoOperation.deleteEvent(id: seriesID, snapshot: snapshot)
        let plain = UndoOperation.createEvent(id: "other", title: "Other", created: UndoSnapshotFixtures.event(title: "Other"))
        XCTAssertEqual(UndoOperation.batch([plain, member]).collisionUndoRefusal(host: zone)?.message,
                       CollisionYield.batchRefusal(.noUnaccountedSlot, title: "Standup", items: 2).message)
        XCTAssertEqual(UndoOperation.batch([.batch([member]), plain]).collisionUndoRefusal(host: zone)?.message,
                       CollisionYield.batchRefusal(.noUnaccountedSlot, title: "Standup", items: 2).message)
        XCTAssertEqual(member.collisionUndoRefusal(host: zone)?.message, CollisionYield.refusal(.noUnaccountedSlot, title: "Standup").message)
        XCTAssertNil(UndoOperation.batch([plain]).collisionUndoRefusal(host: zone))
        // A one-off delete record (no rules) is never refused for this.
        XCTAssertNil(UndoOperation.deleteEvent(id: "x", snapshot: UndoSnapshotFixtures.event(title: "One").withExceptions(refused.1)).collisionUndoRefusal(host: zone))
    }
}
