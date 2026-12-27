import Darwin
import Foundation
import XCTest
@testable import CheICalMCP

/// #345: the stdio server exited on stdin EOF before replying to a request it had already read
/// (the SDK's per-request task was not awaited, and the process ended when `server.run()`
/// returned). These spawn the built binary, write requests, close stdin at once, and read
/// stdout to EOF. Measured before the fix (v1.20/1.21): `initialize` then EOF got a reply 0 of 5
/// times. The no-request case must still exit by itself (`TCCDriftDetectorBannerTests` relies on
/// it).
final class StdioEOFDrainTests: XCTestCase {

    private struct Run {
        let stdoutLines: [String]
        let terminationStatus: Int32
        let exitedBySelf: Bool
        let seconds: TimeInterval
        /// The cap the child had to exit by itself within.
        let maxWait: TimeInterval
        /// True when the stdout or stderr drain wait hit `drainCap` (#417).
        let drainTimedOut: Bool
    }

    /// How long `run` waits for each output drain after the child is gone (#417).
    private static let drainCap: TimeInterval = 3

    /// #417: the child must exit by itself within its cap, and the drains must finish, judged
    /// through `HostLoad` before the output is read: on a host loaded past the threshold a timeout
    /// cannot tell "did not exit" from "too slow"; below it, it is still a failure.
    private func checkRunBounds(_ run: Run, _ what: String, file: StaticString = #filePath, line: UInt = #line) throws {
        try HostLoad.live.checkNotTimedOut(!run.exitedBySelf, bound: run.maxWait, "\(what) (the server should exit by itself on stdin EOF)", file: file, line: line)
        try HostLoad.live.checkNotTimedOut(run.drainTimedOut, bound: Self.drainCap, "\(what): output drain", file: file, line: line)
    }

    /// Spawn the binary, write `input`, close stdin at once, and wait for the child to exit by
    /// itself (capped at `maxWait`, then SIGKILL). stdout and stderr are drained off-thread.
    private func run(_ input: String, maxWait: TimeInterval = 20) throws -> Run {
        var env = ProcessInfo.processInfo.environment
        env["CHE_ICAL_MCP_NO_BANNER"] = "1"
        env["CHE_ICAL_MCP_NO_DISCLAIM"] = "1"
        let process = try LaunchedBinary.process(try LaunchedBinary.debugBuild(), environment: env)   // #600
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr

        let lock = NSLock()
        var out = Data()
        let outDone = DispatchSemaphore(value: 0)
        let errDone = DispatchSemaphore(value: 0)
        let outHandle = stdout.fileHandleForReading, errHandle = stderr.fileHandleForReading
        DispatchQueue(label: "StdioEOFDrainTests.out").async {
            while true {
                let chunk = outHandle.availableData
                if chunk.isEmpty { break }
                lock.lock(); out.append(chunk); lock.unlock()
            }
            outDone.signal()
        }
        DispatchQueue(label: "StdioEOFDrainTests.err").async {
            while !errHandle.availableData.isEmpty {}
            errDone.signal()
        }

        let start = Date()
        try process.run()
        try? stdout.fileHandleForWriting.close()
        try? stderr.fileHandleForWriting.close()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()

        let deadline = Date().addingTimeInterval(maxWait)
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let exitedBySelf = !process.isRunning
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let seconds = Date().timeIntervalSince(start)
        let stdoutDrainTimedOut = outDone.wait(timeout: .now() + Self.drainCap) == .timedOut
        let stderrDrainTimedOut = errDone.wait(timeout: .now() + Self.drainCap) == .timedOut
        lock.lock(); let text = String(decoding: out, as: UTF8.self); lock.unlock()
        return Run(stdoutLines: text.split(separator: "\n").map(String.init),
                   terminationStatus: process.terminationStatus, exitedBySelf: exitedBySelf, seconds: seconds,
                   maxWait: maxWait, drainTimedOut: stdoutDrainTimedOut || stderrDrainTimedOut)
    }

    /// The ids answered on stdout, from single replies and batch replies.
    private func ids(_ lines: [String]) -> Set<String> {
        Set(lines.flatMap { line -> [String] in
            guard let parsed = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else { return [] }
            let objects = (parsed as? [[String: Any]]) ?? [(parsed as? [String: Any]) ?? [:]]
            return objects.compactMap { object in
                guard object["result"] != nil || object["error"] != nil, let id = object["id"] else { return nil }
                return "\(id)"
            }
        })
    }

    private let initialize = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"eof-test","version":"0"}}}"#

    func testARequestReadBeforeEOFIsAnswered() throws {
        let run = try run(initialize + "\n")
        try checkRunBounds(run, "initialize then EOF")   // #417
        XCTAssertEqual(run.terminationStatus, 0)
        XCTAssertEqual(ids(run.stdoutLines), ["1"], "stdout: \(run.stdoutLines)")
    }

    // spec-example: edited-occurrence-addressing / the descriptions and the measured routes
    /// #682: the two descriptions as a client gets them. Every clause of them that says something was not measured, or
    /// not tested, is one of those below, whatever its wording; none is about a route for such an occurrence.
    func testTheListedDescriptionsSayNoRouteWasNotMeasured() throws {
        let run = try run(initialize + "\n" + #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"# + "\n")
        try checkRunBounds(run, "initialize, tools/list, then EOF")
        let answers = run.stdoutLines.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        let result = try XCTUnwrap(answers.first { $0["id"] as? Int == 2 }?["result"] as? [String: Any], "\(run.stdoutLines.count) lines")
        let tools = try XCTUnwrap(result["tools"] as? [[String: Any]])
        func description(_ tool: String) throws -> String { try XCTUnwrap(tools.first { $0["name"] as? String == tool }?["description"] as? String, tool) }
        func unmeasured(_ text: String) -> [String] {
            text.components(separatedBy: CharacterSet(charactersIn: ".;,()")).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.range(of: #"(?i)\b(un(measured|tested|verified)|(not|never|nor|no|n't)\b.*\b(measur|test|verif|check|known))"#, options: .regularExpression) != nil }
        }
        let update = try description("update_event"), move = try description("move_events_batch")
        XCTAssertEqual(unmeasured(update), [
            "and it is not checked or compared", "Exchange was not measured", "Google and Exchange were not measured",
            "and what it does there was not measured",   // where the digits read as one instant both ways
            "makes the same save from that occurrence and is not refused by this check", "that was not measured in this shape",   // span 'all'
            "and deleted_occurrences_note: an occurrence deleted on its own on or after that date was not checked and may have come back with the write",
            "how its rule end compares with its days was not measured",
            "one with occurrence_count or no end skips that end check but is still subject to the month-end refusal",
        ])
        XCTAssertEqual(unmeasured(move), ["not measured", "or not checkable is not removed"])   // the first: a move to another account (#503)
        XCTAssertTrue(update.contains("the rule answer gives a route through the series' identifier; the calendar_name answer gives, within one account, move_events_batch with span 'this'"))
        for added in ["this route has not been measured", "That was never tested", "it is untested", "nobody has measured it, which is not known"] {
            XCTAssertEqual(unmeasured(move + " " + added).count, 3, added)
        }
    }

    /// The issue's second shape: three requests and a notification, then EOF. Before the fix two
    /// replies came back instead of three.
    func testEveryRequestReadBeforeEOFIsAnswered() throws {
        let input = [
            initialize,
            #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
            #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#,
            #"{"jsonrpc":"2.0","id":3,"method":"ping"}"#,
        ].joined(separator: "\n") + "\n"
        let run = try run(input)
        try checkRunBounds(run, "four messages then EOF")   // #417
        XCTAssertEqual(run.terminationStatus, 0)
        XCTAssertEqual(ids(run.stdoutLines), ["1", "2", "3"], "stdout: \(run.stdoutLines.map { String($0.prefix(80)) })")
    }

    /// PR #409 verify round 2 (MEDIUM): an id the SDK decodes as `Int` above 9e15 was not recorded,
    /// so its reply was lost on EOF.
    func testALargeIntegerIdReadBeforeEOFIsAnswered() throws {
        let run = try run(#"{"jsonrpc":"2.0","id":10000000000000000,"method":"ping"}"# + "\n")
        try checkRunBounds(run, "a large integer id then EOF")   // #417
        XCTAssertEqual(ids(run.stdoutLines), ["10000000000000000"], "stdout: \(run.stdoutLines)")
    }

    /// A batch read before EOF is answered (the SDK handles it inline).
    func testABatchReadBeforeEOFIsAnswered() throws {
        let run = try run(#"[{"jsonrpc":"2.0","id":5,"method":"ping"},{"jsonrpc":"2.0","id":6,"method":"tools/list"}]"# + "\n")
        try checkRunBounds(run, "a batch then EOF")   // #417
        XCTAssertEqual(ids(run.stdoutLines), ["5", "6"], "stdout: \(run.stdoutLines.map { String($0.prefix(80)) })")
    }

    /// No request: EOF still ends the server at once, without waiting for the drain timeout.
    func testWithNoRequestEOFStillEndsTheServer() throws {
        let run = try run("")
        try checkRunBounds(run, "no request")   // #417
        // The run is complete once its bounds pass, so these come before the duration check.
        XCTAssertEqual(run.terminationStatus, 0)
        XCTAssertTrue(run.stdoutLines.isEmpty, "stdout: \(run.stdoutLines)")
        try HostLoad.live.checkWithinBound(run.seconds, bound: 10, "EOF with no request (it must not wait for the drain timeout)")
    }

    /// MCP 2026-07-28 has no handshake: every request names the version. The tests above use an older revision.
    func testTheRevisionWithoutAHandshakeIsServed() throws {
        let meta = #""params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}"#
        let run = try run(["server/discover", "tools/list"].enumerated().map { index, method in
            #"{"jsonrpc":"2.0","id":\#(index + 1),"method":"\#(method)",\#(meta)}"# + "\n"
        }.joined())
        try checkRunBounds(run, "two requests of 2026-07-28 then EOF")
        XCTAssertEqual(run.terminationStatus, 0)
        let answers = try run.stdoutLines.compactMap { try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        func result(_ id: Int) -> [String: Any]? { answers.first { $0["id"] as? Int == id }?["result"] as? [String: Any] }
        XCTAssertTrue((result(1)?["supportedVersions"] as? [String])?.contains("2026-07-28") == true, "\(answers)".prefix(400).description)
        XCTAssertEqual((result(2)?["tools"] as? [Any])?.count, CheICalMCPServer.defineTools().count)
    }

    /// swift-sdk before 1.0 woke every idle server up every 10 ms. Not a timing test: a server that is blocked until
    /// input arrives has an interval in which it was not scheduled, however busy the Mac is.
    func testAnIdleServerIsNotScheduled() throws {
        var env = ProcessInfo.processInfo.environment
        env["CHE_ICAL_MCP_NO_BANNER"] = "1"
        env["CHE_ICAL_MCP_NO_DISCLAIM"] = "1"
        let process = try LaunchedBinary.process(try LaunchedBinary.debugBuild(), environment: env)
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        try process.run()
        addTeardownBlock { kill(process.processIdentifier, SIGKILL); process.waitUntilExit() }
        try stdin.fileHandleForWriting.write(contentsOf: Data((initialize + "\n").utf8))
        XCTAssertFalse(stdout.fileHandleForReading.availableData.isEmpty, "the answer to initialize: the server is running")

        func switches() throws -> Int32 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            XCTAssertEqual(proc_pidinfo(process.processIdentifier, PROC_PIDTASKINFO, 0, &info, size), size)
            return info.pti_csw
        }
        var counts: [Int32] = []
        for _ in 0..<20 where counts.last != 0 {
            let before = try switches()
            Thread.sleep(forTimeInterval: 0.5)
            counts.append(try switches() - before)
        }
        XCTAssertEqual(counts.last, 0, "context switches in each interval: \(counts)")
        try stdin.fileHandleForWriting.close()
        withExtendedLifetime(stdout) {}
    }
}
