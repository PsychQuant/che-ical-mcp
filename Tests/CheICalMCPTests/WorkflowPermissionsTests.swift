import XCTest

/// #709: a workflow without a `permissions:` block gives its token the repository's default permissions (code
/// scanning's `actions/missing-workflow-permissions`). #728: what each workflow says about its permissions is written
/// out in `written`, so any change of it, wider or narrower and in whatever form, turns the test red until somebody has
/// changed the entry here.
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

    /// Every line of each workflow that `permissionLines` gives. Only what the workflow needs belongs here:
    /// - codeql.yml uploads its results to code scanning (`security-events: write`).
    /// - marketplace.yml checks out and validates files.
    /// - test.yml checks out, caches and runs the tests; the cache does not use this token.
    static let written = [
        "codeql.yml": ["permissions:", "  contents: read", "  security-events: write"],
        "marketplace.yml": ["permissions:", "  contents: read"],
        "test.yml": ["permissions:", "  contents: read"],
    ]

    /// The lines with the word `permissions` in them and the lines indented under each. It does not read YAML and does not
    /// tell a key from any other use of the word: every such line is given, as it is written. So is a line that writes a
    /// character as an escape (`\u0070`), or a string that goes on over a line end, since the word can be spelled that
    /// way. Lines that are only a comment are left out.
    static func permissionLines(in text: String) -> [String] {
        func indent(_ line: String) -> Int { line.prefix { $0 == " " }.count }
        var under: Int?
        return text.components(separatedBy: "\n").filter { line in
            let content = line.trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty, !content.hasPrefix("#") else { return false }
            let named = content.range(of: #"(?i)permissions|\\[ux]|"[^"]*\\$"#, options: .regularExpression) != nil
            if let own = under, indent(line) > own { return true }
            under = named ? indent(line) : nil
            return named
        }
    }

    // spec-example: workflow-permissions / the permissions of every workflow are written in the test
    func testThePermissionsOfEveryWorkflowAreWrittenHere() throws {
        let files = try workflows()
        XCTAssertEqual(files.map(\.lastPathComponent), Self.written.keys.sorted(), "a workflow was added or removed: change `written` in this test")
        for file in files {
            XCTAssertEqual(Self.permissionLines(in: try String(contentsOf: file, encoding: .utf8)), Self.written[file.lastPathComponent] ?? [],
                           "\(file.lastPathComponent): its lines on `permissions` are not the ones written in this test. If the workflow needs what it now has, change `written`.")
        }
    }

    // spec-example: workflow-permissions / each way to change what the token gets is seen
    func testEachWayToChangeWhatTheTokenGetsIsSeen() throws {
        let file = try repoRoot().appendingPathComponent(".github/workflows/test.yml")
        let now = try String(contentsOf: file, encoding: .utf8), block = "\npermissions:\n  contents: read\n", job = "    runs-on: macos-latest\n"
        XCTAssertEqual(now.components(separatedBy: block).count, 2)
        XCTAssertEqual(now.components(separatedBy: job).count, 2)
        func lines(_ old: String, _ new: String) -> [String] { Self.permissionLines(in: now.replacingOccurrences(of: old, with: new)) }
        let written = Self.written["test.yml"]
        for top in ["\n", "\npermissions: write-all\n", "\npermissions:\n", "\npermissions: {contents: write}\n", "\npermissions:\n  contents: write\n",
                    block + "  actions: write\n", block + "permissions: {}\n"] {
            XCTAssertNotEqual(lines(block, top), written, top)
        }
        for key in ["permissions:", #""permissions":"#, "'permissions':", "permissions :", #""\u0070ermissions":"#, #""\x70ermissions":"#, "? permissions\n    :"] {
            XCTAssertNotEqual(lines(job, job + "    \(key)\n      contents: write\n"), written, key)
        }
        for other in ["  extra: {runs-on: macos-latest, permissions: {contents: write}, steps: []}\n", "  extra:\n    <<: {\"permissions\": write-all}\n"] {
            XCTAssertNotEqual(lines("\njobs:\n", "\njobs:\n" + other), written, other)
        }
        XCTAssertEqual(lines(block, "\n# permissions: write-all\n" + block), written, "a comment gives nothing")
    }
}
