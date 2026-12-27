import XCTest
import Foundation
@testable import CheICalMCP

/// #567: a date-time without an offset whose wall time the zone skips (the clock moves forward)
/// has no instant. It stays refused, with a message that says the time does not exist in that
/// zone instead of "is not a valid date". The gaps are found in the zone data for past years, not
/// typed in: past transitions do not change.
final class SkippedWallTimeTests: XCTestCase {

    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// A wall time as the parser's own date-time form, for an instant seen at `offset` seconds.
    private static func wall(_ instant: Date, offset: Int) -> String {
        FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: TimeZone(identifier: "UTC")!)
            .string(from: instant.addingTimeInterval(TimeInterval(offset)))
    }

    struct Transition {
        let zone: TimeZone
        /// The first instant at the new offset.
        let instant: Date
        let before: Int
        let after: Int
        /// The wall time one second before the change and the wall time at it.
        var lastBefore: String { SkippedWallTimeTests.wall(instant.addingTimeInterval(-1), offset: before) }
        var firstAfter: String { SkippedWallTimeTests.wall(instant, offset: after) }
        /// A wall time in the middle of the skipped interval (forward) or of the repeated one (backward).
        var middle: String { SkippedWallTimeTests.wall(instant, offset: min(before, after) + abs(after - before) / 2) }
    }

    /// The first offset change in `zone` between `from` and `to` that moves the clock forward
    /// (or backward), from the zone data.
    static func transition(_ id: String, forward: Bool, from: String = "2001-01-01T00:00:00Z",
                           to: String = "2021-01-01T00:00:00Z") -> Transition? {
        let iso = ISO8601DateFormatter()
        guard let zone = TimeZone(identifier: id), let start = iso.date(from: from), let end = iso.date(from: to) else { return nil }
        var next = zone.nextDaylightSavingTimeTransition(after: start)
        while let t = next, t < end {
            let before = zone.secondsFromGMT(for: t.addingTimeInterval(-1))
            let after = zone.secondsFromGMT(for: t)
            if forward ? after > before : after < before {
                return Transition(zone: zone, instant: t, before: before, after: after)
            }
            next = zone.nextDaylightSavingTimeTransition(after: t)
        }
        return nil
    }

    /// An ordinary 02:00 gap, Havana's skipped midnight, Lord Howe's 30-minute gap and the day Apia
    /// skipped whole (2011-12-30), as found in this host's zone data.
    private func gaps() throws -> [Transition] {
        let found = [
            Self.transition("America/Los_Angeles", forward: true),
            Self.transition("America/Havana", forward: true),
            Self.transition("Australia/Lord_Howe", forward: true),
            Self.transition("Pacific/Apia", forward: true, from: "2011-12-01T00:00:00Z", to: "2012-01-01T00:00:00Z"),
        ].compactMap { $0 }
        try XCTSkipIf(found.isEmpty, "this host's zone data has no forward change in the zones tried")
        return found
    }

    private func message(of call: () throws -> Date) -> String? {
        do { _ = try call(); return nil } catch { return error.localizedDescription }
    }

    // spec-example: skipped-wall-time / refusals and readings around a gap
    func testAWallTimeInsideAGapIsRefusedAsNotExistingInItsZone() throws {
        for gap in try gaps() {
            let value = gap.middle
            XCTAssertNil(FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: gap.zone).date(from: value), value)
            let text = try XCTUnwrap(message { try FlexibleDate.parse(value, defaultTimezone: gap.zone, iso: iso) },
                                     "\(gap.zone.identifier) \(value) was accepted")
            XCTAssertEqual(text, FlexibleDate.skippedWallTime(value, zone: gap.zone).localizedDescription)
            XCTAssertTrue(text.contains("'\(value)'"), text)
            XCTAssertTrue(text.contains(gap.zone.identifier), text)
            XCTAssertFalse(text.contains("is not a valid date"), text)
        }
    }

    func testTheMessageSaysTheTimeDoesNotExistAndWhatToSend() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let text = FlexibleDate.skippedWallTime("2001-04-01T02:30:00", zone: zone).localizedDescription
        XCTAssertTrue(text.contains("'2001-04-01T02:30:00' does not exist in America/Los_Angeles"), text)
        XCTAssertTrue(text.contains("the clock skips that time there (a daylight-saving or other offset change)"), text)
        XCTAssertTrue(text.contains("outside the skipped interval"), text)
        XCTAssertTrue(text.contains("explicit offset (2026-02-06T14:00:00+08:00)"), text)
    }

    /// The instants on both sides of the gap are read as before (the zone's own formatter).
    func testTheTimesAroundAGapAreReadAsBefore() throws {
        for gap in try gaps() {
            for value in [gap.lastBefore, gap.firstAfter] {
                let before = try XCTUnwrap(FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: gap.zone).date(from: value), value)
                XCTAssertEqual(try FlexibleDate.parse(value, defaultTimezone: gap.zone, iso: iso), before, "\(gap.zone.identifier) \(value)")
            }
            XCTAssertEqual(try FlexibleDate.parse(gap.firstAfter, defaultTimezone: gap.zone, iso: iso), gap.instant)
        }
    }

    /// The wall times a backward change repeats are read as before.
    func testARepeatedHourIsReadAsBefore() throws {
        let fallBack = try XCTUnwrap(Self.transition("America/Los_Angeles", forward: false))
        let value = fallBack.middle
        let before = try XCTUnwrap(FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: fallBack.zone).date(from: value))
        XCTAssertEqual(try FlexibleDate.parse(value, defaultTimezone: fallBack.zone, iso: iso), before)
    }

    /// The remedy the message gives: the same wall time with an explicit offset is read.
    func testTheSkippedWallTimeWithAnOffsetIsRead() throws {
        for gap in try gaps() {
            let offset = gap.before
            let sign = offset < 0 ? "-" : "+"
            let value = gap.middle + String(format: "%@%02d:%02d", sign, abs(offset) / 3600, abs(offset) % 3600 / 60)
            let expected = try XCTUnwrap(FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: TimeZone(identifier: "UTC")!)
                .date(from: gap.middle)).addingTimeInterval(TimeInterval(-offset))
            XCTAssertEqual(try FlexibleDate.parse(value, defaultTimezone: gap.zone, iso: iso), expected, value)
        }
    }

    /// The gaps of part of a day: the day Apia skipped whole is never today.
    private func gapsOfToday() throws -> [Transition] {
        let found = try gaps().filter { $0.lastBefore.prefix(10) == $0.firstAfter.prefix(10) || $0.firstAfter.hasSuffix("T01:00:00") }
            .filter { $0.after - $0.before < 86_400 }
        XCTAssertTrue(Set(found.map(\.zone.identifier)).isSuperset(of: ["America/Los_Angeles", "America/Havana"]), "the example's two zones")
        return found
    }

    // spectra-scenario: skipped-wall-time / A time alone that today's clock skips / a time alone around a gap
    func testATimeAloneInsideTodaysGapIsRefused() throws {
        for gap in try gapsOfToday() {
            let day = String(gap.firstAfter.prefix(10))
            let time = String(gap.middle.dropFirst(11))
            // Any moment of that day reads the same day: the first instant after the change, and the day's last hour.
            for now in [gap.instant, gap.instant.addingTimeInterval(20 * 3600)] {
                for value in [time, String(time.prefix(5)), time.prefix(5) + ":+0", time.prefix(5) + ":000"] {
                    let text = try XCTUnwrap(message { try FlexibleDate.parse(value, defaultTimezone: gap.zone, now: now, iso: iso) },
                                             "\(gap.zone.identifier) \(value) was accepted")
                    XCTAssertEqual(text, FlexibleDate.skippedWallTime(value, zone: gap.zone, today: day).localizedDescription)
                    XCTAssertTrue(text.contains("'\(value)' (read as today, \(day)) does not exist in \(gap.zone.identifier)"), text)
                }
                for value in [String(gap.firstAfter.dropFirst(11)), String(gap.firstAfter.dropFirst(11).prefix(5))] {
                    XCTAssertEqual(try FlexibleDate.parse(value, defaultTimezone: gap.zone, now: now, iso: iso), gap.instant, value)
                }
            }
            // On the calendar day before and the one after, the same time exists.
            let calendar = Calendar.gregorian(in: gap.zone)
            for shift in [-1, 1] {
                let noon = try XCTUnwrap(calendar.date(byAdding: .day, value: shift, to: gap.instant.addingTimeInterval(9 * 3600)))
                let other = FlexibleDate.formatter("yyyy-MM-dd", zone: gap.zone).string(from: noon)
                XCTAssertNotEqual(other, day)
                for full in [time, String(gap.firstAfter.dropFirst(11))] {
                    let expected = try XCTUnwrap(FlexibleDate.formatter("yyyy-MM-dd'T'HH:mm:ss", zone: gap.zone).date(from: "\(other)T\(full)"))
                    XCTAssertTrue(full.hasSuffix(":00"), full)
                    for value in [full, String(full.prefix(5))] {
                        XCTAssertEqual(try FlexibleDate.parse(value, defaultTimezone: gap.zone, now: noon, iso: iso), expected, "\(gap.zone.identifier) \(other) \(value)")
                    }
                }
            }
        }
    }

    /// The last second before a gap that begins after midnight, and a value that is no time of day, are read as before.
    func testATimeAloneThatIsNotSkippedIsReadAsBefore() throws {
        let gap = try XCTUnwrap(Self.transition("America/Los_Angeles", forward: true))
        let read = { try FlexibleDate.parse($0, defaultTimezone: gap.zone, now: gap.instant, iso: self.iso) }
        XCTAssertEqual(try read(String(gap.lastBefore.dropFirst(11))), gap.instant.addingTimeInterval(-1))
        let midnight = Calendar.gregorian(in: gap.zone).startOfDay(for: gap.instant)
        XCTAssertEqual(try read("00:00"), midnight)
        XCTAssertEqual(try read("24:00"), Calendar.gregorian(in: gap.zone).date(byAdding: .day, value: 1, to: midnight))
        XCTAssertEqual(try read("02:30:x"), gap.instant.addingTimeInterval(1800), "the seconds are no number: read as before, as 02:30 moved over the gap")
    }

    /// A value that is not a calendar date-time keeps the old refusal in a zone with a gap.
    func testAValueThatIsNotADateTimeKeepsTheOldRefusal() throws {
        for gap in try gaps() {
            let day = String(gap.middle.prefix(10))
            for value in ["2026-02-30T10:00:00", "\(day)T24:00:00", "\(day)T00:60:00", "\(day)T02:30"] {
                XCTAssertEqual(message { try FlexibleDate.parse(value, defaultTimezone: gap.zone, iso: iso) },
                               FlexibleDate.invalidDate(value).localizedDescription, "\(gap.zone.identifier) \(value)")
            }
        }
    }
}
