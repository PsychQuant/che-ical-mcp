import XCTest
@testable import CheICalMCP

/// #625: texts about `--setup` that said a run requests access by itself. An interactive run opens the
/// setup window and issues a request only when a row's Grant button is clicked; a non-interactive run
/// requests nothing (#143), it reports each entity's status.
final class SetupTextsDocsTests: XCTestCase {

    private func repoFile(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The section from `heading` up to the next heading of the same or a higher level. A `#` line
    /// inside a fenced code block (a shell comment) is not a heading.
    private func section(_ heading: String, in text: String) throws -> String {
        let lines = text.components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex(of: heading), "missing heading \(heading)")
        let level = heading.prefix { $0 == "#" }.count
        var end = lines.endIndex
        var inFence = false
        for index in (start + 1)..<lines.endIndex {
            let line = lines[index]
            if line.hasPrefix("```") { inFence.toggle(); continue }
            let hashes = line.prefix { $0 == "#" }.count
            if !inFence, hashes > 0, hashes <= level, line.dropFirst(hashes).hasPrefix(" ") { end = index; break }
        }
        return lines[start..<end].joined(separator: "\n")
    }

    private func count(_ phrase: String, in text: String) -> Int {
        text.components(separatedBy: phrase).count - 1
    }

    /// The three troubleshooting sentences for an entry missing from the Privacy & Security pane name the
    /// Grant button once each, and say the request that button issues adds the entry, not the launch.
    func testTheThreeNotListedSentencesNameTheGrantButton() throws {
        let places: [(file: String, heading: String)] = [
            ("mcpb/README.md", "### Alt method — manually toggle in System Settings"),
            ("plugin/skills/troubleshoot-tcc/SKILL.md", "### Step 6: Manual fallback (when --setup keeps failing)"),
            ("README.md", "### launchd / Automation"),
        ]
        for place in places {
            let file = try repoFile(place.file)
            XCTAssertFalse(file.contains("the access request adds it"), "\(place.file): the launch is said to request")
            let part = try section(place.heading, in: file)
            XCTAssertEqual(count("Grant button", in: part), 1, "\(place.file): the Grant button is named once")
            XCTAssertEqual(count("click that entity's Grant button in the setup window", in: part), 1, place.file)
            XCTAssertEqual(count("the request that button issues adds the entry", in: part), 1, place.file)
            XCTAssertEqual(count("opening the window alone adds nothing", in: part), 1, place.file)
        }
    }

    /// The `README.md` note on a non-interactive `--setup` (#143) said to run it from Terminal "to
    /// trigger the dialog"; the dialog follows a Grant click in the window.
    func testTheNonInteractiveNoteSaysTheDialogFollowsAGrantClick() throws {
        let block = try section("### launchd / Automation", in: try repoFile("README.md"))
        XCTAssertFalse(block.contains("Run `--setup` from a real Terminal to trigger the dialog."))
        XCTAssertEqual(count("Run `--setup` from a real Terminal and click Grant in the window that opens to get the dialog.", in: block), 1)
    }

    /// The doc comments of `openingLines` and `requestBoth` say the non-interactive path requests nothing.
    func testTheSetupRunnerCommentsSayTheNonInteractivePathRequestsNothing() throws {
        let runner = try SourcePins.source("SetupRunner.swift")
        XCTAssertFalse(runner.contains("non-interactive path requests both"))
        XCTAssertFalse(runner.contains("/// Request Calendar then Reminders full access"))
        XCTAssertEqual(count("The non-interactive path requests nothing (#143)", in: runner), 1)
        XCTAssertEqual(count("so the request closures below are never called there", in: runner), 1)
        XCTAssertEqual(count("they are kept as printed (#625)", in: runner), 1)
    }

    /// The class docs of two test files: `SetupOpeningLinesTests` repeated the claim, and
    /// `ArchivedChangesDocsTests` named a count and a date its list no longer has.
    func testTheTestClassDocsMatchTheCode() throws {
        let opening = try repoFile("Tests/CheICalMCPTests/SetupOpeningLinesTests.swift")
        XCTAssertFalse(opening.contains("The non-interactive path requests both"))
        XCTAssertEqual(count("The non-interactive path requests nothing (#143)", in: opening), 1)
        let archived = try repoFile("Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift")
        XCTAssertFalse(archived.contains("the eight changes archived on 2026-12-02"))
        XCTAssertEqual(count("/// #580: the changes listed in `changes`", in: archived), 1)
    }

    /// The changelogs carry the change once.
    func testTheChangelogsCarryTheChange() throws {
        let phrase = "**`--setup` troubleshooting says the Grant click, not the launch, adds CheICalMCP to the Privacy pane** (#625)"
        XCTAssertEqual(count(phrase, in: try repoFile("CHANGELOG.md")), 1)
        let pluginPhrase = "**`troubleshoot-tcc` Step 6 says the Grant click adds CheICalMCP to the pane** (#625)"
        XCTAssertEqual(count(pluginPhrase, in: try repoFile("plugin/CHANGELOG.md")), 1)
        XCTAssertEqual(count(pluginPhrase, in: try repoFile("plugin/README.md")), 1)
    }
}
