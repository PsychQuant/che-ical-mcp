import XCTest
@testable import CheICalMCP

/// #584: the last instant of a `YYYY-MM-DD` day in a zone, which a date-only `recurrence.end_date`
/// is stored as. Every zone is passed explicitly, so no result follows `TZ`.
final class RecurrenceEndOfDayTests: XCTestCase {
    private func zone(_ identifier: String) -> TimeZone { TimeZone(identifier: identifier)! }
    private func instant(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    // spec-example: recurrence-end-date / stored end
    func testTheLastInstantOfTheDayInTheZone() {
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2026-12-14", in: zone("Asia/Taipei")), instant("2026-12-14T23:59:59+08:00"))
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2026-12-14", in: zone("America/New_York")), instant("2026-12-14T23:59:59-05:00"))
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2027-03-13", in: zone("America/New_York")), instant("2027-03-13T23:59:59-05:00"),
                       "the next day starts in daylight time")
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2027-11-06", in: zone("America/New_York")), instant("2027-11-06T23:59:59-04:00"),
                       "the next day starts in standard time")
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2028-03-11", in: zone("America/Havana")), instant("2028-03-11T23:59:59-05:00"),
                       "the next day's midnight is skipped: its first instant is 01:00")
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2028-02-29", in: zone("UTC")), instant("2028-02-29T23:59:59Z"))
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2027-03-14", in: zone("America/New_York")), instant("2027-03-14T23:59:59-04:00"),
                       "a 23-hour day: its last second is 23 hours less a second after its start")
        XCTAssertEqual(FlexibleDate.endOfDay(ofDateOnly: "2027-11-07", in: zone("America/New_York")), instant("2027-11-07T23:59:59-05:00"),
                       "a 25-hour day")
    }

    func testOnlyAPlainDateHasAnEndOfDay() {
        let taipei = zone("Asia/Taipei")
        for text in ["2026-12-14T00:00:00+08:00", "2026-12-14T10:00:00", "10:00", "2026-12-1", "2026/12/14", "2026-02-30", "20261214XY", ""] {
            XCTAssertNil(FlexibleDate.endOfDay(ofDateOnly: text, in: taipei), text)
        }
    }

    // MARK: the end of an event read (#786)

    func testAPlainDateEndsARangeAtTheLastSecondOfThatDay() throws {
        let iso = ISO8601DateFormatter()
        for (day, name, end) in [("2026-12-31", "Asia/Taipei", "2026-12-31T23:59:59+08:00"),
                                 ("2027-03-14", "America/New_York", "2027-03-14T23:59:59-04:00"),
                                 // Its midnight is skipped, which `parse` refuses; its last second exists.
                                 ("2028-03-12", "America/Havana", "2028-03-12T23:59:59-04:00")] {
            XCTAssertEqual(try FlexibleDate.parseRangeEnd(day, in: zone(name), iso: iso), instant(end), "\(day) \(name)")
        }
    }

    func testAnyOtherFormEndsARangeWhereItSays() throws {
        let iso = ISO8601DateFormatter(), taipei = zone("Asia/Taipei"), now = instant("2026-12-28T09:00:00+08:00")
        for (text, end) in [("2026-12-31T00:00:00", "2026-12-31T00:00:00+08:00"), ("2026-12-31T00:00:00Z", "2026-12-31T00:00:00Z"),
                            ("14:00", "2026-12-28T14:00:00+08:00")] {
            XCTAssertEqual(try FlexibleDate.parseRangeEnd(text, in: taipei, now: now, iso: iso), instant(end), text)
        }
        for text in ["2026-02-30", "2026-12-1", "tomorrow", ""] {
            XCTAssertThrowsError(try FlexibleDate.parseRangeEnd(text, in: taipei, now: now, iso: iso), text) {
                XCTAssertEqual($0.localizedDescription, FlexibleDate.invalidDate(text).localizedDescription)
            }
        }
    }
}
