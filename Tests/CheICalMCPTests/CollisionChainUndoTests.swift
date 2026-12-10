import EventKit
import XCTest
@testable import CheICalMCP

/// #560 (verify r5 row 1; strategy W): two linked undos on one store. A weekly series of six with a time zone. C, its
/// second occurrence, is retitled; the whole series is then moved one week later, so C's `/RID=` names the moved first
/// slot while C sits at its own slot (day 7). B, its fourth occurrence, is retitled after the move (its slot recorded
/// correctly) and deleted on its own; then the whole series is deleted; then the series' delete is undone, and then B's.
///
/// Strategy W: the series' undo writes C back as a one-off with its edit and removes the slots the record does not
/// account for (C's and B's), counting one deleted on its own (B's); B's own undo then finds its slot free (#321) and
/// writes B back with its edit. The calendar ends as it was before B's delete, both edits back. `main`
/// (`SeriesUndoOnMain`) restores the series without C, says two occurrences deleted on their own stayed deleted, and
/// writes B back. With B kept (not deleted), C and B both come back as one-offs from the series' undo.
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
        /// The calendar before B's delete and the series' delete.
        var before: [(day: Int, title: String)]
    }

    private func run(onMain: Bool, zone: TimeZone, deleteB: Bool = true, unfollowedRule: Bool = false) throws -> Chain {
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
        let before = store.events.map { (day: Int(($0.start.timeIntervalSince(moved[0]) / day).rounded()), title: $0.title) }.sorted { $0.day < $1.day }
        if deleteB { store.drop(b) }
        let now = moved[0].addingTimeInterval(-30 * day)
        let exceptions = try XCTUnwrap(onMain ? SeriesUndoOnMain.capture(of: occurrences[0], in: store, now: now)
                                              : SeriesExceptionsUndo.capture(of: occurrences[0], in: store, now: now))
        // A weekly rule on the first Monday of each week of the month is one the undo does not follow (an nth weekday).
        let rule = unfollowedRule
            ? EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.monday, weekNumber: 1)],
                               daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
                               end: EKRecurrenceEnd(occurrenceCount: 6))
            : EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 6))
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
                     occurrenceText: occurrenceUndone.text, calendar: rows, before: before)
    }

    // spec-example: undo-history-discard / #560 the colliding edited occurrence written back and its own delete undone
    func testWithBDeletedBothEditsComeBackAsBefore() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone)
            XCTAssertNil(chain.seriesRefusal, label)
            var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 1, oneOffs: 1)
            expected.firstSlotOneOffs = 1
            XCTAssertEqual(chain.seriesOutcome, .seriesWithExceptions(expected), label)
            XCTAssertTrue(chain.seriesText.contains("1 occurrence(s) deleted on their own earlier stayed deleted, 1 occurrence(s) edited on their own came back as separate one-off events"), chain.seriesText)
            XCTAssertTrue(chain.seriesText.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1)), chain.seriesText)
            XCTAssertEqual(chain.occurrenceOutcome, .occurrenceOneOff(notCarriedOver: []), label)
            XCTAssertTrue(chain.occurrenceText.hasPrefix("Undone: restored the deleted occurrence of 'B edited' as a one-off event"), chain.occurrenceText)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "7 C edited", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" }, chain.before.map { "\($0.day) \($0.title)" }, "as before, \(label)")

            // `main`: C's slot is gone and the counts are false; B comes back with its edit.
            let main = try run(onMain: true, zone: zone)
            XCTAssertEqual(main.calendar.map { "\($0.day) \($0.title)" },
                           ["0 Standup", "14 Standup", "21 B edited", "28 Standup", "35 Standup"], label)
            XCTAssertEqual(main.seriesOutcome, .seriesWithExceptions(.init(stayedDeleted: 2, oneOffs: 0, firstOccurrenceKeptFromRule: true)), label)
        }
    }

    /// Verify r7 row 4: the series' undo refused (here a rule the undo does not follow), nothing written; B's own undo,
    /// reached after the series' entry is given up, writes B back as a one-off with its edit, the series still deleted.
    // spec-example: undo-history-discard / #560 a refused series undo and the occurrence's own undo
    func testWithTheSeriesUndoRefusedBComesBackAloneAsAOneOff() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone, unfollowedRule: true)
            XCTAssertEqual(chain.seriesRefusal, CollisionYield.refusal(.ruleNotFollowed, title: "Standup").message, label)
            XCTAssertNil(chain.seriesOutcome, label)
            XCTAssertEqual(chain.occurrenceOutcome, .occurrenceOneOff(notCarriedOver: []), label)
            XCTAssertTrue(chain.occurrenceText.hasPrefix("Undone: restored the deleted occurrence of 'B edited' as a one-off event"), chain.occurrenceText)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" }, ["21 B edited"], "only B, the series still deleted, \(label)")
        }
    }

    /// B edited and kept: C and B come back as one-offs from the series' undo, nothing counted as deleted.
    // spec-example: undo-history-discard / #560 the colliding record written back beside another edited occurrence
    func testWithBKeptBothComeBackAsOneOffs() throws {
        for zone in zones {
            let label = zone.identifier
            let chain = try run(onMain: false, zone: zone, deleteB: false)
            XCTAssertNil(chain.seriesRefusal, label)
            var expected = SeriesExceptionsRestorer.Outcome(stayedDeleted: 0, oneOffs: 2)
            expected.firstSlotOneOffs = 1
            // Verify r9 row 2: the record holds B too, so the answer hedges its count (here the count is right).
            expected.firstSlotWithOtherEdits = 1
            XCTAssertEqual(chain.seriesOutcome, .seriesWithExceptions(expected), label)
            XCTAssertTrue(chain.seriesText.hasSuffix(". " + UndoOperation.collisionWrittenBackNote(1, withOtherEdits: 1)), chain.seriesText)
            XCTAssertEqual(chain.calendar.map { "\($0.day) \($0.title)" }, chain.before.map { "\($0.day) \($0.title)" }, "as before, \(label)")
            let main = try run(onMain: true, zone: zone, deleteB: false)
            XCTAssertFalse(main.calendar.contains { $0.day == 7 }, "main loses C, \(label)")
        }
    }
}
