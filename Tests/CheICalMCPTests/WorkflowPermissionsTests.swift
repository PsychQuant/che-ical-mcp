import XCTest

/// #709: a workflow without a `permissions:` block gives its token the repository's default permissions (code
/// scanning's `actions/missing-workflow-permissions`). #728: what each workflow and each job of it gives is written out
/// in `written`, so any change turns the test red until somebody has changed the entry here. The workflows are read by a
/// YAML parser (`ruby`, part of macOS and of GitHub's macOS runners), not by looking for the word.
final class WorkflowPermissionsTests: XCTestCase {
    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
            dir.deleteLastPathComponent()
        }
        throw XCTSkip("package root not found")
    }

    private func workflows() throws -> [URL] {
        let dir = try repoRoot().appendingPathComponent(".github/workflows")
        return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { ["yml", "yaml"].contains($0.pathExtension) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// What each workflow gives, by place: the workflow itself, or a job of it with permissions of its own. Only what the
    /// workflow needs belongs here; whether it still needs it is for the person who changes a workflow to say.
    /// - codeql.yml uploads its results to code scanning (`security-events: write`).
    /// - marketplace.yml checks out and validates files.
    /// - test.yml checks out, caches and runs the tests; the cache does not use this token.
    static let written = [
        "codeql.yml": ["workflow: contents=read security-events=write"],
        "marketplace.yml": ["workflow: contents=read"],
        "test.yml": ["workflow: contents=read"],
    ]

    /// One line for each `permissions` key GitHub reads: the workflow's and each job's, scopes sorted. A value that is no
    /// list of scopes is shown as it is: `write-all`, `nothing written` for an empty key, `no scope` for `{}`.
    private static let reader = #"""
    require 'yaml'
    def shown(value)
      return 'nothing written' if value.nil?
      return value.to_s unless value.is_a?(Hash)
      value.empty? ? 'no scope' : value.map { |scope, level| "#{scope}=#{level}" }.sort.join(' ')
    end
    def given(place, map)
      map.each { |key, value| puts "#{place}: #{shown(value)}" if key.to_s.downcase == 'permissions' }
    end
    workflow = YAML.safe_load(STDIN.read, aliases: true)
    given('workflow', workflow)
    workflow.fetch('jobs').each { |name, job| given("job #{name}", job) }
    """#

    static func permissions(in text: String) throws -> [String] {
        let process = try LaunchedBinary.process(URL(fileURLWithPath: "/usr/bin/env"), arguments: ["ruby", "-E", "UTF-8", "-e", reader])
        let input = Pipe(), output = Pipe(), errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        input.fileHandleForWriting.write(Data(text.utf8))
        try input.fileHandleForWriting.close()
        let lines = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "ruby could not read the workflow: \(error.prefix(300))")
        return lines.split(separator: "\n").map(String.init)
    }

    // spec-example: workflow-permissions / the permissions of every workflow are written in the test
    func testThePermissionsOfEveryWorkflowAreWrittenHere() throws {
        let files = try workflows()
        XCTAssertEqual(files.map(\.lastPathComponent), Self.written.keys.sorted(), "a workflow was added or removed: change `written` in this test")
        for file in files {
            XCTAssertEqual(try Self.permissions(in: String(contentsOf: file, encoding: .utf8)), Self.written[file.lastPathComponent] ?? [],
                           "\(file.lastPathComponent) gives other permissions than the ones written in this test. If the workflow needs them, change `written`.")
        }
    }

    // spec-example: workflow-permissions / each way to change what the token gets is seen
    func testEachWayToChangeWhatTheTokenGetsIsSeen() throws {
        func workflow(_ top: String = "permissions:\n  contents: read", job: String = "", jobs: String = "") -> String {
            "name: T # permissions\non: push\nenv:\n  permissions: write-all\n\(top)\njobs:\n  test:\n    runs-on: x\n\(job)    steps:\n      - run: |\n          permissions: write-all\n\(jobs)"
        }
        XCTAssertEqual(try Self.permissions(in: workflow()), ["workflow: contents=read"], "the word elsewhere is no permission")
        for (top, given) in [("", []), ("permissions: write-all", ["write-all"]), ("permissions:", ["nothing written"]), ("permissions: {}", ["no scope"]),
                             ("permissions: {contents: write}", ["contents=write"]), ("permissions:\n  contents: read\n  actions: write", ["actions=write contents=read"])] {
            XCTAssertEqual(try Self.permissions(in: workflow(top)), given.map { "workflow: " + $0 }, top)
        }
        for key in ["permissions:", #""permissions":"#, "'permissions':", "permissions :", #""\u0070ermissions":"#, #""\x70ermissions":"#, "? permissions\n    :"] {
            XCTAssertEqual(try Self.permissions(in: workflow(job: "    \(key)\n      contents: write\n")), ["workflow: contents=read", "job test: contents=write"], key)
        }
        XCTAssertEqual(try Self.permissions(in: workflow(jobs: "  extra: {runs-on: x, permissions: {contents: write}, steps: []}\n")),
                       ["workflow: contents=read", "job extra: contents=write"])
    }
}
