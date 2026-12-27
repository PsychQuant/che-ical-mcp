import XCTest
@testable import CheICalMCP

/// #743: the judgement behind `--check-event-input`, the plugin's hook that keeps a period of days from being
/// written as a timed event. Contract: openspec/specs/multi-day-period-guard/spec.md. The process and the hook
/// script are in `MultiDayGuardBinaryTests`, the documents in `MultiDayGuardDocsTests`.
final class MultiDayGuardTests: XCTestCase {
    private var data: URL!
    private let taipei = TimeZone(identifier: "Asia/Taipei")!
    private let plugin = "mcp__plugin_che-ical-mcp_ical__"

    override func setUpWithError() throws {
        try super.setUpWithError()
        data = FileManager.default.temporaryDirectory.appendingPathComponent("MultiDayGuardTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: data)
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func answer(raw: String, directory: String?, zone: TimeZone? = nil, now: Date = Date()) -> String? {
        MultiDayGuard.answer(to: Data(raw.utf8), dataDirectory: directory, macZone: zone ?? taipei, now: now)
    }

    /// The reason of a refusal, nil when the call passes. The whole answer must be one object with the documented fields.
    private func reason(_ tool: String, _ input: String, session: String = "s", server: String? = nil,
                        directory: String?? = nil, zone: TimeZone? = nil, now: Date = Date(),
                        file: StaticString = #filePath, line: UInt = #line) throws -> String? {
        let raw = #"{"session_id":"\#(session)","hook_event_name":"PreToolUse","tool_name":"\#(server ?? plugin)\#(tool)","tool_input":\#(input)}"#
        guard let text = answer(raw: raw, directory: directory ?? data.path, zone: zone, now: now) else { return nil }
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], file: file, line: line)
        XCTAssertEqual(Array(object.keys), ["hookSpecificOutput"], file: file, line: line)
        let inner = try XCTUnwrap(object["hookSpecificOutput"] as? [String: Any], file: file, line: line)
        XCTAssertEqual(inner["hookEventName"] as? String, "PreToolUse", file: file, line: line)
        XCTAssertEqual(inner["permissionDecision"] as? String, "deny", file: file, line: line)
        return try XCTUnwrap(inner["permissionDecisionReason"] as? String, file: file, line: line)
    }

    private func reason(_ input: String, session: String = "s", server: String? = nil, directory: String?? = nil,
                        zone: TimeZone? = nil, now: Date = Date(),
                        file: StaticString = #filePath, line: UInt = #line) throws -> String? {
        try reason("create_event", input, session: session, server: server, directory: directory, zone: zone, now: now,
                   file: file, line: line)
    }

    private func row(_ start: String, _ end: String, _ more: String = "") -> String {
        #"{"title":"t","calendar_name":"c","start_time":"\#(start)","end_time":"\#(end)"\#(more)}"#
    }

    private func batch(_ rows: [String]) -> String { #"{"events":[\#(rows.joined(separator: ","))]}"# }

    private func days(_ first: String, _ after: String) -> String {
        "-> all_day: true, start_time: \"\(first)\", end_time: \"\(after)\""
    }

    /// A period: refused twice, with these all-day dates and no second try.
    private func assertPeriod(_ input: String, _ first: String, _ after: String, zone: TimeZone? = nil,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        for _ in 0..<2 {
            let why = try XCTUnwrap(try reason(input, zone: zone, file: file, line: line), "not refused", file: file, line: line)
            XCTAssertTrue(why.contains(days(first, after)), why, file: file, line: line)
            XCTAssertFalse(why.contains("unchanged"), why, file: file, line: line)
        }
    }

    private func assertPasses(_ input: String, zone: TimeZone? = nil,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        try assertPasses("create_event", input, zone: zone, file: file, line: line)
    }

    private func assertPasses(_ tool: String, _ input: String, zone: TimeZone? = nil,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertNil(try reason(tool, input, zone: zone, file: file, line: line), file: file, line: line)
    }

    private var week: String { row("2026-10-26T00:00:00+08:00", "2026-10-30T23:59:59+08:00") }
    private var period: String { row("2026-10-26T00:00:00", "2026-10-31T00:00:00") }
    private var hour: String { row("2026-10-26T10:00:00", "2026-10-26T11:00:00") }
    private var long: String { row("2026-10-26T09:00:00+08:00", "2026-10-28T09:00:00+08:00") }

    // MARK: - A period of whole days

    // spectra-scenario: multi-day-period-guard / A week is sent from midnight to the last second / five days from midnight
    func testFiveDaysFromMidnight() throws {
        try assertPeriod(week, "2026-10-26", "2026-10-31")
    }

    // spectra-scenario: multi-day-period-guard / A week is sent with a shifted start / five days from 01:45
    func testFiveDaysFrom0145() throws {
        try assertPeriod(row("2026-12-21T01:45:00+08:00", "2026-12-26T01:44:59+08:00"), "2026-12-21", "2026-12-26")
    }

    func testTheFormsAPeriodIsWrittenIn() throws {
        try assertPeriod(period, "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-26", "2026-10-31"), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-26T00:00:00", "2026-10-30T23:59:00"), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-26T00:00:00", "2026-10-30T23:59:30"), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-26T00:00:00", "2026-10-27T00:00:00"), "2026-10-26", "2026-10-27")
        try assertPeriod(row("2026-10-26T09:00:00", "2026-10-29T08:59:00"), "2026-10-26", "2026-10-29")
        try assertPeriod(row("2026-12-28T00:00:00", "2027-01-03T23:59:59"), "2026-12-28", "2027-01-04")
        try assertPeriod(row("2026-10-26", "2026-10-31", #","all_day":false"#), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-26", "2026-10-31", #","all_day":null,"timezone":null"#), "2026-10-26", "2026-10-31")
    }

    func testTheClockOfTheReadZoneComesFirst() throws {
        try assertPeriod(row("2026-10-25T16:00:00Z", "2026-10-30T15:59:59Z"), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-25T15:00:00Z", "2026-10-30T15:00:00Z", #","timezone":"Asia/Tokyo""#), "2026-10-26", "2026-10-31")
    }

    func testTheClockAsWrittenIsReadWhenTheReadZoneShowsNoShape() throws {
        try assertPeriod(row("2026-10-26T00:00:00+09:00", "2026-10-31T00:00:00+09:00"), "2026-10-26", "2026-10-31")
        try assertPeriod(row("2026-10-24T00:00:00+02:00", "2026-10-27T00:00:00+01:00"), "2026-10-24", "2026-10-27")
        try assertPeriod(row("2026-10-24T00:00:00+02:00", "2026-10-26T23:59:59+01:00"), "2026-10-24", "2026-10-27")
        try assertPeriod(row("2026-10-26T00:00:00-0400", "2026-10-31T00:00:00-0400"), "2026-10-26", "2026-10-31")
    }

    /// The server's parser takes these offsets (`+08:60` as +08:00, `+25:00` as +02:00), so the call would be written.
    func testOffsetsTheServerReadsInItsOwnWay() throws {
        for offset in ["+08", "+0800", "+08:60", "+25:00", "GMT+8", "+08:00:30"] {
            try assertPeriod(row("2026-10-26T00:00:00\(offset)", "2026-10-31T00:00:00\(offset)"), "2026-10-26", "2026-10-31")
        }
    }

    func testAPeriodAcrossAClockChangeInItsOwnZone() throws {
        let berlin = #","timezone":"Europe/Berlin""#
        try assertPeriod(row("2026-10-24T09:00:00", "2026-10-27T08:59:59", berlin), "2026-10-24", "2026-10-27")
        try assertPeriod(row("2026-03-27", "2026-03-31", berlin), "2026-03-27", "2026-03-31")
    }

    // spectra-scenario: multi-day-period-guard / One period written in two ways / five days less a second in UTC and in +01:00
    func testOnePeriodWrittenInTwoWays() throws {
        try assertPeriod(row("2026-12-20T17:45:00Z", "2026-12-25T17:44:59Z"), "2026-12-21", "2026-12-26")
        try assertPeriod(row("2026-12-20T18:45:00+01:00", "2026-12-25T18:44:59+01:00"), "2026-12-21", "2026-12-26")
    }

    // spectra-scenario: multi-day-period-guard / The clock is set back at the end / midnight at +14:00 to the second midnight in Havana
    func testTheSecondMidnightInHavana() throws {
        try assertPeriod(row("2025-11-01T00:00:00+14:00", "2025-11-02T00:00:00-05:00", #","timezone":"America/Havana""#),
                         "2025-11-01", "2025-11-03")
    }

    // spectra-scenario: multi-day-period-guard / The clock is set back at the end / a day of 25 hours in Havana
    func testADayOf25HoursInHavana() throws {
        try assertPeriod(row("2025-11-01T00:00:00-04:00", "2025-11-02T00:00:00-05:00", #","timezone":"America/Havana""#),
                         "2025-11-01", "2025-11-02")
    }

    // spectra-scenario: multi-day-period-guard / The clock is set back at the end / a clock set back three hours
    func testAClockSetBackThreeHours() throws {
        try assertPeriod(row("2023-03-08T09:00:00+11:00", "2023-03-10T08:59:59+08:00", #","timezone":"Antarctica/Casey""#),
                         "2023-03-08", "2023-03-10")
    }

    // spectra-scenario: multi-day-period-guard / Midnight lies between the two clocks / from half a minute after midnight to half a minute before it
    func testMidnightBetweenTheTwoClocks() throws {
        try assertPeriod(row("2026-10-26T00:00:30Z", "2026-10-30T23:59:30Z", #","timezone":"UTC""#), "2026-10-26", "2026-10-31")
        try assertPasses(row("2026-10-26T00:00:30Z", "2026-10-26T23:59:30Z", #","timezone":"UTC""#))
        // two minutes before: clock times
        XCTAssertNotNil(try reason(row("2026-10-26T00:00:30Z", "2026-10-30T23:58:30Z", #","timezone":"UTC""#)))
        XCTAssertNil(try reason(row("2026-10-26T00:00:30Z", "2026-10-30T23:58:30Z", #","timezone":"UTC""#)))
    }

    // spectra-scenario: multi-day-period-guard / The two ends are midnights of far apart offsets / midnight at +14:00 to midnight at -12:00
    func testMidnightsOfFarApartOffsets() throws {
        try assertPeriod(row("2026-10-26T00:00:00+14:00", "2026-10-26T00:00:00-12:00", #","timezone":"UTC""#), "2026-10-26", "2026-10-27")
        // 38 hours are two days, 35 are one
        try assertPeriod(row("2026-10-26T00:00:00+14:00", "2026-10-27T00:00:00Z", #","timezone":"UTC""#), "2026-10-26", "2026-10-28")
        try assertPeriod(row("2026-10-26T00:00:00+11:00", "2026-10-27T00:00:00Z", #","timezone":"UTC""#), "2026-10-26", "2026-10-27")
        // midnight in the read zone too: its days come first
        try assertPeriod(row("2026-10-26T00:00:00+14:00", "2026-10-26T00:00:00-10:00", #","timezone":"Pacific/Honolulu""#), "2026-10-25", "2026-10-26")
        // midnight in the read zone, the shape only on the clocks as written
        try assertPeriod(row("2026-10-26T00:00:00Z", "2026-10-31T00:00:00-01:00", #","timezone":"UTC""#), "2026-10-26", "2026-10-31")
    }

    func testAPeriodAtTheStartOfTheCalendar() throws {
        XCTAssertNotNil(try reason(row("0001-01-01T00:00:00+08:00", "0001-01-09T00:00:00+08:00", #","timezone":"UTC""#)))
    }

    /// Two days less a second, but over a clock change the clocks read 09:00 and 07:59:59: clock times, not a shape.
    func testTheClocksDecideNotTheLength() throws {
        let shifted = row("2026-10-24T09:00:00", "2026-10-26T07:59:59", #","timezone":"Europe/Berlin""#)
        XCTAssertFalse(try XCTUnwrap(try reason(shifted)).contains("->"))
        XCTAssertNil(try reason(shifted))
    }

    // MARK: - Batches

    // spectra-scenario: multi-day-period-guard / One row of a batch is a period / the second of three rows
    func testTheSecondOfThreeRows() throws {
        let why = try XCTUnwrap(try reason("create_events_batch", batch([hour, period, hour])))
        XCTAssertTrue(why.contains("events[1]: 2026-10-26T00:00:00 to 2026-10-31T00:00:00 " + days("2026-10-26", "2026-10-31")), why)
        XCTAssertFalse(why.contains("events[0]") || why.contains("events[2]"), why)
        XCTAssertTrue(why.contains("Nothing of this batch was written"), why)
    }

    func testAPeriodHidesTheSecondTryOfALongEvent() throws {
        for _ in 0..<2 {
            let why = try XCTUnwrap(try reason("create_events_batch", batch([long, period])))
            XCTAssertFalse(why.contains("unchanged") || why.contains("events[0]"), why)
        }
    }

    // spectra-scenario: multi-day-period-guard / Many rows of a batch are periods / eleven periods in one batch
    func testElevenPeriods() throws {
        let rows = Array(repeating: period, count: 10) + [row("2026-11-02", "2026-11-07")]
        let why = try XCTUnwrap(try reason("create_events_batch", batch(rows)))
        XCTAssertTrue(why.contains("events[10]: 2026-11-02 to 2026-11-07 " + days("2026-11-02", "2026-11-07")), why)
    }

    func testARowThatCannotBeJudgedHidesNoOther() throws {
        let rows = [row("x", "y"), row("2026-10-26", "2026-10-31", #","colour":"red""#), "3", period]
        let why = try XCTUnwrap(try reason("create_events_batch", batch(rows)))
        XCTAssertTrue(why.contains("events[3]"), why)
        XCTAssertFalse(why.contains("events[1]"), why)
        try assertPasses("create_events_batch", batch([hour, hour]))
    }

    func testTheAllDayFormPasses() throws {
        try assertPasses(row("2026-10-26", "2026-10-31", #","all_day":true"#))
        try assertPasses("update_event", #"{"event_id":"x","all_day":true,"start_time":"2026-10-26","end_time":"2026-10-31"}"#)
    }

    // MARK: - A long event with clock times

    // spectra-scenario: multi-day-period-guard / A continuous event is sent twice / a 48-hour event
    func testA48HourEventPassesTheSecondTime() throws {
        let why = try XCTUnwrap(try reason(long))
        for part in ["unchanged", "without a break", "the user gave these clock times", "send it with all_day: true", "one event for each"] {
            XCTAssertTrue(why.contains(part), "\(part): \(why)")
        }
        XCTAssertFalse(why.contains("events["), why)
        XCTAssertNil(try reason(long))
    }

    func testAnUpdateGetsNoAdviceAboutTheEventItCannotSee() throws {
        let update = #"{"event_id":"x","start_time":"2026-10-26T09:00:00","end_time":"2026-10-28T09:00:00"}"#
        let why = try XCTUnwrap(try reason("update_event", update))
        XCTAssertFalse(why.contains("already all-day"), why)
        XCTAssertNil(try reason("update_event", update))
    }

    // spectra-scenario: multi-day-period-guard / Another call or another session does not inherit the pass / a changed end time
    func testAChangedCallAndAnotherSessionAreRefused() throws {
        XCTAssertNotNil(try reason(long))
        XCTAssertNotNil(try reason(row("2026-10-26T09:00:00+08:00", "2026-10-28T10:00:00+08:00")))
        XCTAssertNotNil(try reason(long, session: "other"))
        XCTAssertNotNil(try reason("create_events_batch", batch([long])))
        XCTAssertNil(try reason("create_events_batch", batch([long])))
    }

    // spectra-scenario: multi-day-period-guard / The other server name does not inherit the pass / the same input under the other server name
    func testTheOtherServerNameIsRefused() throws {
        XCTAssertNotNil(try reason(long))
        XCTAssertNotNil(try reason(long, server: "mcp__che-ical-mcp__"))
    }

    func testTheThresholdIs24Hours() throws {
        XCTAssertNotNil(try reason(row("2026-10-26T09:00:00+08:00", "2026-10-27T09:00:00+08:00")))
        try assertPasses(row("2026-10-26T09:00:00+08:00", "2026-10-27T08:59:58+08:00"))
        // the length is between instants: 24.5 hours while the clock moved 23.5
        XCTAssertNotNil(try reason(row("2026-10-24T09:00:00+02:00", "2026-10-25T08:30:00+01:00", #","timezone":"Europe/Berlin""#)))
    }

    // MARK: - The record

    private var folder: URL { data.appendingPathComponent("multi-day-guard") }

    func testTheRecordHoldsNothingAndLastsADay() throws {
        let now = Date()
        XCTAssertNotNil(try reason(long, now: now))
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(names.count, 1)
        XCTAssertNotNil(names[0].wholeMatch(of: /[0-9a-f]{64}/), names[0])
        let attributes = try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(names[0]).path)
        XCTAssertEqual(attributes[.size] as? Int, 0)
        XCTAssertNil(try reason(long, now: now.addingTimeInterval(86_000)))
        XCTAssertNotNil(try reason(long, now: now.addingTimeInterval(90_000)), "a day later it is refused again")
        XCTAssertNil(try reason(long, now: now.addingTimeInterval(90_001)), "and that refusal is a new record")
    }

    func testTheDayIsCountedInFullPrecision() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000.75)
        XCTAssertNotNil(try reason(long, now: now))
        XCTAssertNil(try reason(long, now: now.addingTimeInterval(86_399.5)))
        XCTAssertNotNil(try reason(long, now: now.addingTimeInterval(86_400.5)))
    }

    func testOfEqualCallsAtOneMomentOneIsRefused() throws {
        for now in [Date(), Date().addingTimeInterval(200_000)] {   // a new record, then one that is over a day old
            let raw = #"{"session_id":"s","tool_name":"\#(plugin)create_event","tool_input":\#(long)}"#
            let (path, zone, refusals) = (data.path, taipei, RefusalCount())
            DispatchQueue.concurrentPerform(iterations: 40) { _ in
                if MultiDayGuard.answer(to: Data(raw.utf8), dataDirectory: path, macZone: zone, now: now) != nil { refusals.add() }
            }
            XCTAssertEqual(refusals.value, 1)
        }
    }

    func testARecordHeldByAnotherProcessPassesAtOnce() throws {
        XCTAssertNotNil(try reason(long))
        let name = try XCTUnwrap(try FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        let held = open(folder.appendingPathComponent(name).path, O_RDWR)   // a lock belongs to the open file, not to the process
        defer { close(held) }
        XCTAssertEqual(flock(held, LOCK_EX), 0)
        let raw = Data(#"{"session_id":"s","tool_name":"\#(plugin)create_event","tool_input":\#(long)}"#.utf8)
        let (path, zone, answered) = (data.path, taipei, expectation(description: "answered without the lock"))
        DispatchQueue.global().async {
            XCTAssertNil(MultiDayGuard.answer(to: raw, dataDirectory: path, macZone: zone, now: Date().addingTimeInterval(200_000)))
            answered.fulfill()
        }
        wait(for: [answered], timeout: 5)
    }

    func testARecordThatCannotBeReadPasses() throws {
        XCTAssertNotNil(try reason(long))
        let name = try XCTUnwrap(try FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        try FileManager.default.setAttributes([.posixPermissions: 0o200], ofItemAtPath: folder.appendingPathComponent(name).path)
        XCTAssertNil(try reason(long, now: Date().addingTimeInterval(200_000)))
    }

    // spectra-scenario: multi-day-period-guard / Something else lies in the record folder / an old file and a folder
    func testAnOldFileAndAFolder() throws {
        XCTAssertNotNil(try reason(long))
        let name = try XCTUnwrap(try FileManager.default.contentsOfDirectory(atPath: folder.path).first)
        let taken = data.appendingPathComponent("taken"), filled = data.appendingPathComponent("filled")
        let old = taken.appendingPathComponent("multi-day-guard/" + String(repeating: "a", count: 64))
        let directory = taken.appendingPathComponent("multi-day-guard/" + name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: old)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: old.path)
        XCTAssertNil(try reason(long, directory: taken.path))
        XCTAssertEqual(try String(contentsOf: old, encoding: .utf8), "keep")
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
        XCTAssertNotNil(try reason(row("2026-10-26T09:00:00", "2026-10-28T11:00:00"), directory: taken.path), "another call has its own name")

        try FileManager.default.createDirectory(at: filled.appendingPathComponent("multi-day-guard"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: filled.appendingPathComponent("multi-day-guard/" + name))
        XCTAssertNil(try reason(long, directory: filled.path))
        XCTAssertNil(try reason(long, directory: filled.path, now: Date().addingTimeInterval(200_000)), "not a record, however old")
    }

    func testNoDataDirectory() throws {
        let linked = data.appendingPathComponent("linked"), target = data.appendingPathComponent("target")
        let closed = data.appendingPathComponent("closed"), file = data.appendingPathComponent("file")
        for url in [linked, target, closed, file] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        try FileManager.default.createSymbolicLink(at: linked.appendingPathComponent("multi-day-guard"), withDestinationURL: target)
        try Data().write(to: file.appendingPathComponent("multi-day-guard"))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: closed.path)
        for directory in [nil, "", "data", linked.path, closed.path, file.path] as [String?] {
            XCTAssertNil(try reason(long, directory: .some(directory)), directory ?? "nil")
            XCTAssertNotNil(try reason(week, directory: .some(directory)), "a period is still refused: \(directory ?? "nil")")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target.path), [])
    }

    func testNoSession() throws {
        for session in ["", #""session_id":"","#, #""session_id":3,"#] {
            XCTAssertNil(answer(raw: #"{\#(session)"tool_name":"\#(plugin)create_event","tool_input":\#(long)}"#, directory: data.path), session)
        }
    }

    // MARK: - What passes

    func testANightShift() throws {
        try assertPasses(row("2026-10-26T22:00:00+08:00", "2026-10-27T07:00:00+08:00"))
        try assertPasses(row("2026-10-26T00:00:00", "2026-10-26T23:59:59"))
        try assertPasses(row("2026-10-26T23:55:00+08:00", "2026-10-26T18:30:00-07:00"))
        try assertPasses(row("2026-10-26T10:00:00-07:00", "2026-10-27T20:00:00+08:00"))
        try assertPasses(row("2026-10-30T00:00:00", "2026-10-26T00:00:00"))
        try assertPasses(row("14:00", "15:00"))
    }

    func testAnUpdateOfTheEndAlone() throws {
        try assertPasses("update_event", #"{"event_id":"x","end_time":"2026-10-30T23:59:59+08:00"}"#)
        try assertPasses("update_event", #"{"event_id":"x","start_time":"2026-10-26T00:00:00+08:00"}"#)
        try assertPasses("update_event", #"{"event_id":"x","title":"new"}"#)
    }

    func testFourValuesThatCannotBeRead() throws {
        try assertPasses(row("2026-10-26T00:00:00PST", "2026-10-31T00:00:00+08:00"))
        try assertPasses(row("2026-10-26T00:00:00+08:00", "2026-10-31T00:00:00PST"))
        try assertPasses(row("2026-03-29T02:30:00", "2026-03-31T02:29:59", #","timezone":"Europe/Berlin""#))
        try assertPasses(row("2026-03-29T02:30:00", "2026-03-31T02:29:59"), zone: TimeZone(identifier: "Europe/Berlin"))
        try assertPasses(row("2026-10-26", "2026-10-31", #","timezone":"No/Such""#))
        for value in [#""true""#, "1", "0", "[]", "{}"] {
            try assertPasses(row("2026-10-26", "2026-10-31", #","all_day":\#(value)"#))
        }
        try assertPasses(row("2026-10-26", "2026-10-31", #","timezone":3"#))
        try assertPasses(row("2026-02-30", "2026-03-05"))
    }

    func testMalformedInput() throws {
        let call = #""session_id":"s","tool_name":"\#(plugin)create_event""#
        for raw in ["not json", "", "[]", "null", #"{"tool_input": 3}"#, #"{"tool_input": null}"#,
                    #"{"tool_name":"\#(plugin)create_events_batch","tool_input":{"events":"x"}}"#,
                    #"{"tool_name":7,"tool_input":\#(week)}"#,
                    #"{\#(call),"tool_input":{"title":42,"calendar_name":"c","start_time":"2026-10-26","end_time":"2026-10-31"}}"#,
                    #"{\#(call),"tool_input":{"title":"t","colour":"red","start_time":"2026-10-26","end_time":"2026-10-31"}}"#,
                    #"{\#(call),"extra":NaN,"tool_input":\#(week)}"#,
                    #"{"session_id":"s","tool_name":"mcp__other__create_event","tool_input":\#(week)}"#,
                    #"{"session_id":"s","tool_name":"\#(plugin)list_events","tool_input":\#(week)}"#] {
            XCTAssertNil(answer(raw: raw, directory: data.path), raw)
        }
    }
}

private final class RefusalCount: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func add() { lock.withLock { count += 1 } }
}
