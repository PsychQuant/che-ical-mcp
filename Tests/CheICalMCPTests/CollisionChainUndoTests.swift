import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (colliding exception yields; verify r5 row 1): two linked undos on one store. A weekly series of six with a
/// time zone. C, its second occurrence, is retitled; the whole series is then moved one week later, so C's `/RID=`
/// names the moved first slot while C sits at its true slot (day 7). B, its fourth occurrence, is retitled after the
/// move (its slot recorded correctly) and deleted on its own; then the whole series is deleted; then the series'
/// delete is undone, and then B's.
///
/// Verify r6 row 3: B's slot and C's true slot are both missing from the record, so the record cannot say which is C's
/// (the same record arises when C was moved onto B's slot by its own edit and C's own slot was the deleted one). The
/// series' undo is refused: nothing is written and the entry is kept. Once it is given up with `discard_id`, B's own
/// undo writes B back with its edit as a one-off; the series stays deleted. `main` (`SeriesUndoOnMain`) restores the
/// series without C's occurrence, says two occurrences deleted on their own stayed deleted, and writes B back.
///
/// The yielding chain: the same sequence with B edited and not deleted (B recorded at its slot) leaves one candidate,
/// C's: the series' undo brings C back plain and B as a one-off.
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
        var seriesRefusal: String?
        var seriesOutcome: UndoEventOutcome?
        var seriesText: String
        var occurrenceOutcome: UndoEventOutcome?
        var occurrenceText: String
        var calendar: [(day: Int, title: String)]
    }

    private func run(onMain: Bool, zone: TimeZone, deleteB: Bool = true) throws -> Chain {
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
        if deleteB { store.drop(b) }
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
        var seriesRefusal: String?
        var seriesUndone: (text: String, outcome: UndoEventOutcome?, newID: String?) = ("", nil, nil)
        do {
            seriesUndone = onMain ? try SeriesUndoOnMain.recreateDeletedEvent(series, calendar: calendar, in: after)
                                  : try SeriesExceptionsUndo.recreateDeletedEvent(series, calendar: calendar, in: after)
        } catch let refusal as SeriesCollisionUndoRefusal {
            seriesRefusal = refusal.message
        }
        // B's own undo: reached once the series' entry is done (undone, or given up with discard_id after a refusal).
        var occurrenceUndone: (text: String, outcome: UndoEventOutcome?) = ("", nil)
        if deleteB {
            let undone = onMain ? try SeriesUndoOnMain.undoDeleteOccurrence(record, notCarriedOver: [], calendar: calendar, in: after)
                                : try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: calendar, in: after)
            occurrenceUndone = (undone.text, undone.outcome)
        }
        let rows = after.calendarProjection.map { (day: Int(($0.start.timeIntervalSince(moved[0]) / day).rounded()), title: $0.title) }
            .sorted { $0.day < $1.day }
        return Chain(seriesRefusal: seriesRefusal, seriesOutcome: seriesUndone.outcome, seriesText: seriesUndone.text, occurrenceOutcome: occurrenceUndone.outcome,
                     occurrenceText: occurrenceUndone.text, calendar: rows)
    }

    // spec-example: undo-history-discard / #560 with the edited occurrence's own delete recorded the series undo is refused
    func testWithBDeletedTheSeriesUndoIsRefusedAndBIsRecoveredAfterTheDiscard() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone)
            XCTAssertEqual(chain.seriesRefusal, CollisionYield.refusal(.slotNotIdentified, title: "Standup").message, label)
            XCTAssertNil(chain.seriesOutcome, label)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" }, ["21 B edited"], "the series stays deleted, B back with its edit, \(label)")
            XCTAssertEqual(chain.occurrenceOutcome, .occurrenceOneOff(notCarriedOver: []), label)
            XCTAssertTrue(chain.occurrenceText.hasPrefix("Undone: restored the deleted occurrence of 'B edited' as a one-off event"), chain.occurrenceText)

            // `main`: C's slot is gone and the counts are false; B comes back with its edit.
            let main = try run(onMain: true, zone: zone)
            XCTAssertEqual(main.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            XCTAssertEqual(main.seriesOutcome, .seriesWithExceptions(.init(stayedDeleted: 2, oneOffs: 0, firstOccurrenceKeptFromRule: true)), label)
        }
    }

    /// The yielding chain: B edited after the move and not deleted, so only C's slot is missing from the record.
    // spec-example: undo-history-discard / #560 the colliding record yields beside another edited occurrence
    func testWithBKeptOnlyTheCollidingRecordYields() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone, deleteB: false)
            XCTAssertNil(chain.seriesRefusal, label)
            var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 1)
            expected.cameBackWithoutEdit = 1
            XCTAssertEqual(chain.seriesOutcome, .seriesWithExceptions(expected), label)
            XCTAssertTrue(chain.seriesText.hasSuffix(". " + UndoOperation.collisionYieldedNote(1)), chain.seriesText)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "7 Standup", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            let main = try run(onMain: true, zone: zone, deleteB: false)
            XCTAssertFalse(main.calendar.contains { $0.day == 7 }, "main loses C, \(label)")
        }
    }
}
