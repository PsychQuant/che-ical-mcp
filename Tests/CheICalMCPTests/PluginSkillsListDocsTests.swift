import XCTest

/// #594: the `### Skills (skills/)` list of `plugin/CLAUDE.md` is kept by hand, and `archive-event` was
/// left out of it. This compares the list with the folders under `plugin/skills/` both ways.
final class PluginSkillsListDocsTests: XCTestCase {
    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
            dir.deleteLastPathComponent()
        }
        throw RootNotFound()
    }

    private struct RootNotFound: Error {}

    /// The names of the entries between `### Skills (`skills/`)` and the next heading. Every other
    /// line there must be blank: an entry in another form (another bullet, a code name, inside an HTML
    /// comment) fails the test instead of being skipped.
    private func listedSkills() throws -> [String] {
        let text = try String(contentsOf: try repoRoot().appendingPathComponent("plugin/CLAUDE.md"), encoding: .utf8)
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let start = try XCTUnwrap(lines.firstIndex(of: "### Skills (`skills/`)"), "no Skills section in plugin/CLAUDE.md")
        var names: [String] = []
        for line in lines[(start + 1)...] {
            if line.range(of: "^#{1,6} ", options: .regularExpression) != nil { break }
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let rest = line.dropFirst(4)
            guard line.hasPrefix("- **"), let end = rest.range(of: "** — "),
                  rest[..<end.lowerBound].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }), !rest[..<end.lowerBound].isEmpty,
                  !rest[end.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty else {
                XCTFail("a line of the Skills list is not `- **name** — …`: \(line)")
                continue
            }
            names.append(String(rest[..<end.lowerBound]))
        }
        XCTAssertFalse(names.isEmpty, "the Skills list has no entry")
        return names
    }

    private func skillFolders() throws -> [String] {
        let dir = try repoRoot().appendingPathComponent("plugin/skills")
        return try FileManager.default.contentsOfDirectory(atPath: dir.path).filter {
            FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).appendingPathComponent("SKILL.md").path)
        }.sorted()
    }

    func testEverySkillFolderHasOneLineInTheList() throws {
        let listed = try listedSkills()
        for name in try skillFolders() {
            XCTAssertEqual(listed.filter { $0 == name }.count, 1, "plugin/CLAUDE.md lists \(name) \(listed.filter { $0 == name }.count) times")
        }
    }

    func testEveryLineNamesAnExistingSkill() throws {
        let folders = Set(try skillFolders())
        XCTAssertFalse(folders.isEmpty)
        for name in try listedSkills() {
            XCTAssertTrue(folders.contains(name), "plugin/CLAUDE.md lists \(name), which has no plugin/skills/\(name)/SKILL.md")
        }
    }
}
