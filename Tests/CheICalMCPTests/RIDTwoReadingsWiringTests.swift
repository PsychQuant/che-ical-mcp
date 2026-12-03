import XCTest
@testable import CheICalMCP

/// #557: the call sites that read an `EKEvent`, which no unit test can run. These pins read the source;
/// the decisions are `RIDTwoReadingsTests`.
final class RIDTwoReadingsWiringTests: XCTestCase {
    private func manager() throws -> String { SourcePins.code(try SourcePins.source("EventKit/EventKitManager.swift")) }

    /// Reader 1: the scan's "not moved" needs the series' time of day too, read in the series' zone.
    func testTheScanComparisonAlsoNeedsTheSeriesTimeOfDay() throws {
        let source = SourcePins.code(try SourcePins.source("EventKit/UndoPostStateGuard.swift"))
        let body = try XCTUnwrap(SourcePins.body(of: "static func differsFromSeries(", in: source))
        let flat = body.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(flat.contains("keepsSeriesTimeOfDay(start: one.startDate, seriesStart: all.startDate, slotFromRID: occurrence.slotFromRID, timed: !one.isAllDay && !all.isAllDay, zone: all.timeZone ?? zone) else { return true }"), body)
    }

    /// Reader 2: the weekday and day-of-month checks run on every day `originalDays` gives, with the
    /// occurrence's own zone deciding whether there are two.
    func testTheDayChecksRunOnEveryOriginalDay() throws {
        let source = try manager()
        let flat = source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertEqual(SourcePins.ranges(of: "DetachedOccurrenceSpan.originalDays(", in: source).count, 1)
        XCTAssertTrue(SourcePins.ranges(of: "DetachedOccurrenceSpan.originalDay(", in: source).isEmpty, "the one-day reader is not called directly")
        XCTAssertTrue(flat.contains("occurrenceDate: event.occurrenceDate, isAllDay: event.isAllDay, ownZone: event.timeZone)"))
        XCTAssertTrue(flat.contains("let originalDay = originalDays.first"))
        XCTAssertTrue(flat.contains("rule.frequency == .weekly, originalDays.contains(where: { day in DetachedOccurrenceSpan.refusesRecurrenceDay( originalWeekday: WeekdayCheck.weekday(of: day,"))
        XCTAssertTrue(flat.contains("for day in originalDays.isEmpty ? [datePlan.datesToWrite?.start ?? event.startDate] : originalDays {"))
        XCTAssertTrue(flat.contains("for day in originalDays.isEmpty ? [plannedStart] : originalDays {"))
    }

    /// Reader 3: each listed occurrence of a series with no zone, or with none of its own, carries the
    /// other reading.
    func testTheRuleEndListingCarriesTheOtherReading() throws {
        let source = SourcePins.code(try SourcePins.source("EventKit/EventKitManager+RuleEndShift.swift"))
        let flat = source.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(flat.contains("event.timeZone == nil || series.timeZone == nil ? UndoPostState.wallClockReading(ofRID: rid, isAllDay: series.isAllDay || event.isAllDay, zone: .current) : nil"), source)
        XCTAssertTrue(flat.contains("start: event.startDate, wallSlot: wall)"))
    }
}
