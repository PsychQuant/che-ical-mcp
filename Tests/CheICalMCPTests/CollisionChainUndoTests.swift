import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (colliding exception yields; verify r5 row 1): two linked undos on one store. A weekly series of six with a
/// time zone. C, its second occurrence, is retitled; the whole series is then moved one week later, so C's `/RID=`
/// names the moved first slot while C sits at its true slot (day 7). B, its fourth occurrence, is retitled after the
/// move (its slot recorded correctly) and deleted on its own; then the whole series is deleted; then the series'
/// delete is undone, and then B's. Only C's record yields: C comes back plain at its true slot without its edit, B's
/// slot stays deleted and is counted, and B's own undo writes B back with its edit. `main` (`SeriesUndoOnMain`) loses
/// C's occurrence and says two occurrences deleted on their own stayed deleted.
final class CollisionChainUndoTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]

    private func rid(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }
    private func edit(_ occurrence: FakeSeriesExceptionsStore.Event, rid: String, title: String) {
        occurrence.id = "S" + rid
        occurrence.external = "X-S" + rid
        occurrence.detached = true
        occurrence.hasRules = false
        occurrence.title = title
    }
    /// Weekly 10:00 local slots in `zone` from 2027-03-01, by calendar day (an offset change keeps the wall time).
    private func weekly(_ count: Int, in zone: TimeZone) -> [Date] {
        let first = Calendar.gregorian(in: zone).date(from: DateComponents(year: 2027, month: 3, day: 1, hour: 10))!
        return (0..<count).map { Calendar.gregorian(in: zone).date(byAdding: .day, value: 7 * $0, to: first)! }
    }

    struct Chain {
        var seriesOutcome: UndoEventOutcome?
        var seriesText: String
        var occurrenceOutcome: UndoEventOutcome
        var occurrenceText: String
        var calendar: [(day: Int, title: String)]
    }

    private func run(onMain: Bool, zone: TimeZone) throws -> Chain {
        let all = weekly(7, in: zone)
        let original = Array(all[0..<6]), moved = Array(all[1..<7])
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: original)
        edit(occurrences[1], rid: rid(original[1]), title: "C edited")
        for (index, occurrence) in occurrences.enumerated() {
            occurrence.start = moved[index]
            if !occurrence.detached { occurrence.occurrenceDate = moved[index] }
        }
        edit(occurrences[3], rid: rid(moved[3]), title: "B edited")
        let b = occurrences[3]
        let origin = try XCTUnwrap(OccurrenceOrigin.of(eventIdentifier: b.id, externalIdentifier: b.external,
                                                       occurrenceDate: b.occurrenceDate, isAllDay: false, isDetached: true, zone: zone))
        let record = UndoSnapshotFixtures.event(title: b.title, startDate: b.start).withOccurrenceOrigin(origin)
        store.drop(b)
        let now = moved[0].addingTimeInterval(-30 * day)
        let exceptions = try XCTUnwrap(onMain ? SeriesUndoOnMain.capture(of: occurrences[0], in: store, now: now)
                                              : SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: now))
        let rule = EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
        let series = UndoSnapshotFixtures.event(title: "Standup", startDate: moved[0], recurrence: rule, timeZone: zone)
            .withExceptions(exceptions).withSeriesIdentity(.init(eventIdentifier: "S", externalIdentifier: "X-S"))
        let after = FakeSeriesExceptionsStore()
        after.zone = zone
        after.seriesSlots = moved
        let calendar = series.calendarIdentifier
        let seriesUndone = onMain ? try SeriesUndoOnMain.recreateDeletedEvent(series, calendar: calendar, in: after)
                                  : try SeriesExceptionsUndo.recreateDeletedEvent(series, calendar: calendar, in: after)
        let occurrenceUndone = onMain ? try SeriesUndoOnMain.undoDeleteOccurrence(record, notCarriedOver: [], calendar: calendar, in: after)
                                      : try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: calendar, in: after)
        let rows = after.calendarProjection.map { (day: Int(($0.start.timeIntervalSince(moved[0]) / day).rounded()), title: $0.title) }
            .sorted { $0.day < $1.day }
        return Chain(seriesOutcome: seriesUndone.outcome, seriesText: seriesUndone.text, occurrenceOutcome: occurrenceUndone.outcome,
                     occurrenceText: occurrenceUndone.text, calendar: rows)
    }

    // spec-example: undo-history-discard / #560 the colliding edited occurrence restored and its own delete undone
    func testOnlyTheCollidingExceptionYieldsAndBIsRecoveredByItsOwnUndo() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "7 Standup", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 0)
            expected.cameBackWithoutEdit = 1
            XCTAssertEqual(chain.seriesOutcome, .seriesWithExceptions(expected), label)
            XCTAssertTrue(chain.seriesText.contains("1 occurrence(s) deleted on their own earlier stayed deleted, 0 occurrence(s) edited on their own came back as separate one-off events"), chain.seriesText)
            XCTAssertTrue(chain.seriesText.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), chain.seriesText)
            XCTAssertFalse(chain.seriesText.contains("first occurrence was edited or deleted on its own"), chain.seriesText)
            XCTAssertEqual(chain.occurrenceOutcome, .occurrenceOneOff(notCarriedOver: []), label)
            XCTAssertTrue(chain.occurrenceText.hasPrefix("Undone: restored the deleted occurrence of 'B edited' as a one-off event"), chain.occurrenceText)

            // `main`: C's slot is gone and the counts are false; B comes back with its edit.
            let main = try run(onMain: true, zone: zone)
            XCTAssertEqual(main.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            XCTAssertEqual(main.seriesOutcome, .seriesWithExceptions(.init(stayedDeleted: 2, oneOffs: 0, firstOccurrenceKeptFromRule: true)), label)
            // Beside `main`, the only difference in the calendar is C's slot, back plain.
            XCTAssertEqual(Set(chain.calendar.map { "\($0.day) \($0.title)" }).subtracting(main.calendar.map { "\($0.day) \($0.title)" }), ["7 Standup"], label)
            XCTAssertTrue(Set(main.calendar.map { "\($0.day) \($0.title)" }).isSubset(of: chain.calendar.map { "\($0.day) \($0.title)" }), label)
        }
    }
}
