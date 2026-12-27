import XCTest

/// #643: the test workflow is split into jobs that run side by side. These read `test.yml` and check that nothing
/// the repository tests was left out of it.
final class TestWorkflowJobsTests: XCTestCase {
    private func root() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// The jobs of the workflow, each with its lines. Comment lines are left out.
    private func jobs() throws -> [String: [String]] {
        let text = try String(contentsOf: root().appendingPathComponent(".github/workflows/test.yml"), encoding: .utf8)
        let lines = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        let start = try XCTUnwrap(lines.firstIndex(of: "jobs:"))
        var jobs: [String: [String]] = [:]
        var current = ""
        for line in lines[(start + 1)...] {
            if line.range(of: "^  [a-z]+:$", options: .regularExpression) != nil {
                current = String(line.dropFirst(2).dropLast())
                jobs[current] = []
            } else {
                jobs[current, default: []].append(line)
            }
        }
        return jobs
    }

    private func steps(_ lines: [String]) -> [String] {
        Array(lines.joined(separator: "\n").components(separatedBy: "\n      - name: ").dropFirst())
    }

    // spectra-scenario: ci-test-workflow / A test script or a Swift pass / what each job runs
    func testEveryTestScriptAndEverySwiftPassIsRun() throws {
        let jobs = try jobs()
        XCTAssertEqual(Set(jobs.keys), ["shell", "test", "buddhist"])
        let run = { (job: String, command: String) in
            (jobs[job] ?? []).filter { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "run: ", with: "") == command }.count
        }
        for folder in ["scripts/tests", "plugin/bin/tests"] {
            let scripts = try FileManager.default.contentsOfDirectory(atPath: root().appendingPathComponent(folder).path).filter { $0.hasSuffix(".sh") }
            XCTAssertFalse(scripts.isEmpty, folder)
            for script in scripts {
                XCTAssertEqual(run("shell", "bash \(folder)/\(script)"), 1, "\(folder)/\(script) is run once by the shell job")
            }
        }
        XCTAssertEqual(run("test", "swift build"), 1)
        XCTAssertEqual(run("test", "script -q /dev/null swift test --verbose 2>&1 | tee /tmp/swift-test.log"), 1)
        // The Havana step: the zone and the command in one step, and every class with a test that needs such a process.
        let havana = steps(try XCTUnwrap(jobs["test"])).filter { $0.contains("TZ: America/Havana") }
        XCTAssertEqual(havana.count, 1)
        let filter = try XCTUnwrap(havana.first?.components(separatedBy: "\n        run: swift test --skip-build --filter '").dropFirst().first)
        let classes = Set(try XCTUnwrap(filter.components(separatedBy: "'").first).components(separatedBy: "|"))
        let tests = root().appendingPathComponent("Tests/CheICalMCPTests")
        var needing: Set<String> = []
        for file in try FileManager.default.contentsOfDirectory(atPath: tests.path) where file.hasSuffix("Tests.swift") {
            let text = try String(contentsOf: tests.appendingPathComponent(file), encoding: .utf8)
            if file != "TestWorkflowJobsTests.swift", text.contains("requireHavanaProcess()") { needing.insert(String(file.dropLast(6))) }
        }
        XCTAssertFalse(needing.isEmpty)
        XCTAssertEqual(needing.subtracting(classes), [], "classes with a test that needs a Havana process and is not run in one")
        XCTAssertEqual(run("buddhist", "swift build --build-tests"), 1)
        XCTAssertEqual(run("buddhist", #"xcrun xctest -AppleLocale "en_US@calendar=buddhist" -XCTest All "$BUNDLE""#), 1)
    }

    /// No job waits for another, no step may fail unnoticed, and every step that runs a command has a time limit.
    func testNoJobWaitsAndEveryCommandHasATimeLimit() throws {
        for (job, lines) in try jobs() {
            for key in ["needs:", "if:", "continue-on-error:"] {
                XCTAssertFalse(lines.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix(key) }, "\(job) has `\(key)`")
            }
            XCTAssertEqual(lines.filter { $0.hasPrefix("    timeout-minutes: ") }.count, 1, job)
            // The two forms these tests read: one command on the line, or a block that keeps its lines (`|`).
            for line in lines where line.trimmingCharacters(in: .whitespaces).hasPrefix("run:") {
                XCTAssertNotNil(line.range(of: #"^        run: (\|$|[a-z])"#, options: .regularExpression), "\(job): \(line)")
            }
            XCTAssertFalse(steps(lines).isEmpty, job)
            for step in steps(lines) where step.contains("\n        run:") {
                XCTAssertTrue(step.contains("\n        timeout-minutes: "), "\(job): \(step.prefix(60))")
            }
        }
    }
}
