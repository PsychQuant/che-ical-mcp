import EventKit
import Foundation
import MCP
import XCTest
@testable import CheICalMCP

/// #560 (colliding exception yields; decision of 2026-12-07): the three refused shapes through the `undo` tool and the undo
/// history. The executor runs the production undo arm (`SeriesExceptionsUndo.undoDeleteEvent`) on an in-memory store, in
/// three host zones. Each refusal writes nothing, keeps the entry on top of the history, names its reason without a
/// calendar name or an identifier, ends with the repo's way on, and `discard_id` then removes the entry.
final class CollisionRefusalHandlerTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]
    private let seriesID = "SERIES-ID-560"
    private let calendarTitle = "Team Calendar 560"

    /// The production undo arm on one in-memory store; a batch runs the pre-check `verifyHistoryTarget` runs for each member
    /// (`collisionUndoRefusal`, pinned there by `SeriesDeleteForecastWiringTests.testABatchRefusalPrecedesEveryWrite`).
    private actor StoreExecutor: UndoExecutionSource {
        let store: FakeSeriesExceptionsStore
        init(zone: TimeZone) {
            store = FakeSeriesExceptionsStore()
            store.zone = zone
        }
        func setSlots(_ slots: [Date]) { store.seriesSlots = slots }
        func written() -> (events: Int, writes: [String]) {
            (store.events.count, store.log.filter { $0.hasPrefix("save") || $0.hasPrefix("remove") })
        }
        func executeUndo(_ operation: UndoOperation) async throws -> String {
            switch operation {
            case .deleteEvent(_, let snapshot):
                return try SeriesExceptionsUndo.undoDeleteEvent(snapshot, calendar: snapshot.calendarIdentifier, in: store).text
            case .batch(let members):
                for member in members { if let refusal = member.collisionUndoRefusal(host: store.zone) { throw refusal } }
                return "batch"
            default:
                return "other"
            }
        }
        func executeRedo(_ operation: UndoOperation) async throws -> String { "" }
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
        // C off its slot (half an hour after the second) and the fourth deleted on its own: two candidates.
        let ambiguous = SeriesExceptions(window: window, keptSlots: [s[0], s[2], s[4], s[5]],
                                         detached: [edited(s[0], startingAt: s[1].addingTimeInterval(1800))])
        // Read through a stand-in (the second; the first deleted on its own) with a rule ending by count.
        var count = SeriesExceptions(window: window, keptSlots: [s[1], s[3], s[4], s[5]], detached: [edited(s[1], startingAt: s[2])])
        count.readThroughStandIn = true
        count.anyRuleEndsByCount = true
        // Read through a stand-in, the colliding edit an hour before it, a rule ending by date.
        var before = SeriesExceptions(window: window, keptSlots: [s[1], s[2], s[3], s[4], s[5]], detached: [edited(s[1], startingAt: s[1].addingTimeInterval(-3600))])
        before.readThroughStandIn = true
        return [(.slotNotIdentified, ambiguous, s[0], EKRecurrenceEnd(occurrenceCount: 6), Array(s[0..<6])),
                (.countRuleThroughStandIn, count, s[1], EKRecurrenceEnd(occurrenceCount: 5), Array(s[1..<6])),
                (.editBeforeStandIn, before, s[1], EKRecurrenceEnd(end: s[5].addingTimeInterval(3600)), Array(s[1..<6]))]
    }

    private func message(_ result: CallTool.Result) throws -> String {
        guard case let .text(raw, _, _) = try XCTUnwrap(result.content.first) else { return "" }
        if result.isError == true { return raw.hasPrefix("Error: ") ? String(raw.dropFirst(7)) : raw }
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        return try XCTUnwrap(object["message"] as? String)
    }

    // spec-example: undo-history-discard / #560 a refused undo keeps its entry and discard_id removes it
    func testEachRefusedShapeWritesNothingKeepsTheEntryAndDiscardIdRemovesIt() async throws {
        for zone in zones {
            for (refusal, exceptions, start, end, slots) in shapes(in: zone) {
                let label = "\(zone.identifier), \(refusal)"
                let snapshot = UndoSnapshotFixtures.event(title: "Standup", calendarTitle: calendarTitle, startDate: start,
                                                          recurrence: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end), timeZone: zone)
                    .withExceptions(exceptions)
                XCTAssertEqual(CollisionYield.decide(snapshot, host: zone), .refuse(refusal), label)
                for asBatch in [false, true] {
                    let label = "\(label)\(asBatch ? ", a batch member" : "")"
                    let history = CalendarUndoManager()
                    await history.record(.createEvent(id: "older", title: "Older", created: UndoSnapshotFixtures.event(title: "Older")))
                    let record = UndoOperation.deleteEvent(id: seriesID, snapshot: snapshot)
                    await history.record(asBatch ? .batch([.createEvent(id: "other", title: "Other", created: UndoSnapshotFixtures.event(title: "Other")), record]) : record)
                    let before = await history.historySnapshot()
                    let topID = try XCTUnwrap(before.entries.first?.id)
                    let executor = StoreExecutor(zone: zone)
                    await executor.setSlots(slots)
                    let server = try await TestServer.make(undoManager: history, undoExecutionSource: executor)

                    let result = await server.handleToolCallForTesting(name: "undo", arguments: [:])
                    XCTAssertEqual(result.isError, true, label)
                    let answer = try message(result)
                    XCTAssertEqual(answer, CollisionYield.refusal(refusal, title: "Standup").message, label)
                    XCTAssertTrue(answer.hasSuffix(" " + SeriesUpdateUndo.wayOn), label)
                    XCTAssertTrue(answer.contains(CollisionYield.reason(refusal)), label)
                    XCTAssertFalse(answer.contains(calendarTitle), label)
                    XCTAssertFalse(answer.contains(seriesID), label)
                    let written = await executor.written()
                    XCTAssertEqual(written.events, 0, label)
                    XCTAssertEqual(written.writes, [], label)
                    let after = await history.historySnapshot()
                    XCTAssertEqual(after.entries.first?.id, topID, "the entry stays on top, \(label)")
                    XCTAssertEqual(after.undoCount, before.undoCount, label)
                    XCTAssertEqual(after.redoCount, 0, label)

                    _ = await server.handleToolCallForTesting(name: "undo", arguments: ["discard_id": .string(topID)])
                    let discarded = await history.historySnapshot()
                    XCTAssertEqual(discarded.undoCount, before.undoCount - 1, label)
                    XCTAssertEqual(discarded.entries.first?.description, "Created event: Older", label)
                }
            }
        }
    }

    /// The production batch runner (`UndoBatchExecution.run`, which `undoBatch` calls with `verifyHistoryTarget` as its
    /// check) with the collision check: every member is checked before the first write, so a refused member anywhere in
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
                XCTAssertEqual(refusal.message, CollisionYield.refusal(.slotNotIdentified, title: "Standup").message)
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
                       CollisionYield.refusal(.slotNotIdentified, title: "Standup").message)
        XCTAssertEqual(UndoOperation.batch([.batch([member]), plain]).collisionUndoRefusal(host: zone)?.message,
                       CollisionYield.refusal(.slotNotIdentified, title: "Standup").message)
        XCTAssertNil(UndoOperation.batch([plain]).collisionUndoRefusal(host: zone))
        // A one-off delete record (no rules) is never refused for this.
        XCTAssertNil(UndoOperation.deleteEvent(id: "x", snapshot: UndoSnapshotFixtures.event(title: "One").withExceptions(refused.1)).collisionUndoRefusal(host: zone))
    }
}
