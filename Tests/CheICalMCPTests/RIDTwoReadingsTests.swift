import EventKit
import XCTest
@testable import CheICalMCP

/// #557, #569: the `/RID=` digits of a timed occurrence edited on its own are an instant when it was first
/// edited while its series had a time zone, and the slot's wall-clock time written as UTC when it had none
/// (#539, iCloud); one series can hold both (#539 R2), so the reading cannot be chosen. Each reader that
/// took the instant reading only now refuses where the readings could disagree: the day, rule-end and
/// `occurrence_date` checks accept only what both readings accept, and the create-undo check adds the
/// series' time of day to the instant comparison. Every zone is a parameter or
/// set on the event, so these answer the same in every process zone (`TZ`).
///
/// Each reader is also compared with a copy of `main`'s decision on a grid of hosts, digit kinds and
/// starts: what the reader accepts now is a subset of what `main` accepted, and equal where the series
/// keeps its time zone and the digits are an instant.
final class RIDTwoReadingsTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
    private var hosts: [TimeZone] {
        ["Asia/Taipei", "America/Los_Angeles", "Pacific/Kiritimati", "Etc/GMT+12", "Asia/Kathmandu", "UTC"].map { TimeZone(identifier: $0)! }
    }
    private var store: EKEventStore { SharedTestStore.store }

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ zone: TimeZone, minute: Int = 0) -> Date {
        Calendar.gregorian(in: zone).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The digits iCloud writes for a slot: the instant, or its wall-clock time in `zone` written as UTC.
    private func digits(slot: Date, wallClockIn zone: TimeZone?) -> Date {
        guard let zone else { return slot }
        let wall = Calendar.gregorian(in: zone).dateComponents([.year, .month, .day, .hour, .minute, .second], from: slot)
        return Calendar.gregorian(in: utc).date(from: wall)!
    }

    private func identifier(_ rid: Date) -> String { "SERIES-557/RID=\(Int(rid.timeIntervalSinceReferenceDate))" }

    // MARK: - The wall-clock reading

    // spec-example: rid-two-readings / the wall-clock reading of the digits
    func testTheWallClockReadingIsTheDigitsCivilTimeInTheZone() {
        let rid = at(2026, 12, 28, 20, utc)
        XCTAssertEqual(UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: taipei), at(2026, 12, 28, 20, taipei))
        XCTAssertEqual(UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: losAngeles), at(2026, 12, 28, 20, losAngeles))
        XCTAssertNil(UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: utc), "one reading at offset 0")
        XCTAssertNil(UndoPostState.wallClockReading(ofRID: at(2027, 1, 11, 0, utc), isAllDay: true, zone: taipei), "all-day: ruleSlot's")
        // London in winter is at offset 0: one reading; in summer two.
        let london = TimeZone(identifier: "Europe/London")!
        XCTAssertNil(UndoPostState.wallClockReading(ofRID: at(2027, 1, 11, 9, utc), isAllDay: false, zone: london))
        XCTAssertEqual(UndoPostState.wallClockReading(ofRID: at(2027, 7, 12, 9, utc), isAllDay: false, zone: london), at(2027, 7, 12, 9, london))
    }

    /// A wall-clock time the zone skips (Los Angeles, 2027-03-14 02:30) still gives a value.
    func testASkippedWallClockTimeStillGivesAValue() {
        let rid = at(2027, 3, 14, 2, utc, minute: 30)
        let wall = UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: losAngeles)
        XCTAssertNotNil(wall)
        XCTAssertNotEqual(wall, rid)
    }

    // MARK: - Reader 1: the create-undo scan (`differsFromSeries`)

    private func event(start: Date, zone: TimeZone?, title: String = "Gym") -> EventSnapshot {
        let event = EKEvent(eventStore: store)
        event.title = title
        event.timeZone = zone
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        return EventSnapshot(from: event, includeRecurrence: false)
    }

    private func differs(start: Date, rid: Date, fromRID: Bool = true, seriesStart: Date, zone: TimeZone?, host: TimeZone) -> Bool {
        UndoPostState.differsFromSeries(.init(slot: rid, event: event(start: start, zone: zone), slotFromRID: fromRID),
                                        series: .init(slot: nil, event: event(start: seriesStart, zone: zone)), zone: host)
    }

    // spec-example: rid-two-readings / an occurrence moved by the host's offset is counted
    func testAnOccurrenceMovedByTheHostsOffsetOntoTheInstantReadingIsCounted() {
        // Weekly at 09:00 Taipei from 2027-02-11. The occurrence of 2027-02-25 was edited while the series
        // had no zone (wall-clock digits, 09:00Z), then moved by +8 hours to 17:00 Taipei, the instant of those
        // digits. The series has its zone again (the only shape the #236 guard lets through).
        let slot = at(2027, 2, 25, 9, taipei), seriesStart = at(2027, 2, 11, 9, taipei)
        let rid = digits(slot: slot, wallClockIn: taipei)
        let moved = slot.addingTimeInterval(8 * 3600)
        XCTAssertEqual(moved, rid, "precondition: the move lands on the instant reading")
        XCTAssertTrue(UndoPostState.onItsSlot(start: moved, slot: rid, slotFromRID: true, allDay: false, zone: taipei),
                      "main's comparison takes it as on its slot")
        XCTAssertTrue(differs(start: moved, rid: rid, seriesStart: seriesStart, zone: taipei, host: taipei))
        // With no zone (series and occurrence floating), the same.
        XCTAssertTrue(differs(start: moved, rid: rid, seriesStart: seriesStart, zone: nil, host: taipei))
    }

    // spec-example: rid-two-readings / an occurrence at its slot with instant digits
    func testAnOccurrenceAtItsSlotWithInstantDigitsIsNotCounted() {
        let slot = at(2027, 2, 25, 9, taipei), seriesStart = at(2027, 2, 11, 9, taipei)
        XCTAssertFalse(differs(start: slot, rid: slot, seriesStart: seriesStart, zone: taipei, host: taipei))
        // Across a daylight-saving change in the series' zone the time of day is read in that zone.
        let summer = at(2027, 4, 5, 9, losAngeles), winter = at(2027, 2, 1, 9, losAngeles)
        XCTAssertFalse(differs(start: summer, rid: summer, seriesStart: winter, zone: losAngeles, host: taipei))
    }

    func testASlotFromOccurrenceDateIsComparedAsBefore() {
        let slot = at(2027, 2, 25, 17, taipei), seriesStart = at(2027, 2, 11, 9, taipei)
        XCTAssertFalse(differs(start: slot, rid: slot, fromRID: false, seriesStart: seriesStart, zone: taipei, host: taipei))
        XCTAssertTrue(UndoPostState.keepsSeriesTimeOfDay(start: slot, seriesStart: seriesStart, slotFromRID: false, timed: true, zone: taipei))
        XCTAssertTrue(UndoPostState.keepsSeriesTimeOfDay(start: slot, seriesStart: seriesStart, slotFromRID: true, timed: false, zone: taipei))
        XCTAssertFalse(UndoPostState.keepsSeriesTimeOfDay(start: slot, seriesStart: seriesStart, slotFromRID: true, timed: true, zone: taipei))
    }

    /// `main` counted an occurrence as moved when its start was not the instant reading (fields equal in
    /// this grid). Now: never less counted than `main`, and equal for instant digits.
    func testTheScanCountsAtLeastWhatMainCounted() {
        var newlyCounted = 0
        for host in hosts {
            for zone in [host, nil] as [TimeZone?] {
                let seriesStart = at(2027, 2, 11, 9, zone ?? host)
                let slot = at(2027, 2, 25, 9, zone ?? host)
                for wallDigits in [false, true] {
                    let rid = digits(slot: slot, wallClockIn: wallDigits ? (zone ?? host) : nil)
                    let offset = TimeInterval((zone ?? host).secondsFromGMT(for: slot))
                    for move in [0, offset, -offset, 3600, 86_400] {
                        let start = slot.addingTimeInterval(move)
                        let mainCounts = !UndoPostState.sameInstant(start, rid)
                        let counts = differs(start: start, rid: rid, seriesStart: seriesStart, zone: zone, host: host)
                        let label = "\(host.identifier) zone \(zone?.identifier ?? "none") wall \(wallDigits) move \(move)"
                        if mainCounts { XCTAssertTrue(counts, label) }
                        if !wallDigits { XCTAssertEqual(counts, mainCounts, label) }
                        if counts && !mainCounts { newlyCounted += 1 }
                    }
                }
            }
        }
        XCTAssertGreaterThan(newlyCounted, 0, "the grid reaches the shape this change counts")
    }

    // MARK: - Reader 2: the #416 day check (`originalDays`)

    private func originalDays(_ rid: Date, ownZone: TimeZone?, isAllDay: Bool = false, wholeSeries: Bool = true,
                              futureSpan: Bool = false, host: TimeZone) -> [Date] {
        DetachedOccurrenceSpan.originalDays(identifier: identifier(rid), isDetached: true, wholeSeries: wholeSeries, futureSpan: futureSpan,
                                            externalIdentifier: nil, occurrenceDate: nil, isAllDay: isAllDay, ownZone: ownZone, zone: host)
    }

    // spec-example: rid-two-readings / both days of an occurrence with no zone
    func testAnOccurrenceWithNoZoneIsCheckedOnBothDays() {
        // #569's example: 20:00 wall clock on Monday 2026-12-28, digits 20:00Z, host Taipei.
        let rid = at(2026, 12, 28, 20, utc)
        let days = originalDays(rid, ownZone: nil, host: taipei)
        XCTAssertEqual(days, [rid, at(2026, 12, 28, 20, taipei)])
        let weekdays = days.map { Calendar.gregorian(in: taipei).component(.weekday, from: $0) }
        XCTAssertEqual(weekdays, [3, 2], "Tuesday by the instant, Monday by the wall clock")
        XCTAssertEqual(originalDays(rid, ownZone: nil, futureSpan: true, host: taipei).count, 2, "span future too")
    }

    func testOtherOccurrencesKeepOneDay() {
        let rid = at(2026, 12, 28, 20, utc)
        XCTAssertEqual(originalDays(rid, ownZone: taipei, host: taipei), [rid], "an occurrence with a zone of its own")
        XCTAssertEqual(originalDays(rid, ownZone: nil, host: utc), [rid], "a host at offset 0")
        XCTAssertEqual(originalDays(at(2026, 12, 28, 0, utc), ownZone: nil, isAllDay: true, host: taipei), [at(2026, 12, 28, 0, taipei)],
                       "all-day: ruleSlot's day")
        XCTAssertEqual(originalDays(rid, ownZone: nil, wholeSeries: false, futureSpan: false, host: taipei), [], "span this")
    }

    /// The first day is `main`'s `originalDay` on every host; a check over all days passes only where `main`'s did.
    func testTheFirstDayIsMainsOriginalDay() {
        for host in hosts {
            for ownZone in [host, nil] as [TimeZone?] {
                for hour in [0, 7, 12, 20, 23] {
                    let rid = at(2026, 12, 28, hour, utc)
                    let main = DetachedOccurrenceSpan.originalDay(identifier: identifier(rid), isDetached: true, wholeSeries: true, futureSpan: false,
                                                                  externalIdentifier: nil, occurrenceDate: nil, isAllDay: false, zone: host)
                    let days = originalDays(rid, ownZone: ownZone, host: host)
                    XCTAssertEqual(days.first, main, "\(host.identifier) \(hour)")
                    XCTAssertEqual(days.count, ownZone == nil && host.secondsFromGMT(for: rid) != 0 ? 2 : 1, "\(host.identifier) \(hour)")
                }
            }
        }
    }

    // MARK: - Reader 3: the #509 rule-end check (`RuleEndShift.place`)

    // spec-example: rid-two-readings / a reading moved past the rule end refuses
    func testAWallClockReadingMovedPastTheEndRefuses() {
        // Weekly at 18:00 with no zone, host Los Angeles, last occurrence 2027-01-04 edited while floating
        // (digits 18:00Z, read as an instant 10:00 Los Angeles), rule end 18:30 that day; the write moves the
        // series to 19:00.
        let wall = at(2027, 1, 4, 18, losAngeles)
        let rid = digits(slot: wall, wallClockIn: losAngeles)
        let end = at(2027, 1, 4, 18, losAngeles, minute: 30)
        let plan = RuleEndShift.Plan(storedStarts: [at(2026, 12, 7, 18, losAngeles)], plannedStart: at(2026, 12, 7, 19, losAngeles),
                                     storedZone: losAngeles, newZone: losAngeles, unit: .day, keepsDays: false, dayFromStart: true,
                                     expandable: true)
        let onlyInstant = RuleEndShift.Listed(isDetached: true, ridSlot: rid, occurrenceDate: nil, start: wall)
        var both = onlyInstant
        both.wallSlot = UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: losAngeles)
        XCTAssertEqual(RuleEndShift.place([onlyInstant]), [rid])
        XCTAssertEqual(RuleEndShift.place([both]), [rid, wall])
        XCTAssertNil(RuleEndShift.firstLost(slots: RuleEndShift.place([onlyInstant])!, ruleEnd: end, plan: plan), "main's reading passes")
        XCTAssertEqual(RuleEndShift.firstLost(slots: RuleEndShift.place([both])!, ruleEnd: end, plan: plan), wall)
    }

    /// On a grid of hosts, digit kinds, moves and rule ends: every end `main`'s slots lose is lost with both
    /// readings too (`refusal` refuses on any lost slot, and a start past the end is refused whatever the slots).
    func testEveryEndMainRefusedIsStillRefused() {
        var newlyRefused = 0
        for host in hosts {
            let first = at(2026, 12, 7, 18, host), last = at(2027, 1, 4, 18, host)
            for wallDigits in [false, true] {
                let rid = digits(slot: last, wallClockIn: wallDigits ? host : nil)
                var listed = RuleEndShift.Listed(isDetached: true, ridSlot: rid, occurrenceDate: nil, start: last)
                listed.wallSlot = UndoPostState.wallClockReading(ofRID: rid, isAllDay: false, zone: host)
                let plain = (0..<4).map { RuleEndShift.Listed(isDetached: false, ridSlot: nil, occurrenceDate: nil, start: first.addingTimeInterval(Double($0) * 7 * 86_400)) }
                let onMain = plain + [RuleEndShift.Listed(isDetached: true, ridSlot: rid, occurrenceDate: nil, start: last)]
                for shiftMinutes in [-120, 20, 60, 600] {
                    let plan = RuleEndShift.Plan(storedStarts: [first], plannedStart: first.addingTimeInterval(Double(shiftMinutes) * 60),
                                                 storedZone: host, newZone: host, unit: .day, keepsDays: false, dayFromStart: true, expandable: true)
                    for endMinutes in [-600, 0, 30, 90, 720] {
                        let end = last.addingTimeInterval(Double(endMinutes) * 60)
                        let mainLost = RuleEndShift.firstLost(slots: RuleEndShift.place(onMain)!, ruleEnd: end, plan: plan)
                        let nowLost = RuleEndShift.firstLost(slots: RuleEndShift.place(plain + [listed])!, ruleEnd: end, plan: plan)
                        let label = "\(host.identifier) wall \(wallDigits) shift \(shiftMinutes) end \(endMinutes)"
                        if mainLost != nil { XCTAssertNotNil(nowLost, label) }
                        if mainLost == nil && nowLost != nil { newlyRefused += 1 }
                    }
                }
            }
        }
        XCTAssertGreaterThan(newlyRefused, 0, "the grid reaches the shape this change refuses")
    }

    /// Adding the second reading only adds slots, so what `main` refused stays refused.
    func testPlaceKeepsTheInstantReadingFirst() {
        let rid = at(2027, 1, 4, 18, utc)
        var listed = RuleEndShift.Listed(isDetached: true, ridSlot: rid, occurrenceDate: nil, start: rid)
        XCTAssertNil(listed.wallSlot)
        listed.wallSlot = at(2027, 1, 4, 18, taipei)
        XCTAssertEqual(RuleEndShift.place([listed])?.first, rid)
        let plain = RuleEndShift.Listed(isDetached: false, ridSlot: nil, occurrenceDate: rid, start: rid, wallSlot: at(2027, 1, 4, 18, taipei))
        XCTAssertEqual(RuleEndShift.place([plain]), [rid], "a plain occurrence has no /RID= digits")
    }

    // MARK: - Reader 4: #569 (`OccurrenceDateMatch.answer`)

    private func answer(_ requested: Date, start: Date, rid: Date, zone: TimeZone?, isAllDay: Bool = false, host: TimeZone) -> OccurrenceDateMatch.Answer {
        OccurrenceDateMatch.answer(requested: requested, start: start, startIsAllDay: isAllDay, zone: zone,
                                   eventIdentifier: identifier(rid), externalIdentifier: nil, occurrenceDate: start, host: host)
    }

    // spec-example: occurrence-date-own-identifier / #569's example
    func testTheIssuesExampleIsUndeterminedOnBothDays() {
        // 20:00 wall clock on 2026-12-28, digits 20:00Z, moved to 2026-12-30; host Taipei.
        let rid = at(2026, 12, 28, 20, utc), start = at(2026, 12, 30, 20, taipei)
        XCTAssertEqual(answer(at(2026, 12, 28, 0, taipei), start: start, rid: rid, zone: nil, host: taipei), .undetermined)
        XCTAssertEqual(answer(at(2026, 12, 29, 0, taipei), start: start, rid: rid, zone: nil, host: taipei), .undetermined)
        XCTAssertEqual(answer(at(2026, 12, 27, 0, taipei), start: start, rid: rid, zone: nil, host: taipei), .differs)
        XCTAssertEqual(answer(at(2026, 12, 30, 0, taipei), start: start, rid: rid, zone: nil, host: taipei), .matches, "the day it shows")
        // Where both readings fall on one day, that day matches.
        let morning = at(2026, 12, 28, 10, utc)
        XCTAssertEqual(answer(at(2026, 12, 28, 0, taipei), start: start, rid: morning, zone: nil, host: taipei), .matches)
        // A zoned occurrence keeps the instant reading.
        XCTAssertEqual(answer(at(2026, 12, 29, 0, taipei), start: start, rid: rid, zone: taipei, host: taipei), .matches)
    }

    /// `main` answered by the instant reading for these digits: every `.matches` now was `.matches` on
    /// `main`, and an occurrence with a zone answers as on `main`.
    func testEveryMatchIsOneMainMatched() {
        var newlyRefused = 0
        for host in hosts {
            for zone in [host, nil] as [TimeZone?] {
                for hour in [1, 7, 12, 17, 20, 23] {
                    let rid = at(2026, 12, 28, hour, utc), start = at(2026, 12, 31, 12, zone ?? host)
                    for day in 26...30 {
                        let requested = at(2026, 12, day, 0, zone ?? host)
                        let mainMatches = OccurrenceDay.startsOnRequestedDay(occurrenceStart: start, isAllDay: false, requested: requested, in: zone, host: host)
                            || OccurrenceDay.startsOnRequestedDay(occurrenceStart: rid, isAllDay: false, requested: requested, in: zone, host: host)
                        let now = answer(requested, start: start, rid: rid, zone: zone, host: host)
                        let label = "\(host.identifier) zone \(zone?.identifier ?? "none") \(hour):00Z day \(day)"
                        if now == .matches { XCTAssertTrue(mainMatches, label) }
                        if zone != nil { XCTAssertEqual(now == .matches, mainMatches, label) }
                        if mainMatches && now != .matches { newlyRefused += 1 }
                    }
                }
            }
        }
        XCTAssertGreaterThan(newlyRefused, 0, "the grid reaches the days this change refuses")
    }
}
