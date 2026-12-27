import EventKit
import XCTest
@testable import CheICalMCP

/// #561: a whole-series delete through the earliest unedited occurrence left (the stand-in, #326)
/// also removes the edited occurrences that start before it.
final class WholeSeriesRemovalTests: XCTestCase {

    private func day(_ number: Int) -> Date { Date(timeIntervalSinceReferenceDate: 826_000_000 + Double(number) * 86_400) }

    private func candidate(start: Int, slot: Int, edited: Bool) -> FirstRemainingOccurrence.Candidate {
        .init(eventIdentifier: edited ? "S/RID=\(slot)" : "S", isDetached: edited, hasRecurrenceRules: !edited,
              start: day(start), slot: day(slot), slotFromRID: edited)
    }

    // spectra-scenario: whole-series-delete / The series was moved after an occurrence was edited / edited occurrences by their start
    func testTheEditedOccurrencesThatStartBeforeTheStandInAreChosen() {
        let listed = [
            candidate(start: 9, slot: 11, edited: true),
            candidate(start: 10, slot: 10, edited: false),
            candidate(start: 11, slot: 11, edited: false),
            candidate(start: 10, slot: 12, edited: true),
            candidate(start: 13, slot: 13, edited: true)
        ]
        XCTAssertEqual(FirstRemainingOccurrence.pick(listed, identifier: "S"), 1, "the stand-in is the occurrence of day 10")
        XCTAssertEqual(FirstRemainingOccurrence.editedStartingBefore(day(10), among: listed), [0])
    }

    private struct Refused: Error {}

    /// The calls a delete makes, with the removal of `failing` refused.
    private func calls(earlier: [String], failing: String? = nil) -> (log: [String], threw: Bool) {
        var log: [String] = []
        do {
            try FirstRemainingOccurrence.removeThroughStandIn("day 10", earlier: earlier, remove: { event, span, commit in
                if event == failing { throw Refused() }
                log.append("\(event), \(span == .futureEvents ? "future" : "this"), \(commit ? "commit" : "pending")")
            }, reset: { log.append("reset") })
            return (log, false)
        } catch { return (log, error is Refused) }
    }

    // spectra-scenario: whole-series-delete / The removals are saved together / the order of the removals
    func testTheRemovalsAreSavedByTheLastOne() {
        let made = calls(earlier: ["day 8", "day 9"])
        XCTAssertEqual(made.log, ["day 8, this, pending", "day 9, this, pending", "day 10, future, commit"])
        XCTAssertFalse(made.threw)
        XCTAssertEqual(calls(earlier: []).log, ["day 10, future, commit"])
    }

    // spectra-scenario: whole-series-delete / A removal fails / which removal fails
    func testAFailedRemovalDropsThePendingOnes() {
        for (earlier, failing, log) in [(["day 8", "day 9"], "day 9", ["day 8, this, pending", "reset"]),
                                        (["day 9"], "day 10", ["day 9, this, pending", "reset"]),
                                        ([], "day 10", [])] {
            let made = calls(earlier: earlier, failing: failing)
            XCTAssertEqual(made.log, log, "\(earlier) \(failing)")
            XCTAssertTrue(made.threw, "\(earlier) \(failing)")
        }
    }

    /// EventKit cannot be run in a test: both whole-series deletes go through the one removal, and it
    /// hands the store's own calls on.
    func testBothWholeSeriesDeletesGoThroughTheRemoval() throws {
        let manager = SourceScan.strippingComments(try SourcePins.source("EventKit/EventKitManager.swift"))
        XCTAssertEqual(manager.components(separatedBy: "try removeWholeSeries(event, id: identifier, viaStandIn: resolved.viaStandIn)").count, 2)
        XCTAssertEqual(manager.components(separatedBy: "try removeWholeSeries(event, id: id, viaStandIn: resolved.viaStandIn)").count, 2)
        let removal = SourceScan.strippingComments(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift"))
        XCTAssertTrue(removal.contains("remove: { try eventStore.remove($0, span: $1, commit: $2) }, reset: { eventStore.reset() })"))
        XCTAssertTrue(removal.contains("editedStartingBefore(event.startDate, among: candidates).map { listed[$0] }"))
    }
}
