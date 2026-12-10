import EventKit
import XCTest
@testable import CheICalMCP

/// #660 verify round 2: where the rule answers as `main` did though the recorded slot may be stale (the
/// stated limits, the maintainer's decision 2026-12-10), and what condition 2 does across a daylight-saving
/// change and for an all-day record. Store-level, on the in-memory store. The limits are pinned as observed:
/// a test here going red means the answer changed, and the limits in the texts have to change with it.
final class StaleSlotLimitsTests: XCTestCase {
    private let zones = [TimeZone(identifier: "Asia/Taipei")!, TimeZone(identifier: "America/Los_Angeles")!, TimeZone(identifier: "UTC")!]
    private let series = UndoPostState.OccurrenceIDs(eventIdentifier: "S", externalIdentifier: "X-S")

    private func rid(_ slot: Date) -> String { "/RID=\(Int(slot.timeIntervalSinceReferenceDate))" }

    /// Daily 06:00 slots in `zone` from `day` (wall-clock days, as the rule gives them).
    private func slots(from day: DateComponents, count: Int, in zone: TimeZone) -> [Date] {
        let calendar = Calendar.gregorian(in: zone)
        var start = day
        start.hour = 6
        let first = calendar.date(from: start)!
        return (0..<count).map { calendar.date(byAdding: .day, value: $0, to: first)! }
    }

    /// The moved series (slots 1…6 of `all`, the series moved one day later) without the occurrence on
    /// slot 2, which was edited on its own before the move and has been deleted; its record starts at
    /// `start`, its `/RID=` reads slot 1. Returns the store and the record.
    private func movedSeries(_ all: [Date], start: Date, zone: TimeZone, allDay: Bool = false) throws -> (FakeSeriesExceptionsStore, EventSnapshot) {
        let store = FakeSeriesExceptionsStore()
        store.zone = zone
        let occurrences = store.addSeries(id: "S", calendar: "C", title: "Standup", slots: Array(all[1...6]))
        store.drop(occurrences[1])
        let ridSlot: Date
        if allDay {
            // An all-day `/RID=` carries the date at 00:00 UTC (#543); `ruleSlot` reads it on the host's day.
            let day = Calendar.gregorian(in: zone).dateComponents([.year, .month, .day], from: all[1])
            ridSlot = Calendar.gregorian(in: TimeZone(identifier: "UTC")!).date(from: day)!
        } else {
            ridSlot = all[1]
        }
        let origin = try XCTUnwrap(OccurrenceOrigin.of(eventIdentifier: "S" + rid(ridSlot), externalIdentifier: "X-S" + rid(ridSlot),
                                                       occurrenceDate: start, isAllDay: allDay, isDetached: true, zone: zone))
        XCTAssertTrue(UndoPostState.sameInstant(origin.slot, all[1]), "the stale /RID= reads the moved series' first slot")
        let record = allDay
            ? UndoSnapshotFixtures.event(title: "Edited", startDate: start, allDay: true).withOccurrenceOrigin(origin)
            : UndoSnapshotFixtures.event(title: "Edited", startDate: start, timeZone: zone).withOccurrenceOrigin(origin)
        return (store, record)
    }

    private func assertRefusedWritingNothing(_ body: () throws -> Void, store: FakeSeriesExceptionsStore, _ label: String,
                                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try body(), label, file: file, line: line) { error in
            XCTAssertFalse(error is UnrecoverableUndoError, "the entry is kept, \(label)", file: file, line: line)
            XCTAssertTrue(error.localizedDescription.contains("cannot decide"), "\(label): \(error.localizedDescription)", file: file, line: line)
        }
        XCTAssertFalse(store.log.contains { $0.hasPrefix("save") || $0.hasPrefix("remove") }, "\(label): \(store.log)", file: file, line: line)
    }

    /// Limit (b), verify round 2 row 1: an occurrence moved two hours within its day on its own, then the
    /// whole series moved one day later, then the occurrence deleted by its own identifier. If it follows
    /// the move (unmeasured for an occurrence with an edited time; #560 measured a retitled one), its
    /// `/RID=` reads the moved series' first slot, held by a plain occurrence, and its start is two hours
    /// off that slot's day grid: condition 2 is false and the held answer of `main` stands, though the
    /// occurrence's own day is empty. Pinned as observed, not as right (#679).
    // spec-example: undo-history-discard / #660 an occurrence moved within its day before a whole-series move keeps the held answer, a stated limit
    func testAnOccurrenceMovedWithinItsDayBeforeAWholeSeriesMoveKeepsTheHeldAnswer() throws {
        for zone in zones {
            let all = slots(from: DateComponents(year: 2027, month: 3, day: 1), count: 7, in: zone)
            let (store, record) = try movedSeries(all, start: all[2].addingTimeInterval(7_200), zone: zone)
            XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store).outcome,
                           .editedOccurrenceAlreadyHeld, zone.identifier)
            XCTAssertFalse(store.events.contains { UndoPostState.sameInstant($0.start, record.startDate) }, "its own day stays empty, \(zone.identifier)")
        }
    }

    /// Condition 2 reads wall-clock times in the record's zone: a daily series moved one day across the
    /// spring-forward change (Los Angeles, 2027-03-14; the start is 23 hours after the slot) is the stale
    /// shape and is refused.
    // spec-example: undo-history-discard / #660 a move by one day across a daylight-saving change is refused
    func testAWallClockMoveAcrossASpringForwardIsRefused() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let all = slots(from: DateComponents(year: 2027, month: 3, day: 12), count: 7, in: la)
        XCTAssertEqual(all[2].timeIntervalSince(all[1]), 82_800, "slot 1 is 2027-03-13, slot 2 the day of the change")
        let (store, record) = try movedSeries(all, start: all[2], zone: la)
        assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store) },
                                    store: store, "across the change")
    }

    /// Limit (d): a store that moved the occurrence by a fixed 86,400 seconds across the change (unmeasured;
    /// #560 measured Asia/Taipei, which has no daylight saving) leaves its start an hour off the slot's
    /// wall-clock time: condition 2 is false and the held answer of `main` stands. Pinned as observed.
    // spec-example: undo-history-discard / #660 a fixed-seconds shift across a daylight-saving change keeps the held answer, a stated limit
    func testAFixedSecondsShiftAcrossASpringForwardKeepsTheHeldAnswer() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let all = slots(from: DateComponents(year: 2027, month: 3, day: 12), count: 7, in: la)
        let (store, record) = try movedSeries(all, start: all[1].addingTimeInterval(86_400), zone: la)
        XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store).outcome,
                       .editedOccurrenceAlreadyHeld)
    }

    /// An all-day record has no zone; its start and its recorded slot (an all-day `/RID=` read on the host's
    /// day) are both at the host's midnight, so the stale all-day shape is refused like a timed one. Run in
    /// whatever zone the suite runs in.
    // spec-example: undo-history-discard / #660 an all-day stale shape is refused
    func testAnAllDayStaleShapeIsRefused() throws {
        let host = TimeZone.current
        let calendar = Calendar.gregorian(in: host)
        let first = calendar.date(from: DateComponents(year: 2027, month: 3, day: 1))!
        let all = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: first)! }
        let (store, record) = try movedSeries(all, start: all[2], zone: host, allDay: true)
        XCTAssertNil(record.timeZone, "an all-day record carries no zone")
        assertRefusedWritingNothing({ _ = try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store) },
                                    store: store, "all-day, \(host.identifier)")
    }

    /// Verify round 2, row 11 (the coordinator's decision 2026-12-10): in the repeated hour of a fall-back
    /// change an occurrence moved one hour within its day reads the same hour, minute and second as its
    /// slot. It is not a whole number of days from it, so condition 2 is false and the held answer stands,
    /// as for any in-day move (Los Angeles, 2027-11-07 01:30 PDT to 01:30 PST, the slot held by a plain
    /// occurrence, none at the start).
    func testAnInDayMoveInTheRepeatedHourOfAFallBackKeepsTheHeldAnswer() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let calendar = Calendar.gregorian(in: la)
        let slot = calendar.date(from: DateComponents(year: 2027, month: 11, day: 7, hour: 1, minute: 30))!
        let start = slot.addingTimeInterval(3_600)
        XCTAssertEqual(calendar.dateComponents([.day, .hour, .minute], from: start), calendar.dateComponents([.day, .hour, .minute], from: slot),
                       "the same wall-clock time on the same day: 01:30 PDT, then 01:30 PST")
        let origin = OccurrenceOrigin(series: series, slot: slot, edited: true)
        XCTAssertFalse(StaleSlotCheck.mayBeStale(origin, recordedStart: start, zone: la), "an in-day move, not a whole number of days")
        let store = FakeSeriesExceptionsStore()
        store.zone = la
        store.addSeries(id: "S", calendar: "C", title: "Standup", slots: [slot.addingTimeInterval(-86_400), slot, slot.addingTimeInterval(86_400 + 3_600)])
        let record = UndoSnapshotFixtures.event(title: "Edited", startDate: start, timeZone: la).withOccurrenceOrigin(origin)
        XCTAssertEqual(try SeriesExceptionsUndo.undoDeleteOccurrence(record, notCarriedOver: [], calendar: "C", in: store).outcome,
                       .editedOccurrenceAlreadyHeld)

        // The day is read in the record's zone, not in UTC. Across New Zealand's spring-forward change of
        // 2027-09-26 a move by one local day at 12:30 is 23 hours, both instants on 2027-09-25 in UTC: a whole
        // number of days in the record's zone, so stale.
        let auckland = TimeZone(identifier: "Pacific/Auckland")!
        let local = Calendar.gregorian(in: auckland)
        let before = local.date(from: DateComponents(year: 2027, month: 9, day: 25, hour: 12, minute: 30))!
        let after = local.date(from: DateComponents(year: 2027, month: 9, day: 26, hour: 12, minute: 30))!
        XCTAssertEqual(after.timeIntervalSince(before), 82_800)
        XCTAssertTrue(Calendar.gregorian(in: TimeZone(identifier: "UTC")!).isDate(after, inSameDayAs: before), "one UTC day")
        XCTAssertTrue(StaleSlotCheck.mayBeStale(OccurrenceOrigin(series: series, slot: before, edited: true), recordedStart: after, zone: auckland),
                      "two local days: the stale shape")
    }
}
