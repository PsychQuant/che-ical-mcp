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
        XCTAssertEqual(shown([item("S", 0), item(rid(7), 7), item("S", 14), item(rid(21), 21)], refusals), [:],
                       "the series' row from its first occurrence on removes both")
        XCTAssertEqual(shown([item(rid(7), 7), item(rid(21), 21)], refusals), refusals)
        XCTAssertEqual(shown([item(rid(7), 7), item("S", 14), item(rid(21), 21)], refusals), [rid(7): "why 7"],
                       "the refused row cuts nothing; the series' row after it does")
        XCTAssertEqual(shown([item(rid(7), 7), item(rid(21), 21)], [rid(21): "why 21"]), [:],
                       "a row with no answer is taken to go ahead, and removes the later one")
        XCTAssertEqual(shown([item(rid(7), 7), item(rid(21, series: "T"), 21)], [rid(21, series: "T"): "why"]),
                       [rid(21, series: "T"): "why"], "another series is not reached")
    }

    /// A check that could not be made fails its row, and that row cuts nothing either.
    func testARowWhoseCheckFailedIsShownAndCutsNothing() {
        struct Unread: Error {}
        let rows = FollowingDeleteRefusals.refusedRows([item(rid(7), 7), item(rid(21), 21)], refusals: [rid(7): .unread(Unread()), rid(21): .refused("why 21")])
        guard case .unread(let error)? = rows[rid(7)] else { return XCTFail("\(rows)") }
        XCTAssertTrue(error is Unread)
        guard case .refused("why 21")? = rows[rid(21)] else { return XCTFail("\(rows)") }
        XCTAssertTrue(FollowingDeleteRefusals.refusedRows([item("S", 0), item(rid(7), 7)], refusals: [rid(7): .unread(Unread())]).isEmpty)
    }

    private func shown(_ items: [EventRangeQuery.DeletionItem], _ refusals: [String: String]) -> [String: String] {
        FollowingDeleteRefusals.refusedRows(items, refusals: refusals.mapValues { .refused($0) }).compactMapValues {
            if case .refused(let text) = $0 { return text } else { return nil }
        }
    }

    func testTheRowTextsSayWhatTheRowDid() {
        XCTAssertTrue(FollowingDeleteRefusals.rowText(DetachedOccurrenceSpan.movedFirstDeleteReason)
            .contains("Use delete_event with span 'this' for single occurrences (with occurrence_date where the identifier names a recurring event)."))
        for reason in [DetachedOccurrenceSpan.floatingFollowingDeleteReason, DetachedOccurrenceSpan.movedFirstDeleteReason] {
            XCTAssertTrue(reason.hasSuffix("Nothing was deleted."), reason)
            let text = FollowingDeleteRefusals.rowText(reason)
            XCTAssertTrue(text.hasSuffix("This row deleted nothing."), text)
            XCTAssertFalse(text.contains("Nothing was deleted."), text)
            XCTAssertFalse(text.contains("event_id"), text)
            XCTAssertFalse(text.contains("span 'this' with occurrence_date"), "delete_events_batch has no such parameter: \(text)")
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
                     "if case .refused(let refusal)? = followingRefusals[item.identifier] { failures.append((item.identifier, refusal)) continue }",
                     "if case .unread(let error)? = followingRefusals[item.identifier] { throw error }",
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
        XCTAssertTrue(read.contains("for id in Set(identifiers) {"), "an identifier without a /RID= too: \(read)")
        XCTAssertEqual(SourcePins.ranges(of: "refusals[id] = try followingDeleteRefusal(event, id: id).map { .refused($0) }", in: read).count, 1, read)
        XCTAssertTrue(read.contains("do { guard let event = try freshEventWithOrigin(id: id, refuseWhenEditedBefore: false)?.event else { continue }"), read)
        XCTAssertTrue(read.contains("} catch { refusals[id] = .unread(error) }"), "a failed lookup fails its row too: \(read)")
        XCTAssertFalse(read.contains("writeFailureLog"), "an error is logged when its row is answered: \(read)")
        // As in deleteEvent: the moved-first refusal whatever the object is, the two readings of an object without rules.
        let one = flat(try XCTUnwrap(SourcePins.body(of: "func followingDeleteRefusal(_ event: EKEvent, id: String)",
                                                     in: try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))))
        XCTAssertTrue(one.contains("throws -> String? { if let moved = try movedFirstDeleteRefusal(event, id: id) {"), one)
        XCTAssertTrue(one.contains("guard !event.hasRecurrenceRules, readsTwoWays(event, id: id) else { return nil }"), one)
        let preview = flat(try SourcePins.source("EventBatchDeletionSource.swift"))
        XCTAssertTrue(preview.contains("if !spanAll, span == .futureEvents, let refusal = try followingDeleteRefusal("), "asked by event_ids, of every identifier")
        XCTAssertTrue(preview.contains("let refusal = try followingDeleteRefusal(event, id: identifier) { return .refused(refusal) } if !spanAll, event.hasRecurrenceRules { return .refused(Self.batchOccurrenceDateRequired) }"),
                      "asked before the date is asked for, as in the real call")
        XCTAssertTrue(preview.contains("try await ensureCalendarAccess() return followingDeleteRefusals(of: identifiers)"))
    }
}
