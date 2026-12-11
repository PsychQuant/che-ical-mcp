import XCTest
@testable import CheICalMCP

/// #671: the texts the binary prints or returns about missing Calendar or Reminders access say what the run
/// read and link to the grant-attribution reference (#672) for what to do. Two checks hold that:
/// the section anchors the code links to are headings of the reference, and no string literal of the sources
/// that hold these texts gives a step (a control to click, an entry to switch on, a variable to remove, a
/// client to restart) unless it is on the allowed list below, with its reason.
///
/// The scan reads string literals only, by patterns: a step phrased outside the patterns, or built from
/// pieces at run time, is not seen. Nor is a literal written inside an interpolation of another literal, or
/// the rest of a line after `//` when the line holds an odd number of quote characters before it.
final class PrintedGrantTextsTests: XCTestCase {

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The sources that hold texts about missing access.
    static let scanned = [
        "Sources/CheICalMCP/GrantGuidance.swift",
        "Sources/CheICalMCP/EventKit/ResponsibleProcessSource.swift",
        "Sources/CheICalMCP/EventKit/EventKitManager.swift",
        "Sources/CheICalMCP/EventKit/TCCDriftDetector.swift",
        "Sources/CheICalMCP/SetupRunner.swift",
        "Sources/CheICalMCP/SetupWindow.swift",
        "Sources/CheICalMCP/main.swift",
        "Sources/CheICalMCP/Version.swift",
        "Sources/CheICalMCP/SelfDisclaimRecord.swift",
    ]

    /// What counts as a step. Each is matched without regard to case.
    static let stepPatterns = [
        #"\bclick\b(?!ed)"#, #"\bswitch(es|ed)? (it|that entry|cheicalmcp|[a-z ]+) on\b"#, #"\boff and on\b"#, #"\btoggle\b"#,
        #"\benable\b"#, #"\ballow the\b"#, #"\brestart\b"#, #"\bunset\b"#, #"\bremove (both|it|the|that)\b"#,
        #"\bgrant via\b"#, #"\bopen system settings →"#, #"\bupgrade (it|cheicalmcp) to\b"#, #"\bgrant full disk access\b"#,
        #"\brun (it|this|the binary|its setup|`?--setup)\b"#, #"\bapprove\b"#, #"\bre-run\b"#,
        #"\bupgrade to\b"#, #"\bmanual remediation\b"#, #"\bturn (it|cheicalmcp) on\b"#,
        #"\bplugin install\b"#, #"\bask whoever\b"#,
    ]

    /// Literals that match a pattern and stay, each with the reason.
    private static let notAccess = "not about Calendar or Reminders access"
    private static let staleProcess = "the step for processes still running an older binary; the reference says it does not depend on which process macOS checks"
    private static let manager = "a policy restriction: whoever manages the Mac is the only one who can change it, and the reference says the same"
    private static let otherInstall = "names an install that does not depend on this server's access; not a step toward it"
    static let allowed: [(file: String, literal: String, reason: String)] = [
        ("Sources/CheICalMCP/EventKit/EventKitManager.swift", "nothing here changes it; ask whoever manages this Mac)", manager),
        ("Sources/CheICalMCP/EventKit/TCCDriftDetector.swift",
         "[banner] Calendar access is restricted by a policy (configuration profile or Screen Time); --setup cannot change it — ask whoever manages this Mac to allow Calendar access for the process macOS checks", manager),
        ("Sources/CheICalMCP/EventKit/EventKitManager.swift", "dependent on this access: the Claude Code plugin install ", otherInstall),
        ("Sources/CheICalMCP/EventKit/EventKitManager.swift", "(`claude plugin install che-ical-mcp@psychquant-claude-plugins`)", otherInstall),
        ("Sources/CheICalMCP/EventKit/EventKitManager.swift",
         "The event lookup failed, so this event may still exist. Do not create it again; try again, and restart the server if this keeps happening", notAccess),
        ("Sources/CheICalMCP/EventKit/EventKitManager.swift",
         "Nothing was written: the \\(WriteStorePool<AnyObject>.capacity) separate stores this server writes reminders through are all in use by other calls, or a new one could not see any data (too many stores open in this process). Try again when other calls have finished; if it persists, restart the server.", notAccess),
        ("Sources/CheICalMCP/EventKit/TCCDriftDetector.swift",
         "[drift]   → (binary path contains control chars; manual remediation: pkill the stale processes for binary at \\(safePath), then fully restart your Claude Code / Desktop host)", staleProcess),
        ("Sources/CheICalMCP/EventKit/TCCDriftDetector.swift",
         "[drift]   → pkill -f \\(shellSingleQuote(runningBinaryPath)) && fully restart your Claude Code / Desktop host", staleProcess),
    ]

    static func literals(of source: String) -> [String] {
        var out: [String] = []
        // Multi-line literals first, then what is left line by line.
        var rest = source
        while let open = rest.range(of: "\"\"\""), let close = rest.range(of: "\"\"\"", range: open.upperBound..<rest.endIndex) {
            out.append(String(rest[open.upperBound..<close.lowerBound]))
            rest.replaceSubrange(open.lowerBound..<close.upperBound, with: "")
        }
        let single = try! NSRegularExpression(pattern: #""((?:[^"\\\n]|\\.)*)""#)
        for line in rest.components(separatedBy: "\n") {
            let code = line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? line
            // A `//` inside a literal (a URL) would cut the line: read the whole line when it has one.
            let text = code.filter({ $0 == "\"" }).count % 2 == 0 ? code : line
            let ns = text as NSString
            for match in single.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                out.append(ns.substring(with: match.range(at: 1)))
            }
        }
        return out
    }

    static func isStep(_ literal: String) -> Bool {
        // A multi-line literal keeps its line breaks and indentation: a phrase written across two lines
        // is matched after runs of whitespace are made one space.
        let text = literal.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return stepPatterns.contains { text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    func testNoPrintedTextGivesAStep() throws {
        var used = Set<Int>()
        for file in Self.scanned {
            let source = try String(contentsOf: Self.root.appendingPathComponent(file), encoding: .utf8)
            for literal in Self.literals(of: source) where Self.isStep(literal) {
                if let index = Self.allowed.firstIndex(where: { $0.file == file && $0.literal == literal }) {
                    used.insert(index)
                } else {
                    XCTFail("\(file): a printed text gives a step: \(literal)")
                }
            }
        }
        for (index, entry) in Self.allowed.enumerated() where !used.contains(index) {
            XCTFail("the allowed literal is no longer in \(entry.file): \(entry.literal)")
        }
        for entry in Self.allowed { XCTAssertFalse(entry.reason.isEmpty, entry.literal) }
    }

    /// The scan sees a step when one is written, in a single-line and in a multi-line literal.
    func testTheScanSeesAStep() {
        let source = """
            let a = "Switch CheICalMCP on in System Settings."   // comment "click"
            let b = \"\"\"
                Restart the MCP client.
                \"\"\"
            let c = "macOS checks CheICalMCP itself for this process."
            let d = "What to do: https://example.test/a#b"
            """
        let steps = Self.literals(of: source).filter(Self.isStep)
        XCTAssertEqual(steps.count, 2, "\(steps)")
        XCTAssertTrue(steps.contains("Switch CheICalMCP on in System Settings."))
        XCTAssertTrue(steps.contains { $0.contains("Restart the MCP client.") })
        XCTAssertEqual(Self.literals(of: source).filter { $0.hasPrefix("What to do: https://example.test/a#b") }.count, 1)
    }

    /// GitHub's anchor for a heading: lower case, punctuation dropped, spaces to hyphens.
    static func anchor(ofHeading heading: String) -> String {
        let text = heading.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).lowercased()
        return "#" + String(text.unicodeScalars.compactMap { scalar -> Character? in
            if scalar == " " { return "-" }
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_" { return Character(scalar) }
            return nil
        })
    }

    func testTheLinkedSectionsAreHeadingsOfTheSource() throws {
        let prefix = "https://github.com/PsychQuant/che-ical-mcp/blob/main/"
        XCTAssertEqual(GrantGuidance.sourceURL, prefix + GrantGuidanceSingleSourceTests.sourcePath)
        let source = try String(contentsOf: Self.root.appendingPathComponent(GrantGuidanceSingleSourceTests.sourcePath), encoding: .utf8)
        let anchors = source.components(separatedBy: "\n").filter { $0.hasPrefix("## ") || $0.hasPrefix("### ") }.map(Self.anchor(ofHeading:))
        for url in [GrantGuidance.readingURL, GrantGuidance.setupURL, GrantGuidance.toolErrorURL] {
            XCTAssertTrue(url.hasPrefix(GrantGuidance.sourceURL + "#"), url)
            let anchor = String(url.dropFirst(GrantGuidance.sourceURL.count))
            XCTAssertEqual(anchors.filter { $0 == anchor }.count, 1, "\(anchor) is a heading of the source, once: \(anchors)")
        }
        XCTAssertEqual(GrantGuidance.readingURL, GrantGuidance.sourceURL + "#3-reading-the-servers-stderr")
        XCTAssertEqual(GrantGuidance.setupURL, GrantGuidance.sourceURL + "#4-giving-cheicalmcp-its-own-access")
        XCTAssertEqual(GrantGuidance.whatToDoForAServer, "What to do: " + GrantGuidance.readingURL)
        XCTAssertEqual(GrantGuidance.whatToDoInSetup, "What to do: " + GrantGuidance.setupURL)
        XCTAssertEqual(GrantGuidance.toolErrorURL, GrantGuidance.sourceURL + "#from-a-tool-error")
        XCTAssertEqual(GrantGuidance.whatToDoForAToolError, "What to do: " + GrantGuidance.toolErrorURL)
        // The part a tool error links to is inside section 3, before its table.
        let part = try XCTUnwrap(source.range(of: "\n### From a tool error\n"))
        let section3 = try XCTUnwrap(source.range(of: "\n## 3. Reading the server's stderr\n"))
        let table = try XCTUnwrap(source.range(of: "<!-- rows:server -->"))
        XCTAssertLessThan(section3.lowerBound, part.lowerBound)
        XCTAssertLessThan(part.lowerBound, table.lowerBound)
    }

    /// A path that holds a bidirectional control gets no runnable command, and the control is written out
    /// (the cross-model review of 2026-12-11): a viewer would show such a path in another order.
    func testAPathWithABidiControlGetsNoRunnableCommand() {
        for control in ["\u{202E}", "\u{2066}", "\u{200F}", "\u{061C}"] {
            let path = "/Users/u/bin/\(control)PCM/CheICalMCP"
            XCTAssertTrue(TCCDriftDetector.pathHasControlChars(path))
            let hint = EventKitManager.setupCommandHint(binaryPath: path)
            XCTAssertFalse(hint.contains("' --setup"), hint)
            XCTAssertFalse(hint.unicodeScalars.contains(where: TCCDriftDetector.isBidiControl), hint)
            XCTAssertTrue(hint.contains("\\u{"), hint)
            XCTAssertTrue(hint.hasSuffix("(its path has control characters, so no command is printed)"), hint)
        }
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/Users/u/bin/行事曆/CheICalMCP"))
        XCTAssertEqual(TCCDriftDetector.escapeBidiControls("a\u{202E}b"), "a\\u{202E}b")
        XCTAssertEqual(EventKitManager.setupCommandHint(binaryPath: "/Users/u/bin/CheICalMCP"), "'/Users/u/bin/CheICalMCP' --setup")
    }

    /// The setup window's model publishes on the main actor. The attribute sits on the class: when the
    /// target type was added above it (#671) the attribute went to that type instead, and a Grant click
    /// then published from another executor (the cross-model review of 2026-12-11).
    func testTheSetupModelIsOnTheMainActor() throws {
        let source = try String(contentsOf: Self.root.appendingPathComponent("Sources/CheICalMCP/SetupWindow.swift"), encoding: .utf8)
        XCTAssertEqual(source.components(separatedBy: "@MainActor\nfinal class SetupModel: ObservableObject {").count - 1, 1)
        XCTAssertNil(source.range(of: #"@MainActor\s*(///[^\n]*\n\s*)*enum "#, options: .regularExpression))
    }

    /// A line of the banner that reports a restriction is followed by the link, like every other line about
    /// missing access.
    func testTheRestrictedBannerLinesAreFollowedByTheLink() {
        let restricted = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []), version: "1.0.0", runningBinaryPath: "/Users/u/bin/CheICalMCP",
            pid: 1, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false, calendarRestricted: true, remindersStatus: .fullAccess)
        XCTAssertTrue(restricted.contains("for the process macOS checks\n[banner] \(GrantGuidance.whatToDoForAServer)\n"), restricted)
        let host = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [.hostRestrictedByPolicy(host: .appBundle(name: "Terminal"), hostPath: "/x")], skipReasons: []),
            version: "1.0.0", runningBinaryPath: "/Users/u/bin/CheICalMCP", pid: 1, bundleID: "com.checheng.CheICalMCP")
        XCTAssertTrue(host.hasSuffix("[drift]   → \(GrantGuidance.whatToDoForAServer)\n"), host)
    }
}
