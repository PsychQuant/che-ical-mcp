import EventKit
import XCTest
@testable import CheICalMCP

/// #561: a whole-series delete through the earliest unedited occurrence left (the stand-in, #326)
/// removes the occurrences still there after it as well.
final class WholeSeriesRemovalTests: XCTestCase {

    private struct Listed {
        let start: Int
        var namedDay: Int?
        var otherSeries = false
    }

    private func day(_ number: Int) -> Date { Date(timeIntervalSinceReferenceDate: 826_000_000 + Double(number) * 86_400) }

    private func candidate(_ listed: Listed) -> FirstRemainingOccurrence.Candidate {
        let edited = listed.namedDay != nil
        return .init(eventIdentifier: listed.namedDay.map { "S/RID=\($0)" } ?? (listed.otherSeries ? "T" : "S"), isDetached: edited, hasRecurrenceRules: !edited,
                     start: day(listed.start), slot: day(listed.namedDay ?? listed.start), slotFromRID: edited)
    }

    private enum Failure: Error, Equatable { case refused(Int), notFound }

    private struct Made: Equatable {
        var calls: [String] = []
        var left: [FirstRemainingOccurrence.Left] = []
        var error: Failure?
    }

    /// The calls a delete from day 10 makes, in order; `there`: the days still there after the first
    /// removal; `failing`: the days whose removal is refused.
    private func delete(_ listed: [Listed]?, there: Set<Int> = [], failing: Set<Int> = []) throws -> Made {
        var made = Made()
        do {
            made.left = try FirstRemainingOccurrence.removeThroughStandIn(
                10, id: "S", listing: listed.map { ($0.map(\.start), $0.map(candidate)) }, notFound: { Failure.notFound },
                remove: { day, span in
                    if failing.contains(day) { throw Failure.refused(day) }
                    made.calls.append(span == .futureEvents ? "remove day \(day) and after" : "remove day \(day)")
                }, remains: { day in
                    made.calls.append("ask day \(day)")
                    return there.contains(day)
                })
        } catch { made.error = try XCTUnwrap(error as? Failure) }
        return made
    }

    // spectra-scenario: whole-series-delete / The series was moved after an occurrence was edited / what is removed after the earliest unedited occurrence
    func testTheOccurrencesStillThereAreRemovedAfterTheFirstRemoval() throws {
        let made = try delete([Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 11), Listed(start: 12, namedDay: 12), Listed(start: 13, namedDay: 14), Listed(start: 14, otherSeries: true)],
                              there: [9, 11, 13, 14])
        XCTAssertEqual(made, Made(calls: ["remove day 10 and after", "ask day 9", "remove day 9", "ask day 10", "ask day 11", "remove day 11", "ask day 12", "ask day 13", "remove day 13"]))
    }

    // spectra-scenario: whole-series-delete / Nothing is listed / a missing and an empty listing
    func testNothingIsRemovedWithoutAListing() throws {
        XCTAssertEqual(try delete(nil), Made(error: .notFound))
        XCTAssertEqual(try delete([]), Made(error: .notFound))
    }

    // spectra-scenario: whole-series-delete / A removal fails / which removal fails
    func testAFailedRemovalIsReturnedOrEndsTheDelete() throws {
        let listed = [Listed(start: 9, namedDay: 11), Listed(start: 10), Listed(start: 13, namedDay: 14)]
        func run(_ failing: Set<Int>) throws -> Made {
            var made = try delete(listed, there: [9, 13], failing: failing)
            made.calls.removeAll { $0.hasPrefix("ask") }
            return made
        }
        func left(_ days: Int...) -> [FirstRemainingOccurrence.Left] { days.map { .init(start: day($0), edited: true) } }
        XCTAssertEqual(try run([10]), Made(error: .refused(10)))
        XCTAssertEqual(try run([9]), Made(calls: ["remove day 10 and after", "remove day 13"], left: left(9)))
        XCTAssertEqual(try run([9, 13]), Made(calls: ["remove day 10 and after"], left: left(9, 13)))
        XCTAssertEqual(try run([]), Made(calls: ["remove day 10 and after", "remove day 9", "remove day 13"]))
    }

    // spectra-scenario: whole-series-delete / Occurrences are left / the message names the number and the way
    func testTheMessageNamesTheNumberAndTheWay() throws {
        let message = try XCTUnwrap(EventKitError.occurrencesLeft(count: 2).errorDescription)
        XCTAssertTrue(message.contains("The series was deleted, but 2 of its occurrences could not be removed"), message)
        XCTAssertTrue(message.contains("Delete each one with delete_event, span 'this' and its own id from list_events"), message)
    }

    // spectra-scenario: whole-series-delete / Occurrences are left / the undo record leaves out what is left
    func testTheUndoRecordLeavesOutWhatIsLeft() throws {
        func edited(_ start: Int, slot: Int) -> DetachedOccurrence {
            DetachedOccurrence(slot: day(slot), snapshot: UndoSnapshotFixtures.event(title: "edited", startDate: day(start)))
        }
        var exceptions = SeriesExceptions(window: DateInterval(start: day(8), end: day(20)), keptSlots: [day(12), day(13)],
                                          detached: [edited(9, slot: 12), edited(12, slot: 13)])
        exceptions.strays = [edited(14, slot: 2)]
        let record = UndoSnapshotFixtures.event(title: "S", startDate: day(10)).withExceptions(exceptions)
        func days(_ left: [FirstRemainingOccurrence.Left]) throws -> [[Date]] {
            let kept = try XCTUnwrap(record.leavingOut(left).exceptions)
            return [kept.keptSlots, kept.detached.map(\.snapshot.startDate), kept.strays.map(\.snapshot.startDate)]
        }
        XCTAssertEqual(try days([]), [[day(12), day(13)], [day(9), day(12)], [day(14)]])
        XCTAssertEqual(try days([.init(start: day(12), edited: true)]), [[day(12), day(13)], [day(9)], [day(14)]])
        XCTAssertEqual(try days([.init(start: day(13), edited: false), .init(start: day(14), edited: true)]), [[day(12)], [day(9), day(12)], []])
    }

    private func assertOrder(_ steps: [String], in source: String, after start: String) throws {
        let body = String(source[try XCTUnwrap(source.range(of: start), start).upperBound...])
        var from = body.startIndex
        for step in steps { from = try XCTUnwrap(body.range(of: step, range: from..<body.endIndex), step).upperBound }
    }

    /// EventKit cannot be run in a test, so the two deletes and the store's own calls are read in the
    /// source: the record comes before the error, and is made without what is left.
    func testBothWholeSeriesDeletesGoThroughTheRemoval() throws {
        let manager = SourceScan.strippingComments(try SourcePins.source("EventKit/EventKitManager.swift"))
        try assertOrder(["let left = try removeWholeSeries(event, id: identifier, viaStandIn: resolved.viaStandIn)",
                         "await CalendarUndoManager.shared.record(.deleteEvent(id: removedID, snapshot: snapshot.leavingOut(left)))",
                         "if !left.isEmpty { throw EventKitError.occurrencesLeft(count: left.count) }"], in: manager, after: "func deleteEventSeries(identifier: String)")
        try assertOrder(["let left = try removeWholeSeries(event, id: id, viaStandIn: resolved.viaStandIn)",
                         "if left.isEmpty { successCount += 1 } else { failures.append((id, EventKitError.occurrencesLeftReason(count: left.count))) }",
                         "UndoOperation.deleteEvent(id: removedID, snapshot: snapshot.leavingOut(left))"], in: manager, after: "func deleteEventSeriesBatch(identifiers: [String])")
        try assertOrder(["guard event.hasRecurrenceRules, viaStandIn else {",
                         "event, id: id, listing: try storedEvent(id: id).flatMap { seriesOccurrences(of: $0, id: id) }, notFound: { notFoundError(id: id) },",
                         "remove: { try eventStore.remove($0, span: $1) }, remains: { $0.refresh() })"],
                        in: SourceScan.strippingComments(try SourcePins.source("EventKit/FirstRemainingOccurrence.swift")), after: "func removeWholeSeries(")
    }
}
