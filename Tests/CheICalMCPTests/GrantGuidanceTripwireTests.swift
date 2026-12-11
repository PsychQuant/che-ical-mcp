import XCTest
@testable import CheICalMCP

/// #672: outside `grant-attribution.md`, no document says whose grant macOS checks or what to click or
/// switch on. A sentence that does is flagged here and has to become a pointer to the source, move into it,
/// or be listed in `allowed` with its reason.
///
/// Scanned: the user-facing documents (`scanned`). Not scanned, and why:
/// - `CHANGELOG.md`, `plugin/CHANGELOG.md` and the version histories of the three READMEs: records of past
///   changes, which say what a release said at the time;
/// - `openspec/**`: the behaviour specs of printed text (#671);
/// - `.claude/rules/mcp-binary-version-testing.md`: device-check procedures written for the maintainer;
/// - the source itself.
///
/// What this cannot hold: a sentence phrased outside `patterns`. The patterns were built from the sentences
/// reviewers flagged in the six rounds of #651; `testTheScannerFlagsTheSentencesItWasBuiltFrom` keeps a
/// sample of them.
final class GrantGuidanceTripwireTests: XCTestCase {

    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Files and directories scanned; a directory is scanned for the file names given.
    static let scanned: [String] = [
        "README.md", "README_zh-TW.md", "mcpb/README.md", "plugin/README.md", "plugin/CLAUDE.md",
        "AGENTS.md", "CLAUDE.md", "PROMOTION.md", "PRIVACY.md", "mcpb/PRIVACY.md",
    ]
    static let scannedTrees: [(directory: String, name: (String) -> Bool)] = [
        ("plugin/rules", { $0.hasSuffix(".md") }),
        ("plugin/skills", { $0 == "SKILL.md" }),
        ("plugin/commands", { $0.hasSuffix(".md") }),
        ("docs", { $0.hasSuffix(".md") }),
    ]

    /// The heading a README's record of past releases starts at; the text from there to the next heading of
    /// the same level is not scanned.
    static let versionHistory: [String: String] = [
        "README.md": "## Version History", "README_zh-TW.md": "## 版本歷史", "plugin/README.md": "### Changelog",
    ]

    static let patterns: [String] = [
        #"\btoggl(e|ed|es|ing)\b[^.\n|]{0,60}\bON\b"#,
        #"\bmacOS checks\b"#,
        #"\bCheICalMCP's own grant\b"#,
        #"\bversion-number entr(y|ies)\b"#,
        #"\b(entry|entries)\b[^.\n|]{0,40}\b(matters?|counts?|is checked|is the one)\b"#,
        #"\b(host[- ]layer|host's|version-number|CheICalMCP)\W{0,3}entr(y|ies)\b"#,
        #"\bgrant\b[^.\n|]{0,30}\b(goes|lands|is used|is CheICalMCP's)\b"#,
        #"\b(uses?|used|using) (that grant|its (own )?grant|CheICalMCP's|the `?CheICalMCP`? grant)"#,
        #"\bre-execs?\b[^.\n|]{0,40}\bonto\b|falls back to the `?CheICalMCP"#,
        #"(?i)create[^.\n|]{0,30}\bgrant\b|\bAllow the macOS prompt\b|\btoggle\b|\bswitch(es|ing|ed)?\b[^.\n|]{0,40}\bon\b|(?<!-)\bclick(ing)?\b|\bresponsible process\b|\b(is|are) attributed to\b|\bwrite.only\b[^.\n|]{0,30}full access"#,
        #"歸屬|改用 CheICalMCP|點選|打開[^。\n]{0,30}(CheICalMCP|版本號)"#,
    ]

    private static let compiled: [NSRegularExpression] = patterns.map { try! NSRegularExpression(pattern: $0) }
    private static let splitter = try! NSRegularExpression(pattern: #"(?<=[.!?。])\s+|\n|\s\|\s"#)

    /// A sentence, a line or a table cell.
    static func units(_ text: String) -> [String] {
        let whole = NSRange(text.startIndex..., in: text)
        var out: [String] = []
        var from = text.startIndex
        for match in splitter.matches(in: text, range: whole) {
            guard let range = Range(match.range, in: text) else { continue }
            out.append(String(text[from..<range.lowerBound]))
            from = range.upperBound
        }
        out.append(String(text[from...]))
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func flagged(_ unit: String) -> Bool {
        let whole = NSRange(unit.startIndex..., in: unit)
        return compiled.contains { $0.firstMatch(in: unit, range: whole) != nil }
    }

    /// The pointer every document uses, in English and in Chinese. Group 1 is the link.
    static let pointer = try! NSRegularExpression(pattern:
        #"^(?:> |- )?Which grant macOS checks, and what to click or switch on: \[grant-attribution\]\(([^)\s]+)\)\.$|^(?:> |- )?macOS 檢查哪一個授權、要按什麼或開哪個開關：見 \[grant-attribution\]\(([^)\s]+)\)（英文）。$"#)

    private static let anyLink = try! NSRegularExpression(pattern: #"\]\(([^)\s]*grant-attribution\.md[^)\s]*)\)"#)

    /// The target of every markdown link to the source in a unit.
    static func sourceLinks(_ unit: String) -> [String] {
        anyLink.matches(in: unit, range: NSRange(unit.startIndex..., in: unit)).compactMap {
            Range($0.range(at: 1), in: unit).map { String(unit[$0]) }
        }
    }

    static func pointerLink(_ unit: String) -> String? {
        let whole = NSRange(unit.startIndex..., in: unit)
        guard let match = pointer.firstMatch(in: unit, range: whole) else { return nil }
        for group in 1...2 {
            if let range = Range(match.range(at: group), in: unit) { return String(unit[range]) }
        }
        return nil
    }

    /// Flagged units that stay, each with its reason. `file` is the path from the repository root; `unit` is
    /// the whole unit, so a sentence added to it is flagged again.
    static let allowed: [(file: String, unit: String, reason: String)] = [
        ("README.md", "On first use, macOS prompts for **Calendar** and **Reminders** access — click **Allow**.", firstUse),
        ("README.md", "Click **Allow** for both.", firstUse),
        ("plugin/README.md", "On first use, macOS will prompt for **Calendar** and **Reminders** access - click \"Allow\".", firstUse),
        ("README_zh-TW.md", "首次使用時，macOS 會跳出**行事曆**與**提醒事項**的存取請求 — 點選**允許**。想從原始碼建置、就地升級，或在 SSH／launchd／VS Code 下執行？完整說明見下方 [安裝方式](#安裝方式)。", firstUse),
        ("README_zh-TW.md", "首次使用時，macOS 會詢問**行事曆**和**提醒事項**存取權限。請點選**允許**。", firstUse),
        ("README.md", "> Instead: Switch CheICalMCP on, or off and on, in System Settings → Privacy & Security → Calendar / Reminders ([#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)).", staleRecord),
        ("mcpb/README.md", "Switch CheICalMCP on, or off and on, in System Settings → Privacy & Security → Calendar / Reminders ([#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)).", staleRecord),
        ("mcpb/README.md", "(Nothing is requested until you click a Grant button there; macOS shows its permission dialog for a row that is not yet determined, and a denied row gets none and has its own Open System Settings button.",
         "the second line an interactive `--setup` prints, quoted; `testTheQuotedSetupLineIsTheOneTheCodePrints` holds it to the code"),
        ("README.md", "A followed entry is checked like any other (#236): an edit made in between is refused, naming the field, and so is a field that the recreate or this server's own later operations changed (a weekly reminder's create after its completion and its next occurrence's delete: `due_date` and `start_date`), with a text that names this server's own later operations among the possible sources (#540).", "about undo entries, not grants"),
        ("plugin/rules/modules/lodging.md", "The record is found by scanning the entries' `reservation` field, and a record counts for a message only when it has the same normalised reservation number **and** the same property, **and** the message states no dates or states the record's check-in and check-out days (a notice for the same number on other days is shown with the record and asked about); a record with the number and another property (a reused number), a record written before #365 (it has no property), and any record that a message naming no property meets are shown next to the message and the user is asked; they suppress nothing by themselves.", "about lodging records, not grants"),
        ("plugin/skills/itinerary-check/SKILL.md", "The output is UTF-8 JSON (`trip_folder`, `complete`, `total`, `unreadable`, `files`); a `complete: false` list stopped early or could not open or list a folder (or check an entry), and `unreadable` counts stored names that hold a control or format character (a newline, a bidi override, a zero-width space) or are not text: the helper never prints them, and the report counts them as not read.", "about the itinerary check's output, not grants"),
    ]
    private static let firstUse = "the install step for the first prompt of a new install; whose prompt it is, and what to do when none appears, is in the source"
    private static let staleRecord = "the remedy the binary prints for a TCC record it no longer satisfies (#154, #382), in the section about that record; the source says when it helps"

    static func isAllowed(_ entry: (file: String, unit: String, reason: String), _ file: String, _ unit: String) -> Bool {
        entry.file == file && entry.unit == unit
    }

    /// The line `mcpb/README.md` quotes from an interactive `--setup` is the line the code prints.
    func testTheQuotedSetupLineIsTheOneTheCodePrints() throws {
        let printed = SetupRunner.openingLines(nonInteractive: false)
        let readme = try String(contentsOf: Self.root.appendingPathComponent("mcpb/README.md"), encoding: .utf8)
        XCTAssertEqual(printed.count, 2)
        for line in printed { XCTAssertEqual(readme.components(separatedBy: "\n" + line + "\n").count - 1, 1, line) }
        XCTAssertTrue(printed[1].hasPrefix("(Nothing is requested until you click a Grant button there; "))
    }

    private func files() throws -> [String] {
        var out = Self.scanned.filter { FileManager.default.fileExists(atPath: Self.root.appendingPathComponent($0).path) }
        for tree in Self.scannedTrees {
            let base = Self.root.appendingPathComponent(tree.directory)
            guard let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker where tree.name(url.lastPathComponent) {
                // The source's own directory is not scanned.
                if url.path.contains("/references/") { continue }
                out.append(String(url.path.dropFirst(Self.root.path.count + 1)))
            }
        }
        return out.sorted()
    }

    /// The text of a file without its record of past releases.
    private func scannedText(_ file: String) throws -> String {
        let text = try String(contentsOf: Self.root.appendingPathComponent(file), encoding: .utf8)
        guard let heading = Self.versionHistory[file] else { return text }
        var lines = text.components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex(of: heading), "\(file) has no heading \(heading)")
        let end = lines[(start + 1)...].firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex
        lines.removeSubrange(start..<end)
        return lines.joined(separator: "\n")
    }

    /// No document outside the source holds a flagged sentence, except a pointer and what `allowed` lists.
    func testNoDocumentOutsideTheSourceSaysWhoseGrantIsChecked() throws {
        var hits: [String] = []
        var used = Set<Int>()
        for file in try files() {
            for unit in Self.units(try scannedText(file)) where Self.flagged(unit) {
                if Self.pointerLink(unit) != nil { continue }
                if let index = Self.allowed.firstIndex(where: { Self.isAllowed($0, file, unit) }) {
                    used.insert(index)
                    continue
                }
                hits.append("\(file) | \(unit)")
            }
        }
        XCTAssertEqual(hits.count, 0, "sentences to move into the source, turn into a pointer, or allow:\n" + hits.joined(separator: "\n"))
        for (index, entry) in Self.allowed.enumerated() where !used.contains(index) {
            XCTFail("the allowed sentence is no longer in \(entry.file): \(entry.unit)")
        }
        for entry in Self.allowed { XCTAssertFalse(entry.reason.isEmpty, entry.unit) }
    }

    /// The scanner flags sentences of the kind it was built from, one or more for each pattern, and leaves
    /// plain sentences alone.
    func testTheScannerFlagsTheSentencesItWasBuiltFrom() throws {
        let guidance = [
            "Operative rule: keep BOTH the `CheICalMCP` entry AND the host-layer entry toggled ON for the host you use.",
            "The `TCC attribution` line in the output names the process macOS checks.",
            "From v1.23.0 the server uses CheICalMCP's own grant whenever the host has none.",
            "Then toggle the newest version-number entry on.",
            "For that build only the `CheICalMCP` entry counts.",
            "Also confirm the host-layer entry (Step 3) is present and ON.",
            "`Authorization target: CheICalMCP …` means the grant is CheICalMCP's.",
            "A host with full access keeps it; any other host uses its own grant.",
            "Restart the client so a host without full access re-execs onto that grant.",
            "Otherwise the server falls back to the `CheICalMCP` entry.",
            "Run `--setup` to create CheICalMCP's grant.",
            "Allow the macOS prompt for CheICalMCP.",
            "Look for CheICalMCP, toggle on.",
            "Switch CheICalMCP on in the pane.",
            "If both rows show granted there is nothing to click.",
            "The grant lands on CheICalMCP whichever app runs it.",
            "macOS TCC may attribute a check to the responsible process.",
            "A write-only row needs an upgrade to full access.",
            "權限對話框會歸屬於啟動 MCP server 的父程序。",
            "請點選允許。",
            "打開系統設定裡 CheICalMCP 的開關。",
        ]
        for sentence in guidance {
            XCTAssertEqual(Self.units(sentence).filter(Self.flagged).count, 1, "not flagged: \(sentence)")
        }
        let plain = [
            "List the events of a calendar between two dates.",
            "The binary is installed at `~/bin/CheICalMCP`.",
            "Run `--print-tcc-path` and read its output.",
            "列出兩個日期之間的行事曆事件。",
        ]
        for sentence in plain { XCTAssertFalse(Self.flagged(sentence), "flagged: \(sentence)") }
        XCTAssertEqual(Self.units("One. Two | three\nfour").count, 4)
    }

    /// Every link to the source, in a pointer sentence or not, leads to the source and to a heading it has.
    func testEveryPointerResolvesToAHeadingOfTheSource() throws {
        let sourcePath = GrantGuidanceSingleSourceTests.sourcePath
        let source = try String(contentsOf: Self.root.appendingPathComponent(sourcePath), encoding: .utf8)
        // GitHub's anchor of a heading: lower case, punctuation dropped, spaces to hyphens.
        let anchors = Set(source.components(separatedBy: "\n").filter { $0.hasPrefix("#") }.map { heading -> String in
            let title = heading.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).lowercased()
            return String(title.unicodeScalars.filter {
                CharacterSet.alphanumerics.contains($0) || $0 == " " || $0 == "-" || $0 == "_"
            }.map { $0 == " " ? "-" : Character($0) })
        })
        var found = 0
        var holders = Set<String>()
        for file in try files() {
            for unit in Self.units(try scannedText(file)) {
                if let pointer = Self.pointerLink(unit) {
                    found += 1
                    holders.insert(file)
                    XCTAssertEqual(Self.sourceLinks(unit), [pointer], "\(file): the pointer does not link to the source: \(pointer)")
                }
                for link in Self.sourceLinks(unit) {
                let parts = link.components(separatedBy: "#")
                XCTAssertLessThanOrEqual(parts.count, 2, link)
                let target = parts[0]
                // The `.mcpb` archive does not contain the source, so the bundle guide links to it on GitHub.
                if file.hasPrefix("mcpb/") { XCTAssertTrue(target.hasPrefix("https://"), "\(file): \(link)") }
                if target.hasPrefix("https://") {
                    XCTAssertEqual(target, "https://github.com/PsychQuant/che-ical-mcp/blob/main/" + sourcePath, "\(file): \(link)")
                } else {
                    let base = Self.root.appendingPathComponent(file).deletingLastPathComponent()
                    let resolved = base.appendingPathComponent(target).standardizedFileURL.path
                    XCTAssertEqual(resolved, Self.root.appendingPathComponent(sourcePath).standardizedFileURL.path, "\(file): \(link)")
                }
                if parts.count == 2 { XCTAssertTrue(anchors.contains(parts[1]), "\(file): no heading for #\(parts[1])") }
                }
            }
        }
        // The skill, the three READMEs, the bundle guide, the command and the plugin notes each hold one or more.
        XCTAssertGreaterThanOrEqual(found, 9)
        for file in ["README.md", "README_zh-TW.md", "mcpb/README.md", "plugin/CLAUDE.md", "plugin/commands/check-tcc.md",
                     "plugin/skills/troubleshoot-tcc/SKILL.md"] {
            XCTAssertTrue(holders.contains(file), "\(file) holds no pointer to the source")
        }
    }
}
