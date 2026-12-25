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

    /// The indented lines under the top-level `permissions:` key, comments and blank lines left out; nil when the
    /// workflow has no such key at the start of a line.
    private func topLevelPermissions(_ text: String) -> [String]? {
        let lines = text.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.hasPrefix("permissions:") }) else { return nil }
        var entries: [String] = []
        for raw in lines[(start + 1)...] {
            if let first = raw.first, !first.isWhitespace, first != "#" { break }
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            entries.append(trimmed)
        }
        return entries
    }

    func testEveryWorkflowDeclaresItsPermissions() throws {
        let files = try workflows()
        XCTAssertFalse(files.isEmpty, "no workflow found")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertNotNil(topLevelPermissions(text),
                            "\(file.lastPathComponent) has no top-level `permissions:` block, so its token gets the repository's defaults")
        }
    }

    func testTheTestWorkflowOnlyReadsContents() throws {
        let file = try repoRoot().appendingPathComponent(".github/workflows/test.yml")
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertEqual(topLevelPermissions(text), ["contents: read"],
                       "test.yml checks out, caches and runs the tests; it needs no other permission")
        let jobLevel = text.components(separatedBy: "\n").filter {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix("permissions:") && $0.first?.isWhitespace == true
        }
        XCTAssertEqual(jobLevel, [], "no job of test.yml widens the workflow's permissions")
    }
}
