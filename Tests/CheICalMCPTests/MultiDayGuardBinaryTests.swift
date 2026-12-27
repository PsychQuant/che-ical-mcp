import XCTest
@testable import CheICalMCP

/// #743: `--check-event-input` as a process, and the hook script around it (`plugin/hooks/multi-day-guard.sh`).
/// The judgement itself is in `MultiDayGuardTests`. No calendar is read.
final class MultiDayGuardBinaryTests: XCTestCase {
    private var work: URL!
    private var dataDirectory: String?
    private let tool = "mcp__plugin_che-ical-mcp_ical__create_events_batch"
    private let week = #"{"title":"t","calendar_name":"c","start_time":"2026-10-26","end_time":"2026-10-31"}"#

    override func setUpWithError() throws {
        try super.setUpWithError()
        work = FileManager.default.temporaryDirectory.appendingPathComponent("MultiDayGuardBinaryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work.appendingPathComponent("bin"), withIntermediateDirectories: true)
        dataDirectory = work.path
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: work)
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func run(_ executable: URL, _ arguments: [String], input: String) throws -> (status: Int32, output: String) {
        var environment = ["PATH": "/usr/bin:/bin", "HOME": work.path, "TZ": "Asia/Taipei"]
        environment["CLAUDE_PLUGIN_DATA"] = dataDirectory
        let process = try LaunchedBinary.process(executable, arguments: arguments, environment: environment,
                                                 running: try LaunchedBinary.debugBuild())
        // files, not pipes: the input and the answer of a batch are larger than a pipe's buffer
        let inputFile = work.appendingPathComponent("in"), outputFile = work.appendingPathComponent("out")
        try Data(input.utf8).write(to: inputFile)
        try Data().write(to: outputFile)
        process.standardInput = try FileHandle(forReadingFrom: inputFile)
        process.standardOutput = try FileHandle(forWritingTo: outputFile)
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        let timedOut = exited.wait(timeout: .now() + 30) == .timedOut
        if timedOut {
            kill(process.processIdentifier, SIGKILL)
            _ = exited.wait(timeout: .now() + 5)
        }
        try HostLoad.live.checkNotTimedOut(timedOut, bound: 30, "\(executable.lastPathComponent) with a hook input")
        return (process.terminationStatus, try String(contentsOf: outputFile, encoding: .utf8))
    }

    private func reason(_ output: String) throws -> String? {
        guard !output.isEmpty else { return nil }
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: [String: String]])
        XCTAssertEqual(object["hookSpecificOutput"]?["permissionDecision"], "deny")
        return object["hookSpecificOutput"]?["permissionDecisionReason"]
    }

    private var periodCall: String { #"{"session_id":"s","tool_name":"\#(tool)","tool_input":{"events":[\#(week)]}}"# }

    private func hook(_ input: String? = nil) throws -> (status: Int32, output: String) {
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("plugin/hooks/multi-day-guard.sh")
        return try run(URL(fileURLWithPath: "/bin/bash"), [script.path], input: input ?? periodCall)
    }

    /// No byte on stdout and exit 0.
    private func assertSilent(_ input: String? = nil, script: String = "", file: StaticString = #filePath, line: UInt = #line) throws {
        let (status, output) = try hook(input)
        XCTAssertEqual(status, 0, "\(input ?? "")\(script)", file: file, line: line)
        XCTAssertEqual(output, "", "\(input ?? "")\(script)", file: file, line: line)
    }

    private var installed: URL { work.appendingPathComponent("bin/CheICalMCP") }

    private func linkTheBuiltBinary() throws {
        try FileManager.default.createSymbolicLink(at: installed, withDestinationURL: try LaunchedBinary.debugBuild())
    }

    private func install(_ script: String) throws {
        try Data(("#!/bin/bash\n" + script + "\n").utf8).write(to: installed)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: installed.path)
    }

    // MARK: - The hook

    // spectra-scenario: multi-day-period-guard / The binary refuses / the hook with the built binary
    func testTheHookWithTheBuiltBinary() throws {
        try linkTheBuiltBinary()
        let (status, output) = try hook()
        XCTAssertEqual(status, 0)
        XCTAssertTrue(try XCTUnwrap(try reason(output)).contains(#"start_time: "2026-10-26", end_time: "2026-10-31""#), output)
    }

    // spectra-scenario: multi-day-period-guard / The binary cannot answer / a missing binary, an older one and one that ends with status 2
    func testABinaryThatCannotAnswer() throws {
        try assertSilent()
        let refusal = #"{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"x"}}"#
        let answer = "echo '\(refusal)'"
        // an older binary is not started at all: it would run as a server
        try install("touch \"$HOME/started\"; \(answer)")
        try assertSilent()
        XCTAssertFalse(FileManager.default.fileExists(atPath: work.appendingPathComponent("started").path))
        try install("\(answer); exit 2 # --check-event-input")
        try assertSilent()
        try install("\(answer) # --check-event-input")
        XCTAssertEqual(try hook().output, refusal + "\n", "the fake is reached, so the cases above test the hook")
    }

    /// The calls of the spec's Examples that pass: no byte on stdout and exit 0, through the hook and the binary.
    // spectra-scenario: multi-day-period-guard / The period is sent as an all-day event / five all-day days
    // spectra-scenario: multi-day-period-guard / The record cannot be kept / no data directory
    // spectra-scenario: multi-day-period-guard / An event only crosses midnight / a night shift
    // spectra-scenario: multi-day-period-guard / Only one side is given / an update of the end alone
    // spectra-scenario: multi-day-period-guard / A value names no instant / four values that cannot be read
    // spectra-scenario: multi-day-period-guard / The hook cannot read its input / malformed input
    func testACallThatPassesPrintsNothing() throws {
        try linkTheBuiltBinary()
        func event(_ tool: String, _ input: String) -> String {
            #"{"session_id":"s","tool_name":"mcp__plugin_che-ical-mcp_ical__\#(tool)","tool_input":\#(input)}"#
        }
        func row(_ start: String, _ end: String, _ more: String = "") -> String {
            event("create_event", #"{"title":"t","calendar_name":"c","start_time":"\#(start)","end_time":"\#(end)"\#(more)}"#)
        }
        for input in [
            row("2026-10-26", "2026-10-31", #","all_day":true"#),
            row("2026-10-26T22:00:00+08:00", "2026-10-27T07:00:00+08:00"),
            event("update_event", #"{"event_id":"x","end_time":"2026-10-30T23:59:59+08:00"}"#),
            row("2026-10-26T00:00:00PST", "2026-10-31T00:00:00+08:00"),
            row("2026-03-29T02:30:00", "2026-03-31T02:29:59", #","timezone":"Europe/Berlin""#),
            row("2026-10-26", "2026-10-31", #","timezone":"No/Such""#),
            row("2026-10-26", "2026-10-31", #","all_day":"true""#),
            "not json", "[]", #"{"tool_input": 3}"#, "", event("create_events_batch", #"{"events":"x"}"#),
            row("2026-10-26", "2026-10-31").replacingOccurrences(of: #""title":"t""#, with: #""title":42"#),
            row("2026-10-26", "2026-10-31").replacingOccurrences(of: #""session_id""#, with: #""extra":NaN,"session_id""#),
        ] {
            try assertSilent(input)
        }
        // a long event: refused, then silent; and silent from the start without a data directory
        let long = row("2026-10-26T09:00:00+08:00", "2026-10-28T09:00:00+08:00")
        XCTAssertNotNil(try reason(try hook(long).output))
        try assertSilent(long)
        dataDirectory = nil
        try assertSilent(long.replacingOccurrences(of: #""s""#, with: #""other""#))
        XCTAssertNotNil(try reason(try hook().output), "a period is refused all the same")
    }

    /// No regular file is opened: a named pipe would never answer.
    func testANamedPipeInPlaceOfTheBinary() throws {
        XCTAssertEqual(mkfifo(installed.path, 0o755), 0)
        try assertSilent()
    }

    func testTheOptionExitsWithZeroWhenItCannotReadItsInput() throws {
        let process = try LaunchedBinary.process(try LaunchedBinary.debugBuild(), arguments: [MultiDayGuard.option])
        process.standardInput = FileHandle(fileDescriptor: open(work.path, O_RDONLY), closeOnDealloc: true)   // a folder: reading fails
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        XCTAssertEqual(output.fileHandleForReading.readDataToEndOfFile(), Data())
    }

    // MARK: - Random rows

    /// Rows built from their answer: a period of known days in a known zone, or an event with clock times. The days
    /// come from the construction, the lengths from Calendar, neither from the guard.
    ///
    /// Zones whose clocks change are judged in this process: the test runner can carry another version of the time
    /// zone data than the system, which the launched binary uses (2026b and 2026f differ on Havana's winter 2026-27).
    func testTwoThousandRandomRows() throws {
        try checkRandomRows(seed: 743, zones: ["Asia/Taipei", "Europe/Berlin", "America/New_York", "America/Havana", "Australia/Lord_Howe", "UTC"]) {
            try reason(MultiDayGuard.answer(to: Data($0.utf8), dataDirectory: nil, macZone: .gmt, now: Date()) ?? "")
        }
    }

    // spectra-scenario: multi-day-period-guard / Rows of any offsets and zones / two thousand random rows
    func testTwoThousandRandomRowsThroughTheHook() throws {
        try linkTheBuiltBinary()
        try checkRandomRows(seed: 7_430, zones: ["Asia/Taipei", "Asia/Tokyo", "UTC"]) {
            let (status, output) = try hook($0)
            XCTAssertEqual(status, 0)
            return try reason(output)
        }
    }

    private func checkRandomRows(seed: UInt64, zones: [String], judge: (String) throws -> String?) throws {
        var random = SeededGenerator(seed: seed)
        var rows: [String] = [], expected: [Int: String] = [:]
        while rows.count < 2_000 {
            let zone = TimeZone(identifier: zones.randomElement(using: &random)!)!
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = .gmt
            let first = utc.date(from: DateComponents(year: 2026, month: 1, day: 1))! + 86_400 * Double(Int.random(in: 0..<1_500, using: &random))
            let count = Int.random(in: 0...9, using: &random)
            let isPeriod = Bool.random(using: &random)
            let start = isPeriod ? [0, 0, 105, 540].randomElement(using: &random)! * 60 : Int.random(in: 60...1_300, using: &random) * 60
            // the end's day and second of the day
            var endDay = first + 86_400 * Double(count), end = start
            if isPeriod {
                end = start - [0, 1, 60].randomElement(using: &random)!
                if start == 0, end < 0 { end += 86_400; endDay -= 86_400 }
                if start != 0, end == start { end -= 1 }
            } else {
                end = Int.random(in: 60...1_300, using: &random) * 60
                guard (5...55).contains(((end - start) / 60 % 60 + 60) % 60) else { continue }
            }
            func instant(_ day: Date, _ second: Int) -> Date? {
                var parts = utc.dateComponents([.year, .month, .day], from: day)
                (parts.hour, parts.minute, parts.second) = (second / 3_600, second / 60 % 60, second % 60)
                guard let date = calendar.date(from: parts) else { return nil }
                let back = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                return back.day == parts.day && back.hour == parts.hour && back.minute == parts.minute ? date : nil   // nil: skipped
            }
            guard let from = instant(first, start), let to = instant(endDay, end) else { continue }

            let offset = Int.random(in: -12...14, using: &random)
            let withOffset = Bool.random(using: &random)
            func written(_ date: Date) -> String {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = withOffset ? TimeZone(secondsFromGMT: offset * 3_600)! : zone
                formatter.dateFormat = withOffset ? "yyyy-MM-dd'T'HH:mm:ssxxx" : "yyyy-MM-dd'T'HH:mm:ss"
                return formatter.string(from: date)
            }
            let (a, b) = (written(from), written(to))
            if isPeriod, to.timeIntervalSince(from) >= 86_400 {
                func name(_ day: Date) -> String { String(day.formatted(.iso8601).prefix(10)) }
                expected[rows.count] = "- events[\(rows.count)]: \(a) to \(b) -> all_day: true, "
                    + "start_time: \"\(name(first))\", end_time: \"\(name(first + 86_400 * Double(count)))\""
            }
            rows.append(#"{"title":"t","calendar_name":"c","start_time":"\#(a)","end_time":"\#(b)","timezone":"\#(zone.identifier)"}"#)
        }
        XCTAssertGreaterThan(expected.count, 500)
        let why = try XCTUnwrap(try judge(#"{"session_id":"s","tool_name":"\#(tool)","tool_input":{"events":[\#(rows.joined(separator: ","))]}}"#))
        var listed: [Int: String] = [:]
        for line in why.split(separator: "\n") {
            if let index = line.firstMatch(of: /^- events\[(\d+)\]/)?.1 { listed[Int(index)!] = String(line) }
        }
        for index in rows.indices where listed[index] != expected[index] {
            XCTFail("seed \(seed), row \(index) \(rows[index])\nlisted   \(listed[index] ?? "no")\nexpected \(expected[index] ?? "no")")
            return
        }
    }

    /// Damaged input never ends the process in another way than an answer or nothing: every byte string is judged here,
    /// in this process, where a trap would end the run.
    func testDamagedInputIsAnsweredOrPassed() throws {
        var random = SeededGenerator(seed: 7_431)
        let input = Array(#"{"session_id":"s","tool_name":"\#(tool)","tool_input":{"events":[\#(week),{"title":"t","calendar_name":"c","start_time":"2026-10-26T00:00:00+08:00","end_time":"2026-10-31T23:59:59Z","timezone":"UTC","all_day":false}]}}"#.utf8)
        let bytes = Array(#"0123456789-+:TZ"{}[],.eE \u"#.utf8) + [0, 0xFF, 0xE4]
        for _ in 0..<3_000 {
            var damaged = input
            for _ in 0..<Int.random(in: 1...4, using: &random) {
                damaged[Int.random(in: 0..<damaged.count, using: &random)] = bytes.randomElement(using: &random)!
            }
            let answer = MultiDayGuard.answer(to: Data(damaged), dataDirectory: nil, macZone: .gmt, now: Date())
            XCTAssertTrue(answer?.hasPrefix(#"{"hookSpecificOutput":"#) ?? true)
        }
    }
}
