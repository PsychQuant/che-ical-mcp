import XCTest
@testable import CheICalMCP

/// #591 (the maintainer's decisions on #592 and #588): the `create_events_batch` description names
/// the list shape of `similar_events_errors`, the CHANGELOG marks it BREAKING, and the retry spec
/// calls the kind-blind answer chosen. Each phrase is pinned once (the repo's docs-pin rule).
final class SimilarEventsErrorsDocsTests: XCTestCase {
    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    func testTheTextsSayTheErrorsAreAListAndTheRetryAnswerIsChosen() throws {
        let declared = CheICalMCPServer.defineTools().first { $0.name == "create_events_batch" }?.description ?? ""
        once("A search that fails is listed in similar_events_errors, one {title, calendar, calendar_id, error} entry per failed title and calendar: calendar is the name of the calendar searched and calendar_id its identifier (#591).", in: declared, "create_events_batch description")
        let changelog = try repoFile("CHANGELOG.md")
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        once("- **BREAKING: `similar_events_errors` of `create_events_batch` is a list** (#591, the maintainer's decisions on #592)", in: unreleased, "CHANGELOG [Unreleased]")
        once("`calendar` is the name of the calendar searched, as every other `calendar` key in the responses, and `calendar_id` its identifier", in: unreleased, "CHANGELOG [Unreleased]")
        // The #588 entry is a test-only record: under Tests, not Changed.
        let tests = try XCTUnwrap(unreleased.components(separatedBy: "\n### Tests\n").last)
        once("- **The kind-blind answer of a recurring create retry is pinned as chosen** (#591", in: tests, "CHANGELOG [Unreleased] Tests")
        once("Which of the two EventKit returns was not measured on a device.", in: tests, "CHANGELOG [Unreleased] Tests")
        once("on a Mac east of UTC that is the day before the request, so the answer keeps the matched occurrence's identifier", in: tests, "CHANGELOG [Unreleased] Tests")
        once("on a Mac at or west of UTC it is the request's day, so both answer as for the timed reading.", in: tests, "CHANGELOG [Unreleased] Tests")
        once("the event the row saved or matched, the one the search reads, and taken from the first row of each title and calendar", in: unreleased, "CHANGELOG [Unreleased]")
        once("A client that read the field as an object must read it as a list.", in: unreleased, "CHANGELOG [Unreleased]")
        let batch = try repoFile("openspec/specs/batch-similar-events/spec.md")
        once("### Requirement: A failed similar-events search is reported per title and calendar\n", in: batch, "batch-similar-events spec")
        once("`calendar_id` (its identifier, which tells two same-named calendars apart)", in: batch, "batch-similar-events spec")
        once("SHALL be searched once, also when the calendar's name reads differently between them", in: batch, "batch-similar-events spec")
        let retry = try repoFile("openspec/specs/create-retry-edited-first-occurrence/spec.md")
        once("when the series object reads as a timed event the answer is `skipped` with the timed series' identifier", in: retry, "create-retry spec")
        once("on a Mac east of UTC that is the day before the request and the answer keeps the matched occurrence's identifier, and on a Mac at or west of UTC it is the request's day and the answer is the series' identifier there too. Which of the two EventKit returns was not measured on a device.", in: retry, "create-retry spec")
        let excluded = try repoFile("openspec/specs/recurrence-excluded-dates/spec.md")
        once("None of these conditions compares the series' kind (timed or all-day) with the request's (#591", in: excluded, "recurrence-excluded-dates spec")
        for (name, text) in [("batch-similar-events", batch), ("create-retry", retry), ("recurrence-excluded-dates", excluded)] {
            XCTAssertTrue(text.hasSuffix("\n"), "\(name) ends with a line break")
        }
        XCTAssertNil(retry.range(of: "Changing that is not part of this requirement."))
    }
}
