import EventKit
import XCTest
@testable import CheICalMCP

/// #561: a whole-series delete through the earliest unedited occurrence left (the stand-in, #326)
/// removes each edited occurrence on its own as well.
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

    /// The calls a delete from day 10 makes, with the removal of the occurrence on `failing` refused.
    private func calls(_ listed: [Listed], failing: Int? = nil) -> (log: [String], refused: Bool) {
        var log: [String] = []
        do {
            try FirstRemainingOccurrence.removeThroughStandIn(10, listed: listed.map(\.start), candidates: listed.map(candidate), remove: { day, span, commit in
                if day == failing { throw Refused() }
                log.append("day \(day), \(span == .futureEvents ? "future" : "this"), \(commit ? "commit" : "pending")")
            }, reset: { log.append("reset") })
            return (log, false)
        } catch { return (log, error is Refused) }
    }

    // spectra-scenario: whole-series-delete / The series was moved after an occurrence was edited / every edited occurrence is removed on its own
    func testEveryEditedOccurrenceIsRemovedOnItsOwn() {
        let made = calls([Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 10, namedDay: 12), Listed(start: 11), Listed(start: 13, namedDay: 13)])
        XCTAssertEqual(made.log.filter { $0.contains(", this, ") }, ["day 9, this, pending", "day 10, this, pending", "day 13, this, pending"])
    }

    // spectra-scenario: whole-series-delete / The removals are saved together / the order of the removals
    func testTheRemovalsAreSavedByTheLastOne() {
        let made = calls([Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 13, namedDay: 13)])
        XCTAssertEqual(made.log, ["day 9, this, pending", "day 13, this, pending", "day 10, future, commit"])
        XCTAssertFalse(made.refused)
        XCTAssertEqual(calls([Listed(start: 10), Listed(start: 11)]).log, ["day 10, future, commit"])
    }

    // spectra-scenario: whole-series-delete / A removal fails / which removal fails
    func testAFailedRemovalDropsThePendingOnes() {
        for (edited, failing, log) in [([9, 13], 13, ["day 9, this, pending", "reset"]), ([9], 10, ["day 9, this, pending", "reset"]), ([], 10, [])] {
            let made = calls([Listed(start: 10)] + edited.map { Listed(start: $0, namedDay: $0) }, failing: failing)
            XCTAssertEqual(made.log, log, "\(edited) \(failing)")
            XCTAssertTrue(made.refused, "\(edited) \(failing)")
        }
    }

    /// EventKit cannot be run in a test: both whole-series deletes go through the one removal, which
    /// hands the store's own calls on and removes nothing when the series cannot be listed.
    func testBothWholeSeriesDeletesGoThroughTheRemoval() throws {
        let manager = SourceScan.strippingComments(try SourcePins.source("EventKit/EventKitManager.swift"))
        XCTAssertEqual(manager.components(separatedBy: "try removeWholeSeries(event, id: identifier, viaStandIn: resolved.viaStandIn)").count, 2)
        XCTAssertEqual(manager.components(separatedBy: "try removeWholeSeries(event, id: id, viaStandIn: resolved.viaStandIn)").count, 2)
        let removal = SourceScan.strippingComments(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))
        let body = String(removal[try XCTUnwrap(removal.range(of: "func removeWholeSeries(")).upperBound...])
        var from = body.startIndex
        for step in ["guard viaStandIn else { return try eventStore.remove(event, span: .futureEvents) }",
                     "let (listed, candidates) = seriesOccurrences(of: stored, id: id) else {", "throw notFoundError(id: id)",
                     "event, listed: listed, candidates: candidates,", "remove: { try eventStore.remove($0, span: $1, commit: $2) }, reset: { eventStore.reset() })"] {
            from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound
        }
    }
}
