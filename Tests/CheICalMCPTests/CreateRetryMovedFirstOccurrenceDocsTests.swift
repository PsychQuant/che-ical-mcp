import XCTest

/// #616 (PR #611 verify round 3): the #585 texts. The release gate gives the length condition to the move
/// earlier, where it holds (an occurrence moved later by more than 30 s never overlaps the window); the
/// CHANGELOG's cost note names the three reads and gives no figure; the pure test's doc comment files
/// another calendar under its own case. Each phrase is pinned once (the repo's docs-pin rule).
final class CreateRetryMovedFirstOccurrenceDocsTests: XCTestCase {
    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    func testTheGateGivesTheLengthConditionToTheEarlierMove() throws {
        let rules = try repoFile(".claude/rules/mcp-binary-version-testing.md")
        once("1. **往後移**：第一場移到同一天晚一小時（往後移超過 30 秒，移走的那一場就不再與請求時間前後 30 秒的窗口重疊，與每場多長無關）：", in: rules, "rules")
        once("往前移時，移動距離要大於每場的長度加 30 秒，移走的那一場才不會與窗口重疊；否則標題查詢會直接比對到它、回 `skipped`", in: rules, "rules")
        XCTAssertNil(rules.range(of: "系列較長時，移動距離要大於系列每場的長度"))
    }

    func testTheCostNoteNamesTheThreeReadsAndNoFigure() throws {
        let changelog = try repoFile("CHANGELOG.md")
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        once("Not measured either: the cost this adds to every recurring create whose duplicate lookup and retitled read missed, a new series included, which reads one more `startWindowEvents` window at the request's second slot, reads the series object of each series an event there names (whatever its title), and lists a series once more for the first-slot proof when its object passed that read", in: unreleased, "CHANGELOG [Unreleased]")
        XCTAssertNil(unreleased.range(of: "is listed once more (about 0.3 s"))
    }

    func testThePureTestFilesAnotherCalendarUnderItsOwnCase() throws {
        let tests = SourceScan.collapsingWhitespace(try repoFile("Tests/CheICalMCPTests/CreateRetryMovedFirstOccurrenceTests.swift"))
        once("no series object, an object in /// another calendar or in none (`testAnotherCalendarIsNotTakenAndNotListed`)", in: tests, "CreateRetryMovedFirstOccurrenceTests.swift")
        XCTAssertNil(tests.range(of: "no series object (another"))
    }
}
