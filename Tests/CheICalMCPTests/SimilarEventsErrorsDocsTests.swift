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
        once("A search that fails is listed in similar_events_errors, one {title, calendar, error} entry per failed title and calendar, calendar being the identifier of the calendar searched (#591).", in: declared, "create_events_batch description")
        let changelog = try repoFile("CHANGELOG.md")
        let unreleased = changelog.components(separatedBy: "\n## [1.23.0]").first ?? changelog
        once("- **BREAKING: `similar_events_errors` of `create_events_batch` is a list** (#591, the maintainer's decision on #592)", in: unreleased, "CHANGELOG [Unreleased]")
        once("A client that read the field as an object must read it as a list.", in: unreleased, "CHANGELOG [Unreleased]")
        let batch = try repoFile("openspec/specs/batch-similar-events/spec.md")
        once("### Requirement: A failed similar-events search is reported per title and calendar\n", in: batch, "batch-similar-events spec")
        let retry = try repoFile("openspec/specs/create-retry-edited-first-occurrence/spec.md")
        once("That answer is the chosen behaviour (#591, the maintainer's decision on #588)", in: retry, "create-retry spec")
        XCTAssertNil(retry.range(of: "Changing that is not part of this requirement."))
    }
}
