import XCTest
@testable import CheICalMCP

/// #647: the pure parts of the refusals a span `future` row of `delete_events_batch` shares with `delete_event`, and
/// where the manager asks for them (an in-memory store cannot run its loop).
final class FollowingDeleteRefusalsTests: XCTestCase {
    private let base = ISO8601DateFormatter().date(from: "2026-01-01T00:00:00Z")!
    private func slot(_ days: Int) -> Date { base.addingTimeInterval(TimeInterval(days) * 86_400) }
    private func rid(_ days: Int, series: String = "S") -> String { "\(series)/RID=\(Int(slot(days).timeIntervalSince1970))" }
    private func item(_ identifier: String, _ days: Int) -> EventRangeQuery.DeletionItem {
        EventRangeQuery.DeletionItem(identifier: identifier, occurrenceDate: slot(days), slot: slot(days))
    }

    /// The real call answers a row an earlier cut reaches before it looks at the refusals; a refused row cuts nothing.
    func testARangeRowAnEarlierRowRemovesIsNotRefused() {
        let refusals = [rid(7): "why 7", rid(21): "why 21"]
        XCTAssertEqual(FollowingDeleteRefusals.refusedRows([item("S", 0), item(rid(7), 7), item("S", 14), item(rid(21), 21)], refusals: refusals), [:],
                       "the series' row from its first occurrence on removes both")
        XCTAssertEqual(FollowingDeleteRefusals.refusedRows([item(rid(7), 7), item(rid(21), 21)], refusals: refusals), refusals)
        XCTAssertEqual(FollowingDeleteRefusals.refusedRows([item(rid(7), 7), item("S", 14), item(rid(21), 21)], refusals: refusals), [rid(7): "why 7"],
                       "the refused row cuts nothing; the series' row after it does")
        XCTAssertEqual(FollowingDeleteRefusals.refusedRows([item(rid(7), 7), item(rid(21), 21)], refusals: [rid(21): "why 21"]), [:],
                       "an edited occurrence's row that goes ahead removes the later one")
        XCTAssertEqual(FollowingDeleteRefusals.refusedRows([item(rid(7), 7), item(rid(21, series: "T"), 21)], refusals: [rid(21, series: "T"): "why"]),
                       [rid(21, series: "T"): "why"], "another series is not reached")
    }

    func testTheRowTextsSayWhatTheRowDid() {
        for reason in [DetachedOccurrenceSpan.floatingFollowingDeleteReason, DetachedOccurrenceSpan.movedFirstDeleteReason] {
            XCTAssertTrue(reason.hasSuffix("Nothing was deleted."), reason)
            let text = FollowingDeleteRefusals.rowText(reason)
            XCTAssertTrue(text.hasSuffix("This row deleted nothing."), text)
            XCTAssertFalse(text.contains("Nothing was deleted."), text)
            XCTAssertFalse(text.contains("event_id"), text)
            XCTAssertFalse(text.contains("occurrence_date"), "delete_events_batch has no such parameter: \(text)")
        }
    }

    /// The manager reads the refusals before its row loop, asks them after the sequence and before the lookup, and checks
    /// the occurrence a listed row finds before anything is read for the record. The dry run by event_ids asks the same function.
    func testTheManagerAsksBeforeItDeletes() throws {
        let flat = { (text: String) in SourcePins.code(text).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }
        let body = flat(try XCTUnwrap(SourcePins.body(of: "func deleteEventsBatch(", in: try SourcePins.source("EventKit/EventKitManager.swift"))))
        let steps = ["let followingRefusals = span == .futureEvents ? followingDeleteRefusals(of: items.map(\\.identifier)) : [:]",
                     "for (index, item) in items.enumerated() {",
                     "sequence.before(identifier: item.identifier",
                     "if let refusal = followingRefusals[item.identifier] { failures.append((item.identifier, refusal)) continue }",
                     "guard let occurrence = findOccurrence(",
                     "if span == .futureEvents, readsTwoWays(occurrence, id: item.identifier) {",
                     "try eventStore.remove(occurrence, span: span)",
                     "try eventStore.remove(masterEvent, span: span)"]
        let positions = try steps.map { step -> String.Index in
            let found = SourcePins.ranges(of: step, in: body)
            XCTAssertEqual(found.count, 1, step)
            return try XCTUnwrap(found.first).lowerBound
        }
        XCTAssertEqual(positions, positions.sorted())
        // Every identifier asks on its own, whatever else the call names.
        let read = flat(try XCTUnwrap(SourcePins.body(of: "func followingDeleteRefusals(of identifiers: [String])",
                                                      in: try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))))
        XCTAssertTrue(read.contains("for id in Set(identifiers) where id.contains("), read)
        XCTAssertEqual(SourcePins.ranges(of: "refusals[id] = try followingDeleteRefusal(event, id: id)", in: read).count, 1, read)
        let preview = flat(try SourcePins.source("EventBatchDeletionSource.swift"))
        XCTAssertTrue(preview.contains("if !spanAll, span == .futureEvents, identifier.contains("), "asked by event_ids")
        XCTAssertTrue(preview.contains("let refusal = try followingDeleteRefusal(event, id: identifier) { return .refused(refusal) }"))
        XCTAssertTrue(preview.contains("try await ensureCalendarAccess() return followingDeleteRefusals(of: identifiers)"))
    }
}
