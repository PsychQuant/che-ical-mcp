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
        throw XCTSkip("package root not found")
    }

    /// The names of the bold entries (`- **name** — …`) between `### Skills (`skills/`)` and the next heading.
    private func listedSkills() throws -> [String] {
        let text = try String(contentsOf: try repoRoot().appendingPathComponent("plugin/CLAUDE.md"), encoding: .utf8)
        let lines = text.components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("### Skills (") }, "no Skills section in plugin/CLAUDE.md")
        var names: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("#") { break }
            guard line.hasPrefix("- **"), let end = line.dropFirst(4).range(of: "**") else { continue }
            names.append(String(line.dropFirst(4)[..<end.lowerBound]))
        }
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
