import XCTest

/// #591 (PR #587 verify): `UndoPostState.onItsSlot` takes the floating reading only when the slot's
/// 00:00 UTC instant falls on the same date in the host zone, that is when the host zone's offset on
/// that day is at or east of UTC. A zone that crosses UTC by season (Atlantic/Azores) qualifies only
/// in that season, so the texts say "at 00:00 UTC of that day", not "a Mac at or east of UTC". Each phrase is
/// pinned once (the repo's docs-pin rule).
final class AllDayOccurrenceSlotDocsTests: XCTestCase {
    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    func testTheTextsSayTheHostZoneOnThatDay() throws {
        let english = try repoFile("README.md"), chinese = try repoFile("README_zh-TW.md")
        let changelog = try repoFile("CHANGELOG.md")
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        once("only when this Mac's time zone is at or east of UTC at 00:00 UTC of that day (a zone that crosses UTC by season, such as the Azores, only in the season it is)", in: english, "README.md")
        once("只有在 Mac 的時區於那一天 00:00 UTC 時位於 UTC 或其以東（隨季節跨過 UTC 的時區，例如亞速群島，只在位於 UTC 的季節）", in: chinese, "README_zh-TW.md")
        once("where the host zone is at or east of UTC at 00:00 UTC of the occurrence's day** (#563)", in: unreleased, "CHANGELOG [Unreleased]")
        once("That holds where the host zone is at or east of UTC at 00:00 UTC of the occurrence's day (Asia/Taipei always; a zone that crosses UTC by season, such as Atlantic/Azores, only while it is at UTC)", in: unreleased, "CHANGELOG [Unreleased]")
        once("on a Mac whose zone is at or east of UTC at 00:00 UTC of that day the undo deletes the series with that move", in: unreleased, "CHANGELOG [Unreleased]")
        for (name, text) in [("README.md", english), ("CHANGELOG [Unreleased]", unreleased)] {
            XCTAssertNil(text.range(of: "on a Mac at or east of UTC"), name)
            XCTAssertNil(text.range(of: "on a host at or east of UTC**"), name)
        }
        XCTAssertNil(chinese.range(of: "只有在 UTC 或其以東的 Mac 上"))
    }

    /// #613: the spec and the doc comment of `onItsSlot` say the same condition as the README and the
    /// CHANGELOG.
    func testTheSpecAndTheCommentSayTheHostZoneOnThatDay() throws {
        let spec = try repoFile("openspec/specs/create-undo-edited-occurrences/spec.md")
        once("read on a host whose zone is at or east of UTC at 00:00 UTC of the occurrence's day.", in: spec, "create-undo-edited-occurrences spec")
        XCTAssertNil(spec.range(of: "read on a host at or east of UTC."))
        let source = try repoFile("Sources/CheICalMCP/EventKit/UndoPostStateGuard.swift")
        once("(a zone at or east of UTC at 00:00 UTC of that day)", in: source, "UndoPostStateGuard.swift")
        XCTAssertNil(source.range(of: "(hosts at or east of UTC)"))
    }
}
