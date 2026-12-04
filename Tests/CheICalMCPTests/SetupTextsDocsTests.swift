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
            // A request is what macOS needs before it lists an app; that the click lists it was not measured.
            XCTAssertFalse(part.contains("adds the entry"), place.file)
            XCTAssertEqual(count("a request is what macOS needs before it lists an app in this pane", in: part), 1, place.file)
            XCTAssertEqual(count("opening the window alone sends none (read from the code; not checked on a device)", in: part), 1, place.file)
            // The attribution `WARNING:` line lists its three possible causes without saying which; the remedy and
            // the nothing-to-click case are spelled out.
            XCTAssertFalse(part.contains("it says why"), place.file)
            // The line is found by its prefix (stderr lines may come first), each cause gets its own remedy, and
            // the nothing-to-click case needs full access to both entities.
            XCTAssertFalse(part.contains("Check the line after the first two"), place.file)
            XCTAssertEqual(count("Find the line that starts with `Authorization target:` or `WARNING: macOS will record this grant for` (lines on stderr may come before it).", in: part), 1, place.file)
            XCTAssertEqual(count("it lists the possible causes without saying which", in: part), 1, place.file)
            XCTAssertEqual(count("(unset both and run `--setup` again)", in: part), 1, place.file)
            XCTAssertEqual(count("a `could not re-exec` line to stderr and which unsetting them does not change", in: part), 1, place.file)
            XCTAssertEqual(count("If that app already has full access to both Calendar and Reminders, both rows show granted and there is nothing to click.", in: part), 1, place.file)
        }
    }

    /// The `README.md` note on a non-interactive `--setup` (#143) said to run it from Terminal "to
    /// trigger the dialog"; the dialog follows a Grant click in the window.
    func testTheNonInteractiveNoteSaysTheDialogFollowsAGrantClick() throws {
        let block = try section("### launchd / Automation", in: try repoFile("README.md"))
        XCTAssertFalse(block.contains("Run `--setup` from a real Terminal to trigger the dialog."))
        XCTAssertEqual(count("Run `--setup` from a real Terminal and click Grant in the window that opens to get the dialog.", in: block), 1)
        XCTAssertFalse(block.contains("prints manual-grant instructions"))
        XCTAssertEqual(count("prints what to do for each entity rather than blocking", in: block), 1)
    }

    /// The doc comments of `openingLines` and `requestBoth` say the non-interactive path requests nothing.
    func testTheSetupRunnerCommentsSayTheNonInteractivePathRequestsNothing() throws {
        let runner = try SourcePins.source("SetupRunner.swift")
        XCTAssertFalse(runner.contains("non-interactive path requests both"))
        XCTAssertFalse(runner.contains("/// Request Calendar then Reminders full access"))
        XCTAssertEqual(count("The non-interactive path requests nothing (#143)", in: runner), 1)
        XCTAssertEqual(count("so the request closures below are never called there", in: runner), 1)
        XCTAssertFalse(runner.contains("kept as printed"))
        XCTAssertFalse(runner.contains("only on a row that is not yet determined"))
        XCTAssertEqual(count("(a write-only row was not measured)", in: runner), 1)
        XCTAssertEqual(count("since #625 its two lines say so", in: runner), 1)
    }

    /// The class docs of two test files: `SetupOpeningLinesTests` repeated the claim, and
    /// `ArchivedChangesDocsTests` named a count and a date its list no longer has.
    func testTheTestClassDocsMatchTheCode() throws {
        let opening = try repoFile("Tests/CheICalMCPTests/SetupOpeningLinesTests.swift")
        XCTAssertFalse(opening.contains("The non-interactive path requests both"))
        XCTAssertEqual(count("The non-interactive path requests nothing (#143)", in: opening), 1)
        let archived = try repoFile("Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift")
        XCTAssertFalse(archived.contains("the eight changes archived on 2026-12-02"))
        XCTAssertFalse(archived.contains("later modifies two `setup-window-gui` requirements"))
        XCTAssertEqual(count("each such requirement is compared with the latest delta that modifies it", in: archived), 1)
        XCTAssertEqual(count("/// #580: the changes listed in `changes`", in: archived), 1)
    }

    /// #625 (maintainer decision): the canonical spec no longer quotes the old non-interactive line, and has
    /// a scenario for the new lines; the release gate no longer quotes it and checks the new lines.
    func testTheSpecAndTheGateNoLongerQuoteTheOldLines() throws {
        let spec = try repoFile("openspec/specs/setup-permission-flow/spec.md")
        XCTAssertFalse(spec.contains("Requesting Calendar & Reminders permissions"))
        XCTAssertEqual(count("#### Scenario: The non-interactive run's opening lines say nothing is requested", in: spec), 1)
        XCTAssertEqual(count("it SHALL NOT print the non-interactive path's opening lines on this path", in: spec), 1)
        XCTAssertEqual(count("the binary SHALL print that the session is non-interactive and nothing is requested", in: spec), 1)
        XCTAssertEqual(count("#### Scenario: The non-interactive run says what to do for each entity not granted", in: spec), 1)
        XCTAssertFalse(spec.contains("It SHALL refer to the app the grant belongs to"))
        XCTAssertEqual(count("it SHALL name the app to change as the one on that run's `Authorization target:` or `WARNING: macOS will record this grant for` line", in: spec), 1)
        XCTAssertEqual(count("it SHALL say only that this run was detected as non-interactive", in: spec), 1)
        let gate = try repoFile(".claude/rules/mcp-binary-version-testing.md")
        XCTAssertFalse(gate.contains("Requesting Calendar & Reminders permissions"))
        XCTAssertEqual(count("沒有非互動路徑的那兩行（`CheICalMCP Setup — non-interactive session: …`）", in: gate), 1)
        XCTAssertEqual(count("6. 非互動路徑（#625）：", in: gate), 1)
        XCTAssertEqual(count("SSH 會不會被判為非互動沒有量過", in: gate), 1)
        XCTAssertFalse(gate.contains("印出 `WARNING:` 那兩行之後"))
        XCTAssertEqual(count("判定只看兩件事：開頭兩行與下面兩行逐字相同；不出現對話框、不開視窗。", in: gate), 1)
        XCTAssertEqual(count("不送出請求這一步看不到", in: gate), 1)
        // The spec and the gate quote both printed lines word for word, so a wording change turns this red.
        for line in SetupRunner.openingLines(nonInteractive: true) {
            XCTAssertEqual(count(line, in: spec), 1, "spec quotes: \(line)")
            XCTAssertEqual(count(line, in: gate), 1, "gate quotes: \(line)")
        }
    }

    /// The changelogs carry the change once.
    func testTheChangelogsCarryTheChange() throws {
        let phrase = "**`--setup` texts say a Grant click, not the launch, sends the request** (#625)"
        let changelog = try repoFile("CHANGELOG.md")
        XCTAssertEqual(count(phrase, in: changelog), 1)
        XCTAssertFalse(changelog.contains("whether to change them is left to the maintainer"))
        XCTAssertFalse(changelog.contains("macOS shows its dialog only for a row"))
        XCTAssertEqual(count("New pins: the three sentences, the comments, the label, state and entity of each `--setup` window row, the one call of `requestBoth` (it passes `nonInteractive: true`), and that no status makes the non-interactive path call its request.", in: changelog), 1)
        XCTAssertEqual(count("That opening the window alone sends no request is read from the code; that macOS lists the app after a Grant click was not checked on a device.", in: changelog), 1)
        XCTAssertEqual(count("the non-interactive run's guidance now says what to do for each entity's state", in: changelog), 1)
        XCTAssertFalse(changelog.contains("the non-interactive run keeps its two lines"))
        XCTAssertEqual(count("they now say the session is non-interactive, that nothing is requested and no dialog can appear there, and how to grant access (maintainer decision on #625)", in: changelog), 1)
        let pluginPhrase = "**`troubleshoot-tcc` Step 6 says a Grant click, not the launch, sends the request** (#625)"
        XCTAssertEqual(count(pluginPhrase, in: try repoFile("plugin/CHANGELOG.md")), 1)
        XCTAssertEqual(count(pluginPhrase, in: try repoFile("plugin/README.md")), 1)
    }
}
