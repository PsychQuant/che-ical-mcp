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
        // #618 (PR #617 verify): only when the rule has a second slot the check reads, only events of the
        // request's kind, the gate with rules, the object read twice, and the answer only for a create not refused.
        once("Not measured either: the cost this adds to a recurring create whose duplicate lookup and retitled read missed, a new series included, when the request's rule has a second slot the check reads (a rule the deleted-occurrence expander follows, and a second slot less than four years after the start). It then reads one more `startWindowEvents` window at that slot, reads the series object of each series an event of the request's kind there names (whatever its title), and, for a series whose object passed that read (the request's calendar, rules, the requested title and kind, its first occurrence shown elsewhere), reads the object again and lists the series once more for the first-slot proof; for a create the check does not refuse, the answer is the same.", in: unreleased, "CHANGELOG [Unreleased]")
        XCTAssertNil(unreleased.range(of: "is listed once more (about 0.3 s"))
        XCTAssertNil(unreleased.range(of: "the cost this adds to every recurring create"))
    }

    /// #618 (PR #617 verify): the window holds no event of the series only once the first occurrence left it.
    /// #626 item 2: that does not explain an all-day first occurrence that still overlaps the window (one moved
    /// earlier by no more days than it lasts, so a two-day one moved two days earlier too); neither read takes it,
    /// because the title lookup takes only an all-day event that starts on the requested day (#364) and #578's
    /// in-place check needs the occurrence's start to be the requested start.
    func testTheLeadSentenceStatesWhenTheWindowHoldsNothing() throws {
        let changelog = try repoFile("CHANGELOG.md")
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        let condition = "Once a timed first occurrence is moved out of that window (later by more than 30 seconds, or earlier by more than its length plus 30 seconds), the window holds no event of the series. An all-day first occurrence moved earlier by no more days than it lasts still overlaps the window, but the title lookup takes only an all-day event that starts on the requested day, and #578's check that the first occurrence was edited in place needs its start to be the requested start; moved earlier by more days than that, or to a later day, it leaves the window too. In each of these cases neither read takes the series"
        once("the title lookup and the #578 retitled read look only at the 30-second window around the requested start. " + condition + ", so the retry created a second series.", in: unreleased, "CHANGELOG [Unreleased]")
        XCTAssertNil(unreleased.range(of: "around the requested start, which then holds no event of the series"))
        XCTAssertNil(unreleased.range(of: "the window holds no event of the series, so the retry created a second series"),
                     "the empty window is not the reason for an all-day series")
        // #626 verify: "Either way" read as if the two cases were the only ones; one moved further leaves the window.
        // PR #721 verify: how far earlier depends on how many days it lasts, and one moved to a later day leaves it too.
        XCTAssertNil(unreleased.range(of: "Either way neither read takes the series"))
        let source = SourceScan.collapsingWhitespace(try repoFile("Sources/CheICalMCP/EventKit/CreateRetryMovedFirst.swift").replacingOccurrences(of: "///", with: ""))
        once("around the requested start. " + condition + ", so `main` creates a second series.", in: source, "CreateRetryMovedFirst.swift")
        XCTAssertNil(source.range(of: "the window holds no event of the series, so `main` creates a second series"))
        XCTAssertNil(source.range(of: "Either way neither read takes the series"))
        let proposal = try repoFile("openspec/changes/archive/2026-12-02-idd-585-moved-first-occurrence-retry/proposal.md")
        XCTAssertTrue(proposal.hasPrefix("> Note (2026-12-24, #626):"), "the archived #585 proposal opens with the #626 note")
        let note = try XCTUnwrap(proposal.components(separatedBy: "\n\n").first)
        // PR #721 verify: the note covers the Root Cause's sentence too, and says the text below was changed after it
        // was archived (PR #611's review rounds and PR #623 for #618), not that it is as archived.
        for needle in ["the explanation of the miss in the Problem (the window then holds no event of the series) and in the Root Cause (once the first occurrence moves, the series has no event there) does not hold for an all-day first occurrence that still overlaps the window (one moved earlier by no more days than it lasts)",
                       "The text below was changed after it was archived (in the review rounds of PR #611 and in PR #623 for #618); this note leaves it as it stands."] {
            XCTAssertTrue(note.contains(needle), "the #626 note must say `\(needle)`")
        }
        XCTAssertNil(note.range(of: "as archived."), "the text was changed after it was archived")
        // PR #721 verify: an all-day first occurrence moved out of the window leaves it empty too.
        XCTAssertNil(note.range(of: "timed series only"))
        // PR #721 verify: an all-day first occurrence that still overlaps the start window is seen there and not taken.
        let manager = SourceScan.collapsingWhitespace(try repoFile("Sources/CheICalMCP/EventKit/EventKitManager.swift").replacingOccurrences(of: "//", with: ""))
        XCTAssertNil(manager.range(of: "so neither read above saw the series"))
        once("so neither read above took the series (a timed one has left the start window; an all-day one that still overlaps it is seen there and not taken).", in: manager, "EventKitManager.swift")
    }

    func testThePureTestFilesAnotherCalendarUnderItsOwnCase() throws {
        let tests = SourceScan.collapsingWhitespace(try repoFile("Tests/CheICalMCPTests/CreateRetryMovedFirstOccurrenceTests.swift"))
        once("no series object, an object in /// another calendar or in none (`testAnotherCalendarIsNotTakenAndNotListed`)", in: tests, "CreateRetryMovedFirstOccurrenceTests.swift")
        XCTAssertNil(tests.range(of: "no series object (another"))
    }
}
