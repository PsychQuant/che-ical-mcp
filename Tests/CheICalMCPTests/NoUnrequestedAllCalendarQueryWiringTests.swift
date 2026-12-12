import XCTest
@testable import CheICalMCP

/// #590: no event or reminder query in `Sources/` names every calendar (or none) in its own text.
/// What is checked is that text: a `calendars:` argument written as `nil`, `.none`, `Optional.none` or
/// `[]`, `predicateForReminders(in:` with any of those (spacing ignored), and an `[EKCalendar]?`
/// whose default is written as any of those (#591, PR #592 verify: a parameter or variable whose
/// default is every calendar or none; #613: every spelling, not only `= nil`). An optional `var`
/// declared without a default is nil too, but its value is a variable's: it is left to the rule that
/// follows. A query whose calendars come from a variable is not
/// checked here: the query paths a caller asks for (`list_events` without `calendar_name`, and the
/// like) pass a value that is nil only then, and `OccurrenceLookup.scope` reads every calendar when a
/// series object has no calendar (the choice default of #573). Read over the code with comments and
/// string literals blanked (`SourceScan.codeOnly`).
final class NoUnrequestedAllCalendarQueryWiringTests: XCTestCase {
    private func code(_ file: URL) throws -> String {
        SourceScan.codeOnly(try String(contentsOf: file, encoding: .utf8))
    }

    private func manager() throws -> String {
        try code(try SourceScan.sourcesDirectory().appendingPathComponent("EventKit/EventKitManager.swift"))
    }

    func testNoSourceFileNamesEveryCalendarOrNoneInItsQueryText() throws {
        var found: [String] = []
        for file in try SourceScan.swiftFiles() {
            let text = try code(file)
            let count = Self.patterns.map { SourcePins.ranges(ofPattern: $0, in: text).count }.reduce(0, +)
            if count > 0 { found.append("\(file.lastPathComponent): \(count)") }
        }
        XCTAssertEqual(found, [], "a calendars argument written as nil, .none or [] queries every calendar or none")
    }

    /// Not followed by a word character, so a variable such as `nilScope` is not read as nil (#613).
    private static let noCalendars = #"(nil|\.none|Optional\.none|\[\s*\])(?!\w)"#
    private static let patterns = [
        #"calendars\s*:\s*"# + noCalendars,
        #"predicateForReminders\(\s*in\s*:\s*"# + noCalendars,
        #":\s*\[EKCalendar\]\?\s*=\s*"# + noCalendars,
    ]

    /// #591: each spelling the guard is meant to catch is caught, and a query of named calendars is not.
    func testThePatternsCatchEverySpellingOfNoCalendars() {
        func caught(_ text: String) -> Bool { Self.patterns.contains { !SourcePins.ranges(ofPattern: $0, in: text).isEmpty } }
        for text in ["events(from: a, to: b, calendars: nil)", "calendars : .none", "calendars: Optional.none", "calendars: [ ]",
                     "predicateForReminders(in: nil)", "predicateForReminders(in: .none)", "predicateForReminders(in : nil)",
                     "predicateForReminders( in: [])", "predicateForReminders(in: Optional.none)",
                     "func find(in calendars: [EKCalendar]? = nil)", "var scope: [EKCalendar]?=nil",
                     "func find(in scope: [EKCalendar]? = .none)", "var scope: [EKCalendar]? = Optional.none", "let scope: [EKCalendar]? = []"] {
            XCTAssertTrue(caught(text), text)
        }
        for text in ["predicateForReminders(in: [calendar])", "predicateForReminders(in: calendars)", "calendars: [calendar]",
                     "var calendars: [EKCalendar]?", "calendars: scope", "let named: [EKCalendar]? = nilIfEmpty(x)",
                     "let named: [EKCalendar]? = [calendar]", "let scope: [EKCalendar]? = nilScope",
                     "calendars: nilScope", "calendars: .noneOf"] {
            XCTAssertFalse(caught(text), text)
        }
    }

    /// The search behind `create_events_batch`'s `similar_events` reads only the row's calendar.
    func testTheSimilarEventsSearchQueriesOnlyTheCalendarItIsGiven() throws {
        let code = try manager()
        let body = try XCTUnwrap(SourceScan.body(of: "func findSimilarEvents(title: String, calendarIdentifier: String, excluding: Set<String> = [], limit: Int = 5) async throws -> [EKEvent] {", in: code))
        XCTAssertEqual(SourcePins.ranges(of: "guard let calendar = eventStore.calendar(withIdentifier: calendarIdentifier) else {", in: body).count, 1)
        XCTAssertEqual(SourcePins.ranges(ofPattern: #"events\(from: searched\.start, to: searched\.end, calendars: \[calendar\]\)"#, in: body).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "calendars:", in: body).count, 1, "one query, of that calendar")
        XCTAssertEqual(SourcePins.ranges(of: "SimilarEvents.select(allEvents, title: title, excluding: excluding, limit: limit,", in: body).count, 1)
    }

    /// The adapter the batch handler calls: the saved event's calendar is recorded, and the
    /// identifier the handler passes is the one the search reads (an in-memory store has no saved
    /// event to show either, so they are pinned here).
    func testTheAdapterRecordsTheSavedCalendarAndForwardsIt() throws {
        let adapter = SourceScan.collapsingWhitespace(try code(try SourceScan.sourcesDirectory().appendingPathComponent("EventWriteSource.swift")))
        XCTAssertEqual(SourcePins.ranges(of: "seriesIdentifier: seriesIdentifier, calendarIdentifier: event.calendar?.calendarIdentifier, calendarTitle: event.calendar?.title, availability: EventAvailabilityInput.name(of: event.availability), travelTimeMinutes: EventTravelTime.minutes(EventTravelTime.seconds(of: event)))", in: adapter).count, 1)
        XCTAssertEqual(SourcePins.ranges(of: "try await findSimilarEvents(title: title, calendarIdentifier: calendarIdentifier, excluding: excluding, limit: limit)", in: adapter).count, 1)
    }

    /// #591: `enumerateDayWindow` queries the store with whatever calendars it is handed; it has
    /// exactly two callers, `findOccurrence` and `dayReadings`, which hand it the series' calendar
    /// (`OccurrenceLookupWiringTests`). Without this count, a third caller handing it some other range or
    /// calendars would go unnoticed.
    func testTheDayWindowHasExactlyItsTwoCallers() throws {
        var named: [String: Int] = [:]
        for file in try SourceScan.swiftFiles() {
            let count = SourcePins.ranges(of: "enumerateDayWindow", in: try code(file)).count
            if count > 0 { named[file.lastPathComponent] = count }
        }
        XCTAssertEqual(named, ["EventKitManager.swift": 3], "its declaration and its two callers")
        let code = try manager()
        XCTAssertEqual(SourcePins.ranges(of: "enumerate: enumerateDayWindow, read:", in: code).count, 2)
        XCTAssertEqual(SourcePins.ranges(of: "private func enumerateDayWindow(", in: code).count, 1)
    }
}
