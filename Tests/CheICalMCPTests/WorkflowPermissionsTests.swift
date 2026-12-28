import XCTest

/// #709: a workflow without a `permissions:` block gives its token the repository's default permissions (code
/// scanning's `actions/missing-workflow-permissions`). These pins keep a top-level block in every workflow and keep
/// the test workflow, which only checks out, caches and runs the build and the tests, at `contents: read`.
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

    /// One `permissions` key of a workflow: how far its line is indented, what stands after the colon, and the lines under
    /// it. This is no YAML parser: it reads one form, each scope and its level on a line of its own under the key, or `{}`.
    /// A key found in any other form (inside `{ … }`, after `?`, with a value beside it) keeps its line as the value, and
    /// the tests refuse it, wherever in the file it stands.
    struct Permissions: Equatable {
        let indent: Int
        let value: String
        let entries: [String]
        /// Not so for `write-all`, for an empty key, and for every form this reader does not read.
        var namesItsScopes: Bool {
            if value == "{}" { return entries.isEmpty }
            return value.isEmpty && !entries.isEmpty
                && entries.allSatisfy { $0.range(of: #"^[a-z-]+: +(read|write|none)$"#, options: .regularExpression) != nil }
        }
    }

    static func permissions(in text: String) -> [Permissions] {
        func content(_ line: String) -> String {
            let uncommented = line.range(of: #"(^|\s)#.*$"#, options: .regularExpression).map { String(line[..<$0.lowerBound]) } ?? line
            return uncommented.trimmingCharacters(in: .whitespaces)
        }
        func indent(_ line: String) -> Int { line.prefix { $0 == " " }.count }
        let lines = text.components(separatedBy: "\n")
        return lines.indices.compactMap { index in
            let line = content(lines[index])
            guard let key = line.range(of: #"(^|[{,?])\s*["']?permissions["']?\s*(:|$)"#, options: .regularExpression) else { return nil }
            let own = indent(lines[index])
            guard key.lowerBound == line.startIndex, !"{,?".contains(line.prefix(1)), line[key].hasSuffix(":") else {
                return Permissions(indent: own, value: line, entries: [])
            }
            var entries: [String] = []
            for next in lines[(index + 1)...] where !content(next).isEmpty {
                guard indent(next) > own else { break }
                entries.append(content(next))
            }
            return Permissions(indent: own, value: line[key.upperBound...].trimmingCharacters(in: .whitespaces), entries: entries)
        }
    }

    func testEveryWorkflowDeclaresItsPermissions() throws {
        let files = try workflows()
        XCTAssertFalse(files.isEmpty, "no workflow found")
        for file in files {
            let found = Self.permissions(in: try String(contentsOf: file, encoding: .utf8))
            XCTAssertEqual(found.filter { $0.indent == 0 }.count, 1,
                           "\(file.lastPathComponent) has no top-level `permissions:` block (this repository's rule: a job without one of its own would get the repository's defaults)")
            for one in found {
                XCTAssertTrue(one.namesItsScopes, "\(file.lastPathComponent): `permissions` with `\(([one.value] + one.entries).joined(separator: " "))`: write each scope and its level on a line of its own under the key; this test reads no other form")
            }
        }
    }

    func testTheTestWorkflowOnlyReadsContents() throws {
        let file = try repoRoot().appendingPathComponent(".github/workflows/test.yml")
        XCTAssertEqual(Self.permissions(in: try String(contentsOf: file, encoding: .utf8)),
                       [Permissions(indent: 0, value: "", entries: ["contents: read"])],
                       "test.yml checks out, caches and runs the tests; it needs no other permission, and no job of it widens this one")
    }

    /// #728: ways to give the token more that the two tests above did not see.
    func testTheReaderSeesEveryWayToWiden() {
        func read(_ text: String) -> [Permissions] { Self.permissions(in: text) }
        XCTAssertEqual(read("permissions: write-all\n"), [Permissions(indent: 0, value: "write-all", entries: [])])
        XCTAssertFalse(read("permissions: write-all\n")[0].namesItsScopes)
        XCTAssertFalse(read("permissions:\njobs:\n  a:\n")[0].namesItsScopes, "an empty key")
        XCTAssertFalse(read("permissions: read-all # all of them\n")[0].namesItsScopes)
        XCTAssertTrue(read("permissions: {}\n")[0].namesItsScopes, "no scope at all")
        for key in [#""permissions":"#, "'permissions':", "permissions :", #""permissions" :"#] {
            let job = "jobs:\n  a:\n    \(key)\n      contents: write\n    steps:\n"
            XCTAssertEqual(read(job), [Permissions(indent: 4, value: "", entries: ["contents: write"])], key)
        }
        // forms the reader does not read are refused, not passed over
        for line in ["extra: {runs-on: macos-latest, permissions: {contents: write}, steps: []}", "{permissions: write-all}",
                     "? permissions", #"{"permissions" : write-all}"#] {
            let found = read("jobs:\n  \(line)\n")
            XCTAssertEqual(found, [Permissions(indent: 2, value: line, entries: [])], line)
            XCTAssertFalse(found[0].namesItsScopes, line)
        }
        for value in ["permissions: {contents: write}\n", "permissions: *shared\n", "permissions:\n  <<: *shared\n", "permissions:\n  contents: admin\n"] {
            XCTAssertEqual(read(value).map(\.namesItsScopes), [false], value)
        }
        XCTAssertEqual(read("permissions:\n  # why\n  contents: read # and only that\n\n  actions: none\non: push\n"),
                       [Permissions(indent: 0, value: "", entries: ["contents: read", "actions: none"])])
        XCTAssertEqual(read("# permissions: write-all\non:\n  push:\n"), [], "a comment is not a key")
        XCTAssertEqual(read("run: echo permissions: x\n"), [], "the word elsewhere is not a key")
    }
}
