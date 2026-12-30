import XCTest

/// #643: the test workflow is split into jobs that run side by side. These read `test.yml` and check that nothing
/// the repository tests was left out of it.
final class TestWorkflowJobsTests: XCTestCase {
    private func root() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private struct Step { let name: String; let run: [String]; let keys: [String] }

    /// The jobs of the workflow with their lines, comment lines and blank lines left out.
    private func jobs() throws -> [String: [String]] {
        let text = try String(contentsOf: root().appendingPathComponent(".github/workflows/test.yml"), encoding: .utf8)
        let lines = text.components(separatedBy: "\n").filter {
            let line = $0.trimmingCharacters(in: .whitespaces)
            return !line.isEmpty && !line.hasPrefix("#")
        }
        let start = try XCTUnwrap(lines.firstIndex(of: "jobs:"))
        // Nothing outside the jobs that changes how their commands run (defaults, env).
        XCTAssertEqual(lines[..<start].filter { !$0.hasPrefix(" ") }, ["name: Test", "on:", "permissions:", "concurrency:"])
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

    /// The steps of a job: the name, the whole of what `run` runs, line by line, and every other line of the step.
    private func steps(_ lines: [String]) -> [Step] {
        lines.joined(separator: "\n").components(separatedBy: "\n      - name: ").dropFirst().map { text in
            let own = text.components(separatedBy: "\n")
            var run: [String] = [], keys: [String] = [], inBlock = false
            for line in own.dropFirst() {
                if line == "        run: |" {
                    inBlock = true
                } else if inBlock, line.hasPrefix("          ") {
                    run.append(String(line.dropFirst(10)))
                } else if line.hasPrefix("        run: ") {
                    inBlock = false
                    run.append(String(line.dropFirst(13)))
                } else {
                    inBlock = false
                    keys.append(line)
                }
            }
            return Step(name: own[0], run: run, keys: keys)
        }
    }

    private static let cache = ["        uses: actions/cache@v5", "        with:", "          path: .build",
                                "          key: ${{ runner.os }}-spm-${{ hashFiles('Package.resolved') }}",
                                "          restore-keys: |", "            ${{ runner.os }}-spm-"]
    private static let toolchain = ["swift --version", "xcodebuild -version"]

    // spectra-scenario: ci-test-workflow / A test script or a Swift pass / what each job runs
    func testEveryTestScriptAndEverySwiftPassIsRun() throws {
        let jobs = try jobs()
        XCTAssertEqual(Set(jobs.keys), ["shell", "test", "buddhist"])
        // The shell job runs the test scripts, each once, and nothing else.
        var scripts: [String] = []
        for folder in ["scripts/tests", "plugin/bin/tests"] {
            let found = try FileManager.default.contentsOfDirectory(atPath: root().appendingPathComponent(folder).path).filter { $0.hasSuffix(".sh") }
            XCTAssertFalse(found.isEmpty, folder)
            scripts += found.map { "bash \(folder)/\($0)" }
        }
        XCTAssertEqual(steps(try XCTUnwrap(jobs["shell"])).flatMap(\.run).sorted(), scripts.sorted())

        let test = steps(try XCTUnwrap(jobs["test"])).filter { !$0.run.isEmpty }
        XCTAssertEqual(test.map(\.run.count), [2, 1, 4, 1], "\(test.map(\.name))")
        guard test.count == 4 else { return }
        XCTAssertEqual(test[0].run, Self.toolchain)
        XCTAssertEqual(test[1].run, ["swift build"])
        XCTAssertEqual(test[2].run, ["script -q /dev/null swift test --verbose 2>&1 | tee /tmp/swift-test.log", "STATUS=${PIPESTATUS[0]}",
                                     "echo \"Exit status: $STATUS\"", "exit $STATUS"])
        // The Havana step: the zone, and every class with a test that needs such a process.
        XCTAssertEqual(test[3].keys, ["        timeout-minutes: 5", "        env:", "          TZ: America/Havana"])
        let command = try XCTUnwrap(test[3].run.first), prefix = "swift test --skip-build --filter '"
        XCTAssertNotNil(command.range(of: "^\(prefix)[A-Za-z|]+'$", options: .regularExpression), command)
        let classes = Set(command.dropFirst(prefix.count).dropLast().components(separatedBy: "|"))
        let tests = root().appendingPathComponent("Tests/CheICalMCPTests")
        var needing: Set<String> = []
        for file in try FileManager.default.contentsOfDirectory(atPath: tests.path) where file.hasSuffix("Tests.swift") {
            let text = try String(contentsOf: tests.appendingPathComponent(file), encoding: .utf8)
            if file != "TestWorkflowJobsTests.swift", text.contains("requireHavanaProcess()") { needing.insert(String(file.dropLast(6))) }
        }
        XCTAssertFalse(needing.isEmpty)
        XCTAssertEqual(needing.subtracting(classes), [], "classes with a test that needs a Havana process and is not run in one")

        let buddhist = steps(try XCTUnwrap(jobs["buddhist"])).filter { !$0.run.isEmpty }
        XCTAssertEqual(buddhist.map(\.run.count), [2, 2, 7], "\(buddhist.map(\.name))")
        guard buddhist.count == 3 else { return }
        XCTAssertEqual(buddhist[0].run, Self.toolchain)
        XCTAssertEqual(buddhist[1].run, ["if [ -d .build ]; then find .build -name '*.xctest' -prune -exec rm -rf {} +; fi", "swift build --build-tests"])
        XCTAssertEqual(buddhist[2].run, [
            #"BUNDLE=$(find "$(swift build --show-bin-path)" .build/out -maxdepth 4 -name '*.xctest' -print -prune 2>/dev/null | head -n 1)"#,
            #"if [ -z "$BUNDLE" ]; then"#,
            #"  echo "No .xctest bundle found under $(swift build --show-bin-path) or .build/out; did the step swift build with the tests (swift build --build-tests) make one?" >&2"#,
            "  exit 1",
            "fi",
            #"echo "Test bundle: $BUNDLE""#,
            #"xcrun xctest -AppleLocale "en_US@calendar=buddhist" -XCTest All "$BUNDLE""#])
    }

    // spectra-scenario: ci-test-workflow / The limits and the cache / the limits of each job
    func testEveryJobAndCommandHasItsLimit() throws {
        let jobs = try jobs()
        for (job, limit, stepLimits, cached) in [("shell", 30, [5, 10, 5, 5, 15, 5], false), ("test", 45, [5, 10, 20, 5], true),
                                                 ("buddhist", 35, [5, 15, 15], true)] {
            let lines = try XCTUnwrap(jobs[job])
            XCTAssertEqual(lines.filter { $0.hasPrefix("    timeout-minutes: ") }, ["    timeout-minutes: \(limit)"], job)
            let running = steps(lines).filter { !$0.run.isEmpty }
            XCTAssertEqual(running.map { $0.keys.filter { $0.hasPrefix("        timeout-minutes: ") } }, stepLimits.map { ["        timeout-minutes: \($0)"] }, job)
            // The steps that use an action: the checkout, first, and in the two Swift jobs the one cache of .build.
            let using = steps(lines).filter { $0.run.isEmpty }
            XCTAssertEqual(steps(lines).first?.keys, ["        uses: actions/checkout@v6"], job)
            XCTAssertEqual(using.map(\.keys), [["        uses: actions/checkout@v6"]] + (cached ? [Self.cache] : []), job)
            // Nothing that makes a job wait, skips it or lets a failure pass, and no form these tests do not read:
            // outside the blocks of commands, only the keys below.
            let known = ["name:", "runs-on:", "timeout-minutes:", "steps:", "- name:", "uses:", "with:", "env:", "run:"]
            for line in lines where !line.hasPrefix("          ") {
                let key = line.trimmingCharacters(in: .whitespaces)
                XCTAssertTrue(known.contains { key.hasPrefix($0) }, "\(job): \(line)")
                XCTAssertFalse(key.hasPrefix("run:") && key != "run: |" && key.range(of: "^run: [a-z]", options: .regularExpression) == nil, "\(job): \(line)")
            }
        }
    }
}
