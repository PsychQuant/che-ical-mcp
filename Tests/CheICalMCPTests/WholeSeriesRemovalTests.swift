import EventKit
import XCTest
@testable import CheICalMCP

/// #561: a whole-series delete through the earliest unedited occurrence left (the stand-in, #326)
/// removes the edited occurrences still there after it as well.
final class WholeSeriesRemovalTests: XCTestCase {

    private struct Listed {
        let start: Int
        var namedDay: Int?
    }

    private func candidate(_ listed: Listed) -> FirstRemainingOccurrence.Candidate {
        func day(_ number: Int) -> Date { Date(timeIntervalSinceReferenceDate: 826_000_000 + Double(number) * 86_400) }
        let edited = listed.namedDay != nil
        return .init(eventIdentifier: listed.namedDay.map { "S/RID=\($0)" } ?? "S", isDetached: edited, hasRecurrenceRules: !edited,
                     start: day(listed.start), slot: day(listed.namedDay ?? listed.start), slotFromRID: edited)
    }

    private struct Refused: Error {}

    /// The removals a delete from day 10 makes; `gone`: the days not there after the first one;
    /// `failing`: the days whose removal is refused.
    private func delete(_ listed: [Listed], gone: Set<Int> = [], failing: Set<Int> = []) -> (removed: [String], left: Int?) {
        var removed: [String] = []
        let left = try? FirstRemainingOccurrence.removeThroughStandIn(10, listed: listed.map(\.start), candidates: listed.map(candidate), remove: { day, span in
            if failing.contains(day) { throw Refused() }
            removed.append(span == .futureEvents ? "day \(day) and after" : "day \(day)")
        }, remains: { !gone.contains($0) })
        return (removed, left)
    }

    // spectra-scenario: whole-series-delete / The series was moved after an occurrence was edited / what is removed after the earliest unedited occurrence
    func testTheEditedOccurrencesStillThereAreRemovedAfterTheRest() {
        let made = delete([Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 11), Listed(start: 12, namedDay: 12), Listed(start: 13, namedDay: 14)], gone: [12])
        XCTAssertEqual(made.removed, ["day 10 and after", "day 9", "day 13"])
        XCTAssertEqual(made.left, 0)
    }

    // spectra-scenario: whole-series-delete / A removal fails / which removal fails
    func testAFailedRemovalIsCountedOrEndsTheDelete() {
        let listed = [Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 13, namedDay: 14)]
        for (failing, removed, left) in [([10], [], nil), ([9], ["day 10 and after", "day 13"], 1), ([9, 13], ["day 10 and after"], 2),
                                         ([], ["day 10 and after", "day 9", "day 13"], 0)] as [(Set<Int>, [String], Int?)] {
            let made = delete(listed, failing: failing)
            XCTAssertEqual(made.removed, removed, "\(failing.sorted())")
            XCTAssertEqual(made.left, left, "\(failing.sorted())")
        }
    }

    // spectra-scenario: whole-series-delete / Occurrences are left / the message names the number and the way
    func testTheMessageNamesTheNumberAndTheWay() throws {
        let message = try XCTUnwrap(EventKitError.editedOccurrencesLeft(count: 2).errorDescription)
        XCTAssertTrue(message.contains("The series was deleted, but 2 occurrence(s) edited on their own could not be removed"), message)
        XCTAssertTrue(message.contains("Delete each one with delete_event, span 'this' and its own id from list_events"), message)
    }

    private func assertOrder(_ steps: [String], in source: String, after start: String) throws {
        let body = String(source[try XCTUnwrap(source.range(of: start), start).upperBound...])
        var from = body.startIndex
        for step in steps { from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound }
    }

    /// EventKit cannot be run in a test, so the two deletes and the store's own calls are read in the
    /// source: the record comes before the error, and nothing is removed when the series cannot be listed.
    func testBothWholeSeriesDeletesGoThroughTheRemoval() throws {
        let manager = SourceScan.strippingComments(try SourcePins.source("EventKit/EventKitManager.swift"))
        try assertOrder(["let left = try removeWholeSeries(event, id: identifier, viaStandIn: resolved.viaStandIn)",
                         "await CalendarUndoManager.shared.record(.deleteEvent(id: removedID, snapshot: snapshot))",
                         "if left > 0 { throw EventKitError.editedOccurrencesLeft(count: left) }"], in: manager, after: "func deleteEventSeries(identifier: String)")
        try assertOrder(["let left = try removeWholeSeries(event, id: id, viaStandIn: resolved.viaStandIn)",
                         "if left > 0 { failures.append((id, EventKitError.editedOccurrencesLeftReason(count: left))) } else { successCount += 1 }",
                         "undoOperations.append(record)"], in: manager, after: "func deleteEventSeriesBatch(identifiers: [String])")
        try assertOrder(["guard event.hasRecurrenceRules, viaStandIn else {", "let (listed, candidates) = seriesOccurrences(of: stored, id: id) else {",
                         "throw notFoundError(id: id)", "event, listed: listed, candidates: candidates,",
                         "remove: { try eventStore.remove($0, span: $1) }, remains: { $0.refresh() })"],
                        in: SourceScan.strippingComments(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift")), after: "func removeWholeSeries(")
    }
}
