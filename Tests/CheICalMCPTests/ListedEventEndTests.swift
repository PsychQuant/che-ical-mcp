import XCTest
@testable import CheICalMCP

/// #566: EventKit lists a timed event without rules an hour short when it ends on the day its zone
/// moves to summer time; the event stored under its identifier has the right end.
final class ListedEventEndTests: XCTestCase {
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    private func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, year: Int = 2027) -> Date {
        Calendar.gregorian(in: losAngeles).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // spectra-scenario: listed-event-end / An event can be affected / which listed events are looked up
    func testOnlyEventsThatCanBeShortAreLookedUp() {
        let night = (at(3, 13, 22), at(3, 14, 4))
        let rows: [(event: (Date, Date), allDay: Bool, rules: Bool, lookedUp: Bool)] = [
            (night, false, false, true),
            ((at(3, 14, 0), at(3, 14, 1, 30)), false, false, true),
            ((at(3, 14, 0), at(3, 14, 0, 30)), false, false, false),
            ((at(3, 14, 3), at(3, 14, 10)), false, false, false),
            ((at(11, 6, 22), at(11, 7, 5)), false, false, false),
            ((at(10, 31, 22, year: 2026), at(3, 14, 4)), false, false, true),
            ((at(3, 13, 22), at(3, 15, 6)), false, false, true),
            ((at(3, 13, 22), at(3, 15, 6).addingTimeInterval(0.5)), false, false, false),
            ((at(3, 13, 22), at(3, 15, 6, 1)), false, false, false),
            (night, true, false, false),
            (night, false, true, false)
        ]
        for (index, row) in rows.enumerated() {
            var lookups = 0
            let skipped = ListedEventEnd.skipped(start: row.event.0, end: row.event.1, isAllDay: row.allDay, hasRules: row.rules, zone: losAngeles)
            _ = ListedEventEnd.corrected(row.event, dates: { ($0.0, $0.1) }, skipped: skipped, stored: { lookups += 1; return nil })
            XCTAssertEqual(lookups, row.lookedUp ? 1 : 0, "row \(index)")
            XCTAssertEqual(skipped, row.lookedUp ? 3_600 : nil, "row \(index)")
        }
    }

    // spectra-scenario: listed-event-end / The stored event decides / which of the two is used
    func testTheStoredEventIsUsedOnlyWhenTheSkippedTimeIsTheDifference() {
        struct Event: Equatable { let name: String, start: Date, end: Date }
        let listed = Event(name: "listed", start: at(3, 13, 22), end: at(3, 14, 4))
        let rows: [(stored: Event?, used: String)] = [
            (Event(name: "stored", start: at(3, 13, 22), end: at(3, 14, 5)), "stored"),
            (Event(name: "stored", start: at(3, 13, 22), end: at(3, 14, 4)), "listed"),
            (Event(name: "stored", start: at(3, 13, 22), end: at(3, 14, 6)), "listed"),
            (Event(name: "stored", start: at(3, 13, 21), end: at(3, 14, 5)), "listed"),
            (nil, "listed")
        ]
        let skipped = ListedEventEnd.skipped(start: listed.start, end: listed.end, isAllDay: false, hasRules: false, zone: losAngeles)
        for (index, row) in rows.enumerated() {
            XCTAssertEqual(ListedEventEnd.corrected(listed, dates: { ($0.start, $0.end) }, skipped: skipped, stored: { row.stored }).name, row.used, "row \(index)")
        }
    }

    func testOnlyAReadIdentifierIsTheSameCalendar() {
        XCTAssertTrue(ListedEventEnd.sameCalendar("a", "a"))
        XCTAssertFalse(ListedEventEnd.sameCalendar("a", "b"))
        XCTAssertFalse(ListedEventEnd.sameCalendar(nil, "a"))
        XCTAssertFalse(ListedEventEnd.sameCalendar(nil, nil))
    }

    /// A made-up zone: back an hour at 10:00, forward an hour at 20:00.
    func testAChangeForwardAfterAChangeBackIsFound() {
        let back = at(3, 13, 10), forward = at(3, 13, 20)
        let found = ListedEventEnd.changes(after: at(3, 13, 0), in: { $0 < back ? back : ($0 < forward ? forward : nil) },
                                           offset: { $0 < back ? 0 : ($0 < forward ? -3_600 : 0) })
        XCTAssertEqual(found.map(\.at), [forward])
        XCTAssertEqual(found.map(\.skipped), [3_600])
    }

    /// EventKit cannot be run in a test: the range read of every tool and the listing a series delete
    /// records are read in the source.
    func testTheReadsAndTheUndoRecordUseTheStoredEnd() throws {
        let range = SourceScan.strippingComments(try SourcePins.source("EventKit/EventRangeQuery.swift"))
        XCTAssertTrue(range.contains(").map { ListedEventEnd.corrected($0, stored: storedEvent(id:)) }"))
        let record = SourceScan.strippingComments(try SourcePins.source("EventKit/SeriesExceptionsStoreSource.swift"))
        XCTAssertTrue(record.contains("guard occurrence.isDetached, UndoPostState.isOccurrence(identifiers(of: occurrence), of: series) else { return occurrence }"))
        XCTAssertTrue(record.contains("return ListedEventEnd.corrected(occurrence, stored: storedEvent)"))
        let undo = SourceScan.strippingComments(try SourcePins.source("EventKit/UndoPostStateGuard.swift"))
        XCTAssertTrue(undo.contains("ListedEventEnd.corrected(occurrence, stored: { try EventLookup.event(identifier: $0, in: store) })"))
        XCTAssertTrue(undo.contains("return differsFromSeries(OccurrenceFace(stored), series: seriesFace)"))
        let event = SourceScan.strippingComments(try SourcePins.source("EventKit/ListedEventEnd.swift"))
        XCTAssertTrue(event.contains("hasRules: listed.hasRecurrenceRules, zone: listed.timeZone ?? .current),"))
        XCTAssertTrue(event.contains("sameCalendar($0.calendar?.calendarIdentifier, listed.calendar?.calendarIdentifier) ? $0 : nil"))
    }
}
