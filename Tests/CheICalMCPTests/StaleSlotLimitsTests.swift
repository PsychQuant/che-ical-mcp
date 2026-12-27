import EventKit
import XCTest
@testable import CheICalMCP

/// #660 verify round 3, the maintainer's decision of 2026-12-10: condition 2 (a whole number of days at the
/// same wall-clock time) is removed. Where #321's check finds the recorded slot held, a record of an
/// occurrence edited on its own is refused unless an occurrence that follows the series' rule starts at its
/// start. The shapes round 2 left as stated limits, the two shapes of verify round 3 and the daylight-saving
/// cases are refused now; an undo with no series move still writes the occurrence back, its slot not held.
/// Store-level, on the in-memory store.
final class StaleSlotLimitsTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]
    private let series = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")

    private func rid(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }

    /// Daily slots at `hour`:`minute` in `zone` from `day` (wall-clock days, as the rule gives them).
    private func slots(from day: DateComponents, hour: Int = 6, minute: Int = 0, count: Int, in zone: TimeZone) -> [Date] {
        let calendar = Calendar.gregorian(in: zone)
        var start = day
        start.hour = hour
        start.minute = minute
        let first = calendar.date(from: start)!
        return (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first)! }
    }

    /// The series moved `by` slots later (it runs on `all[by...]`), without the occurrence whose original slot
    /// was `all[original]`: it was edited on its own before the move, so its `/RID=` reads `all[original]`,
    /// and it has been deleted; its record starts at `start`. Returns the store and the record.
    private func movedSeries(_ all: [Date], by: Int = 1, original: Int = 1, start: Date, zone: TimeZone,
                             allDay: Bool = false) throws -> (FakeSeriesExceptionsStore, EventSnapshot) {
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: Array(all[by...]))
        store.drop(occurrences[original])
        let stale = all[original]
        let ridSlot: Date
        if allDay {
            // An all-day `/RID=` carries the date at 00:00 UTC (#543); `ruleSlot` reads it on the zone's day.
            let day = Calendar.gregorian(in: zone).dateComponents([.year, .month, .day], from: stale)
            ridSlot = Calendar.gregorian(in: TimeZone(identifier: "UTC")!).date(from: day)!
        } else {
            ridSlot = stale
        }
        let origin = try XCTUnwrap(OccurrenceOrigin.of(eventIdentifier: "S" + rid(ridSlot), externalIdentifier: "X-S" + rid(ridSlot),
                                                       occurrenceDate: start, isAllDay: allDay, isDetached: true, zone: zone))
        XCTAssertTrue(UndoPostState.sameInstant(origin.slot, stale), "the stale /RID= reads a slot of the moved series")
        XCTAssertTrue(store.events.contains { UndoPostState.sameInstant($0.start, stale) }, "that slot is held")
        let record = allDay
            ? UndoSnapshotFixtures.event(title: "Edited", startDate: start, allDay: true).withOccurrenceOrigin(origin)
            : UndoSnapshotFixtures.event(title: "Edited", startDate: start, timeZone: zone).withOccurrenceOrigin(origin)
        return (store, record)
    }

    private func assertRefusedWritingNothing(_ store: FakeSeriesExceptionsStore, _ record: EventSnapshot, _ label: String,
                                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store),
                             label, file: file, line: line) { error in
            XCTAssertFalse(error is UnrecoverableUndoError, "the entry is kept, \(label)", file: file, line: line)
            XCTAssertTrue(error.localizedDescription.contains("cannot decide"), "\(label): \(error.localizedDescription)", file: file, line: line)
        }
        XCTAssertFalse(store.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(label): \(store.log)", file: file, line: line)
    }

    /// Verify round 3, row 1 (only measured behaviour): an occurrence retitled, the whole series moved one day
    /// (#560: the retitled occurrence follows, its `/RID=` stays), then the occurrence moved two hours within
    /// its day through its own identifier (its `/RID=` is kept, #428, #532), deleted by its own identifier.
    /// Round 2's condition 2 was false here (two hours off the day grid) and gave the held answer of `main`.
    // spec-example: undo-history-discard / #660 an occurrence retitled, carried by a whole-series move and then moved within its day is refused
    func testAnOccurrenceRetitledThenMovedWithinItsDayAfterAWholeSeriesMoveIsRefused() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 7, in: zone)
            let (store, record) = try movedSeries(all, start: all[2].addingTimeInterval(7_200), zone: zone)
            assertRefusedWritingNothing(store, record, zone.identifier)
        }
    }

    /// Round 2's limit (b), the other order: an occurrence moved two hours within its day on its own, then the
    /// whole series moved by whole periods (here two days, so the stale slot is the moved series' second;
    /// unmeasured whether such an occurrence follows the move). Refused now.
    // spec-example: undo-history-discard / #660 an occurrence moved within its day before a whole-series move is refused
    func testAnOccurrenceMovedWithinItsDayBeforeAWholeSeriesMoveIsRefused() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 9, in: zone)
            let (store, record) = try movedSeries(all, by: 2, original: 3, start: all[5].addingTimeInterval(7_200), zone: zone)
            assertRefusedWritingNothing(store, record, zone.identifier)
        }
    }

    /// Verify round 3, row 2: a daily 02:30 Los Angeles series moved one day, its occurrence of 2027-03-13 (the
    /// moved series' first slot) carried to 2027-03-14, where 02:30 does not exist: one wall-clock day later is
    /// 03:30. Refused (round 2 compared the clock and gave the held answer).
    // spec-example: undo-history-discard / #660 a move by one day into a spring-forward gap is refused
    func testAWallClockMoveIntoASpringForwardGapIsRefused() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let all = slots(from: DateComponents(year: 2027, month: 3, day: 12), hour: 2, minute: 30, count: 7, in: la)
        XCTAssertEqual(Calendar.gregorian(in: la).component(.hour, from: all[2]), 3, "2027-03-14 has no 02:30")
        let (store, record) = try movedSeries(all, start: all[2], zone: la)
        assertRefusedWritingNothing(store, record, "into the gap")
    }

    /// Verify round 3, row 2: all-day in America/Havana, where 2028-03-12 has no midnight (its day starts at
    /// 01:00). The stale slot is that day's start, the occurrence's start the next day's midnight. Refused.
    // spec-example: undo-history-discard / #660 an all-day move from a day with no midnight is refused
    func testAnAllDayMoveFromADayWithNoMidnightIsRefused() throws {
        let havana = TimeZone(identifier: "America/Havana")!
        let calendar = Calendar.gregorian(in: havana)
        let first = calendar.date(from: DateComponents(year: 2028, month: 3, day: 11))!
        let all = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: first)! }
        XCTAssertEqual(calendar.component(.hour, from: all[1]), 1, "2028-03-12 starts at 01:00")
        let (store, record) = try movedSeries(all, start: all[2], zone: havana, allDay: true)
        assertRefusedWritingNothing(store, record, "Havana")
    }

    /// A daily series moved one day across the spring-forward change (Los Angeles, 2027-03-14; the start is 23
    /// hours after the slot, the same wall-clock time). Refused.
    // spec-example: undo-history-discard / #660 a move by one day across a daylight-saving change is refused
    func testAWallClockMoveAcrossASpringForwardIsRefused() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let all = slots(from: DateComponents(year: 2027, month: 3, day: 12), count: 7, in: la)
        XCTAssertEqual(all[2].timeIntervalSince(all[1]), 82_800, "slot 1 is 2027-03-13, slot 2 the day of the change")
        let (store, record) = try movedSeries(all, start: all[2], zone: la)
        assertRefusedWritingNothing(store, record, "across the change")
        // New Zealand's spring-forward change of 2027-09-26 at 12:30: 23 hours, one UTC day, two local days.
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        let nz = slots(from: DateComponents(year: 2027, month: 9, day: 24), hour: 12, minute: 30, count: 7, in: auckland)
        XCTAssertEqual(nz[2].timeIntervalSince(nz[1]), 82_800)
        let (nzStore, nzRecord) = try movedSeries(nz, start: nz[2], zone: auckland)
        assertRefusedWritingNothing(nzStore, nzRecord, "Auckland")
    }

    /// Round 2's limit (d): a store that moved the occurrence by a fixed 86,400 seconds across the change
    /// (unmeasured). Its start is an hour off the slot's wall-clock time; refused now.
    // spec-example: undo-history-discard / #660 a fixed-seconds shift across a daylight-saving change is refused
    func testAFixedSecondsShiftAcrossASpringForwardIsRefused() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let all = slots(from: DateComponents(year: 2027, month: 3, day: 12), count: 7, in: la)
        let (store, record) = try movedSeries(all, start: all[1].addingTimeInterval(86_400), zone: la)
        assertRefusedWritingNothing(store, record, "fixed seconds")
    }

    /// An all-day record has no zone; its start and its recorded slot are at the host's midnight. Refused, run
    /// in whatever zone the suite runs in.
    // spec-example: undo-history-discard / #660 an all-day stale shape is refused
    func testAnAllDayStaleShapeIsRefused() throws {
        let host = TimeZone.current
        let calendar = Calendar.gregorian(in: host)
        let first = calendar.date(from: DateComponents(year: 2027, month: 3, day: 1))!
        let all = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: first)! }
        let (store, record) = try movedSeries(all, start: all[2], zone: host, allDay: true)
        XCTAssertNil(record.timeZone, "an all-day record carries no zone")
        assertRefusedWritingNothing(store, record, "all-day, \(host.identifier)")
    }

    /// The repeated hour of a fall-back change (Los Angeles, 2027-11-07): an occurrence moved one hour within
    /// its day, 01:30 PDT to 01:30 PST, its slot held by a plain occurrence and none at its start. Round 2
    /// gave it the held answer (the same calendar day); with condition 2 removed it is refused like any
    /// occurrence edited on its own whose start no occurrence that follows the rule holds (the accepted cost).
    // spec-example: undo-history-discard / #660 an in-day move in the repeated hour of a fall-back change is refused
    func testAnInDayMoveInTheRepeatedHourOfAFallBackIsRefused() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let calendar = Calendar.gregorian(in: la)
        let slot = calendar.date(from: DateComponents(year: 2027, month: 11, day: 7, hour: 1, minute: 30))!
        let start = slot.addingTimeInterval(3_600)
        XCTAssertEqual(calendar.dateComponents([.day, .hour, .minute], from: start), calendar.dateComponents([.day, .hour, .minute], from: slot),
                       "the same wall-clock time on the same day: 01:30 PDT, then 01:30 PST")
        let store = FakeSeriesExceptionsStore()
        store.zone = la
        store.addSeries(id: "S", calendar: "C", title: "Standup", slots: [slot.addingTimeInterval(-86_400), slot, slot.addingTimeInterval(86_400 + 3_600)])
        let record = UndoSnapshotFixtures.event(title: "Edited", startDate: start, timeZone: la)
            .withOccurrenceOrigin(OccurrenceOrigin(series: series, slot: slot, edited: true))
        assertRefusedWritingNothing(store, record, "repeated hour")
    }

    /// The common path is untouched: with no series move, an occurrence edited on its own (in place, or moved
    /// two hours or two days) and deleted by its own identifier leaves its recorded slot empty, so #321's
    /// check finds it not held and the undo writes it back as a one-off event, as on `main`.
    // spec-example: undo-history-discard / #660 an undo with no series move writes the occurrence back
    func testAnUndoWithNoSeriesMoveWritesTheOccurrenceBack() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 6, in: zone)
            for (label, offset) in [("in place", 0.0), ("two hours", 7_200.0), ("two days", 172_800.0)] {
                let store = FakeSeriesExceptionsStore()
                store.zone = zone
                let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: all)
                store.drop(occurrences[1])
                let record = UndoSnapshotFixtures.event(title: "Edited", startDate: all[1].addingTimeInterval(offset), timeZone: zone)
                    .withOccurrenceOrigin(OccurrenceOrigin(series: series, slot: all[1], edited: true))
                let undone = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store)
                XCTAssertEqual(undone.outcome, .occurrenceOneOff(notCarriedOver: []), "\(label), \(zone.identifier)")
                XCTAssertTrue(store.log.contains { $0.hasPrefix("save") }, "\(label), \(zone.identifier): \(store.log)")
            }
        }
    }

    /// #679: the state after the move was measured on iCloud (a deletion on its own does not go with a whole-series move,
    /// every occurrence is there afterwards); it is built in memory here, and the undo was run only here. The record is
    /// not of an edited occurrence and its slot is held, so the answer is the held one, and it is right.
    // spec-example: undo-history-discard / #679 a deletion before a whole-series move is answered as already restored
    func testADeletionBeforeAWholeSeriesMoveIsAnsweredAsAlreadyRestored() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 7, in: zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            store.addSeries(id: "S", calendar: "C", title: "Standup", slots: Array(all[1...]))
            let record = UndoSnapshotFixtures.event(title: "Standup", startDate: all[2], timeZone: zone)
                .withOccurrenceOrigin(OccurrenceOrigin(series: series, slot: all[2], edited: false))
            let undone = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store)
            XCTAssertEqual(undone.outcome, .occurrenceAlreadyHeld, zone.identifier)
            XCTAssertFalse(store.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(zone.identifier): \(store.log)")
        }
    }

    /// #679, the known limit: an occurrence moved back one period on its own (its `/RID=` keeps the third slot, its start
    /// is the second), then the series moved one period later. The state after the move was measured on iCloud; it is
    /// built in memory here, and the undo was run only here. The recorded slot is held and a plain occurrence starts at
    /// its start, so the answer is the held one although the day the occurrence belongs to is empty.
    // spec-example: undo-history-discard / #679 an occurrence moved back before a whole-series move is answered as already restored, a known limit
    func testAnOccurrenceMovedBackBeforeAWholeSeriesMoveIsAnsweredAsAlreadyRestored() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 7, in: zone)
            let (store, record) = try movedSeries(all, original: 2, start: all[1], zone: zone)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            XCTAssertFalse(store.events.contains { calendar.isDate($0.start, inSameDayAs: all[3]) }, "its own day is empty")
            let undone = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store)
            XCTAssertEqual(undone.outcome, .editedOccurrenceAlreadyHeld, zone.identifier)
            XCTAssertFalse(store.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(zone.identifier): \(store.log)")
        }
    }

    /// The accepted cost's second shape (verify round 4, row 3; decision 7575190858): an occurrence edited in
    /// place (its start on its slot) and deleted on its own, its series deleted and brought back from the rules
    /// alone, and the occurrence at that slot then edited again, so it carries `/RID=` and is not plain. Refused,
    /// where `main`'s held answer was right; nothing written, the entry kept.
    // spec-example: undo-history-discard / #660 an occurrence edited in place whose slot came back and was edited again is refused, the accepted cost
    func testAnOccurrenceEditedInPlaceWhoseSlotCameBackAndWasEditedAgainIsRefused() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 5, in: zone)
            let store = FakeSeriesExceptionsStore()
            store.zone = zone
            let occurrences = store.addSeries(id: "R", calendar: "C", title: "Standup", slots: all)
            store.noteRecreation(of: series, as: .init(eventIdentifier: "R", externalIdentifier: "X-R"))
            let again = occurrences[2]
            again.id = "R" + rid(all[2])
            again.external = "X-R" + rid(all[2])
            again.detached = true
            again.title = "Edited again"
            let record = UndoSnapshotFixtures.event(title: "Edited", startDate: all[2], timeZone: zone)
                .withOccurrenceOrigin(OccurrenceOrigin(series: series, slot: all[2], edited: true))
            assertRefusedWritingNothing(store, record, zone.identifier)
        }
    }
}
