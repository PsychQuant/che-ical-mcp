import XCTest
@testable import CheICalMCP

/// #364 verify round 1: create_event's idempotency check searches events overlapping a minute
/// around the start. After all-day normalization the start is midnight, so a same-titled all-day
/// event on the PREVIOUS day (ending 23:59:59) overlaps that window. For an all-day create the
/// match must be an all-day event that starts on the same day; a timed create matches a timed event whose
/// own start is within 30 seconds of the requested one (#781).
final class CreateDuplicateKeyTests: XCTestCase {
    private let cal = Calendar.gregorian(in: TimeZone(identifier: "Asia/Taipei")!)
    private func day(_ d: Int, _ h: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2027, month: 2, day: d, hour: h))!
    }

    func testAnAllDayEventOnThePreviousDayIsNotADuplicate() {
        XCTAssertFalse(EventKitManager.isCreateDuplicate(
            title: "WFH", start: day(11), isAllDay: true,
            candidateTitle: "WFH", candidateStart: day(10), candidateAllDay: true))
    }

    func testAnAllDayEventOnTheSameDayIsADuplicate() {
        XCTAssertTrue(EventKitManager.isCreateDuplicate(
            title: "WFH", start: day(11), isAllDay: true,
            candidateTitle: "WFH", candidateStart: day(11), candidateAllDay: true))
    }

    func testATimedEventAtMidnightIsNotAnAllDayDuplicate() {
        XCTAssertFalse(EventKitManager.isCreateDuplicate(
            title: "WFH", start: day(11), isAllDay: true,
            candidateTitle: "WFH", candidateStart: day(11), candidateAllDay: false))
    }

    func testATimedCreateKeepsTheTitleRule() {
        XCTAssertTrue(EventKitManager.isCreateDuplicate(
            title: "Sync", start: day(11, 9), isAllDay: false,
            candidateTitle: "Sync", candidateStart: day(11, 9), candidateAllDay: false))
        XCTAssertFalse(EventKitManager.isCreateDuplicate(
            title: "Sync", start: day(11, 9), isAllDay: false,
            candidateTitle: "Other", candidateStart: day(11, 9), candidateAllDay: false))
    }

    /// #781: the window read returns every event that overlaps it, so a same-titled event still running
    /// at the requested start, or ending exactly there, was taken as the one asked for and nothing was made.
    func testATimedCreateDoesNotMatchAnEarlierEventThatOverlapsItsStart() {
        for earlier in [day(11, 8), day(11, 0), day(10, 23), day(11, 9).addingTimeInterval(-31)] {
            XCTAssertFalse(EventKitManager.isCreateDuplicate(
                title: "Focus", start: day(11, 9), isAllDay: false,
                candidateTitle: "Focus", candidateStart: earlier, candidateAllDay: false), "\(earlier)")
        }
    }

    /// #781: the documented key is title plus start ± 30 s, on both sides and with both ends in.
    func testATimedCreateMatchesAStartWithinThirtySeconds() {
        for (offset, matches) in [(-31.0, false), (-30, true), (-1, true), (0, true), (1, true), (30, true), (31, false)] {
            XCTAssertEqual(EventKitManager.isCreateDuplicate(
                title: "Focus", start: day(11, 9), isAllDay: false,
                candidateTitle: "Focus", candidateStart: day(11, 9).addingTimeInterval(offset), candidateAllDay: false),
                matches, "\(offset)")
        }
    }

    /// #781: an event whose start cannot be read is not proven to be the one asked for.
    func testACandidateWithoutAStartIsNotADuplicate() {
        for allDay in [false, true] {
            XCTAssertFalse(EventKitManager.isCreateDuplicate(
                title: "Focus", start: day(11), isAllDay: allDay,
                candidateTitle: "Focus", candidateStart: nil, candidateAllDay: allDay))
        }
    }

    /// #781: a series' occurrence moved on its own from the requested start to 30 minutes earlier still
    /// overlaps the window. A recurring retry keeps matching it by its original slot, or it would create
    /// a second series; an earlier event that was not moved off this start is not matched.
    func testAnOccurrenceMovedOffTheRequestedStartIsStillFoundForARecurringRequest() {
        func moved(title: String? = "Focus", allDay: Bool = false, candidateAllDay: Bool = false, one: Bool = true, slot: Date?) -> Bool {
            EventKitManager.isOccurrenceMovedOffStart(
                title: "Focus", start: day(11, 9), isAllDay: allDay, candidateTitle: title, candidateAllDay: candidateAllDay,
                addressesOneOccurrence: one, slot: slot)
        }
        XCTAssertTrue(moved(slot: day(11, 9)))
        XCTAssertFalse(moved(slot: day(11, 8)), "another occurrence that is still running")
        XCTAssertFalse(moved(one: false, slot: day(11, 9)), "a one-off event, or a series' own occurrence")
        XCTAssertFalse(moved(title: "Other", slot: day(11, 9)))
        XCTAssertFalse(moved(title: nil, slot: day(11, 9)))
        XCTAssertFalse(moved(slot: nil))
        XCTAssertFalse(moved(allDay: true, candidateAllDay: true, slot: day(11, 9)), "all-day goes to the #585 read")
        XCTAssertFalse(moved(candidateAllDay: true, slot: day(11, 9)))
    }

    /// #364 verify round 2: a timed create used to match a same-titled ALL-DAY event that covers
    /// its start (any all-day event on that day overlaps the search window) and create nothing.
    func testATimedCreateDoesNotMatchAnAllDayEvent() {
        XCTAssertFalse(EventKitManager.isCreateDuplicate(
            title: "Conference", start: day(11, 9), isAllDay: false,
            candidateTitle: "Conference", candidateStart: day(11), candidateAllDay: true))
    }

    /// The rule is only worth something if createEvent passes the request's all-day flag to it.
    func testCreateEventPassesItsAllDayFlagToTheDuplicateCheck() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheICalMCP/EventKit/EventKitManager.swift")
        // Whitespace-insensitive and bounded by the next plain `    func` declaration (a later
        // `static`/`private func` stays inside the slice), so reformatting does not break it.
        let source = try String(contentsOf: url, encoding: .utf8)
        func body(_ name: String) throws -> String {
            let from = try XCTUnwrap(source.range(of: name), name)
            let rest = source[from.upperBound...]
            let end = rest.range(of: "\n    func ")?.lowerBound ?? rest.endIndex
            return rest[..<end].filter { !$0.isWhitespace }
        }
        XCTAssertTrue(try body("func createEvent(")
            .contains("findDuplicateEvent(title:title,startDate:startDate,isAllDay:isAllDay,calendar:calendar)"))
        XCTAssertTrue(try body("private func findDuplicateEvent(").contains("Self.isCreateDuplicate("))
    }

    /// #364 verify round 4, device check on PR #371: an all-day event turned timed with 22:00 → 00:00
    /// read back as two whole days, because the timed dates were assigned while the event was still
    /// all-day. updateEvent must set the planned flag before it writes the planned dates.
    func testUpdateEventSetsThePlannedFlagBeforeWritingTheDates() throws {
        // Bounded by the function body, not a fixed prefix: comments added above the writes (#268)
        // pushed the old 9000-character window past them.
        let body = try XCTUnwrap(SourcePins.body(of: "func updateEvent(", in: SourcePins.source("EventKit/EventKitManager.swift")))
            .filter { !$0.isWhitespace }
        let flag = try XCTUnwrap(body.range(of: "event.isAllDay=datePlan.isAllDay"), "the flag is set from the plan")
        let dates = try XCTUnwrap(body.range(of: "event.startDate=dates.start"))
        XCTAssertLessThan(flag.lowerBound, dates.lowerBound, "flag first, then dates")
    }
}
