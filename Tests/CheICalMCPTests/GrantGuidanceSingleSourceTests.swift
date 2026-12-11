import XCTest
@testable import CheICalMCP

/// #672: `plugin/skills/troubleshoot-tcc/references/grant-attribution.md` is the one place that says
/// whose grant macOS checks and what to do. Its tables are rendered from
/// `grant-attribution.rows.json`, and every row is checked against the code: each start the code can
/// produce (`GrantStartModel`) falls on a row, and no row names a process the code does not establish.
///
/// To rewrite the tables after editing the rows file, run this class with `GRANT_GUIDANCE_WRITE=1`.
final class GrantGuidanceSingleSourceTests: XCTestCase {

    static let sourcePath = "plugin/skills/troubleshoot-tcc/references/grant-attribution.md"
    static let rowsPath = "plugin/skills/troubleshoot-tcc/references/grant-attribution.rows.json"

    private struct Row: Decodable {
        let id: String
        let signature: GrantStartModel.Signature
        let conclusion: String?
        let cause: String?
        let stderr: String?
        let checks: String?
        let line: String?
        let goes: String?
        let meaning: String?
        let action: String
    }

    private struct Table: Decodable {
        let columns: [String]
        let rows: [Row]
        let causes: [Row]?
    }

    private struct Rows: Decodable {
        let lines: [String: String]
        let server: Table
        let setup: Table
    }

    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func rows() throws -> Rows {
        let data = try Data(contentsOf: Self.root.appendingPathComponent(Self.rowsPath))
        return try JSONDecoder().decode(Rows.self, from: data)
    }

    private func source() throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(Self.sourcePath), encoding: .utf8)
    }

    // MARK: - Rendering

    private func table(_ columns: [String], _ cells: [[String]]) throws -> String {
        var out = ["| " + columns.joined(separator: " | ") + " |", "|" + String(repeating: "---|", count: columns.count)]
        for row in cells {
            for cell in row { XCTAssertFalse(cell.contains("|") || cell.contains("\n"), "a cell cannot hold a bar or a line break: \(cell)") }
            out.append("| " + row.joined(separator: " | ") + " |")
        }
        return out.joined(separator: "\n")
    }

    private func rendered(_ rows: Rows) throws -> [(name: String, text: String)] {
        let causes = try XCTUnwrap(rows.setup.causes)
        return [
            ("server", try table(rows.server.columns, rows.server.rows.map {
                [$0.id, try XCTUnwrap($0.stderr), try XCTUnwrap($0.checks), $0.action]
            })),
            ("setup", try table(rows.setup.columns, rows.setup.rows.map {
                [$0.id, try XCTUnwrap($0.line), try XCTUnwrap($0.goes), $0.action]
            })),
            ("causes", try table(["Cause", "This run's stderr", "What it means", "What to do"], causes.map {
                [$0.id, try XCTUnwrap($0.stderr), try XCTUnwrap($0.meaning), $0.action]
            })),
        ]
    }

    /// The committed file holds exactly the tables the rows file renders to, each once, between its markers.
    func testTheSourceHoldsTheTablesRenderedFromTheRows() throws {
        var text = try source()
        let write = ProcessInfo.processInfo.environment["GRANT_GUIDANCE_WRITE"] == "1"
        for (name, table) in try rendered(try rows()) {
            let open = "<!-- rows:\(name) -->\n", close = "<!-- /rows:\(name) -->"
            let start = try XCTUnwrap(text.range(of: open), "missing marker \(open)")
            let end = try XCTUnwrap(text.range(of: close, range: start.upperBound..<text.endIndex), "missing marker \(close)")
            let body = String(text[start.upperBound..<end.lowerBound])
            if write {
                text.replaceSubrange(start.upperBound..<end.lowerBound, with: table + "\n")
            } else {
                XCTAssertEqual(body, table + "\n", "the \(name) table differs from its rows; run with GRANT_GUIDANCE_WRITE=1")
            }
            XCTAssertEqual(text.components(separatedBy: open).count - 1, 1, "marker \(name) appears once")
        }
        if write { try text.write(to: Self.root.appendingPathComponent(Self.sourcePath), atomically: true, encoding: .utf8) }
    }

    // MARK: - Row truth

    private func firstMatch(_ table: [Row], _ start: GrantStartModel.Start, _ lines: [String: String]) -> Row? {
        table.first { $0.signature.matches(start, lines: lines) }
    }

    /// The three messages of `main.swift`'s start-up switch are the ones the model prints, in file order.
    func testTheModelReadsThreeMessagesFromMain() throws {
        let messages = try GrantStartModel.mainMessages()
        let rows = try rows()
        XCTAssertEqual(messages.count, 3)
        XCTAssertTrue(messages[0].hasPrefix(try XCTUnwrap(rows.lines["failed"])), messages[0])
        XCTAssertTrue(messages[1].hasPrefix(try XCTUnwrap(rows.lines["ineffective"])), messages[1])
        XCTAssertTrue(messages[2].hasPrefix(try XCTUnwrap(rows.lines["unavailable"])), messages[2])
        // The switch the model reproduces: a change of its cases has to be looked at here.
        let main = try SourcePins.source("main.swift")
        for pin in ["case .reexec(let reason):", "case .skip(.alreadyDisclaimed):", "case .skip(.disclaimIneffective):",
                    "case .skip(.responsibilityUnavailable(let reason)):"] {
            XCTAssertEqual(main.components(separatedBy: pin).count - 1, 1, pin)
        }
    }

    /// Every start of a server or a `--cli` run falls on a row of the server table (the table is closed),
    /// a row that names CheICalMCP is matched only when CheICalMCP is checked, a row that names a host only
    /// when a host is, and every row is matched by some start.
    func testEveryServerStartFallsOnARowThatSaysNoMoreThanTheCode() throws {
        let rows = try rows()
        let messages = try GrantStartModel.mainMessages()
        var matched: [String: Int] = [:]
        for scenario in GrantStartModel.Scenario.all where scenario.command != .setup {
            let start = GrantStartModel.run(scenario, messages: messages)
            guard let row = firstMatch(rows.server.rows, start, rows.lines) else {
                XCTFail("no row for \(scenario): \(start.lines)")
                continue
            }
            matched[row.id, default: 0] += 1
            switch try XCTUnwrap(row.conclusion) {
            case "not-told":
                break
            case "cheicalmcp":
                XCTAssertEqual(start.checked, .cheICalMCP, "\(row.id) names CheICalMCP for \(scenario): \(start.lines)")
            case "host:reexec-line":
                guard case .host(let name) = start.checked else {
                    XCTFail("\(row.id) names a host for \(scenario): \(start.lines)")
                    continue
                }
                let line = try XCTUnwrap(start.startup.first)
                XCTAssertTrue(line.contains(name), "\(row.id): the re-executing line names \(name): \(line)")
            case "host:drift-line":
                guard case .host = start.checked else {
                    XCTFail("\(row.id) names a host for \(scenario): \(start.lines)")
                    continue
                }
                // The line names the host by its app, or says it has no path to name it by.
                let unnamed = scenario.responsible == .unnamedHost && !(start.reexecuted && scenario.reexec == .lookupFailsThenHost)
                let named = unnamed ? "(no path reported)" : "Terminal"
                let prefix = try XCTUnwrap(rows.lines["driftHost"])
                for line in start.lines where line.hasPrefix(prefix) {
                    XCTAssertTrue(line.contains(named), "\(row.id): the drift line names \(named): \(line)")
                }
            case let other:
                XCTFail("unknown conclusion \(other) in \(row.id)")
            }
        }
        for row in rows.server.rows { XCTAssertGreaterThan(matched[row.id, default: 0], 0, "no start matches \(row.id)") }
    }

    /// The same for a `--setup` run and its table, and for the causes of row T2: exactly one cause matches,
    /// and it is the one the start had.
    func testEverySetupRunFallsOnARowThatSaysNoMoreThanTheCode() throws {
        let rows = try rows()
        let causes = try XCTUnwrap(rows.setup.causes)
        let messages = try GrantStartModel.mainMessages()
        var matched: [String: Int] = [:]
        for scenario in GrantStartModel.Scenario.all where scenario.command == .setup {
            let start = GrantStartModel.run(scenario, messages: messages)
            guard let row = firstMatch(rows.setup.rows, start, rows.lines) else {
                XCTFail("no row for \(scenario): \(start.lines)")
                continue
            }
            matched[row.id, default: 0] += 1
            switch try XCTUnwrap(row.conclusion) {
            case "not-told":
                break
            case "cheicalmcp":
                XCTAssertEqual(start.checked, .cheICalMCP, "\(row.id) for \(scenario): \(start.lines)")
            case "host:target-line":
                guard case .host = start.checked else {
                    XCTFail("\(row.id) names a host for \(scenario): \(start.lines)")
                    continue
                }
                let found = causes.filter { $0.signature.matches(start, lines: rows.lines) }
                XCTAssertEqual(found.count, 1, "one cause for \(scenario): \(start.lines)")
                guard let cause = found.first else { continue }
                matched[cause.id, default: 0] += 1
                switch try XCTUnwrap(cause.cause) {
                case "optOut":
                    // Set, or the other variable was there and the lookup failed at start-up: the cell says both.
                    let flapped = scenario.variables.hasInherited && scenario.responsible == .unavailableThenHost
                    XCTAssertTrue(!start.reexecuted && (flapped || (scenario.variables.hasOptOut && !scenario.variables.hasInherited)), "\(scenario)")
                case "inherited":
                    XCTAssertTrue(scenario.variables.hasInherited && !start.reexecuted, "\(scenario)")
                case "reexecDidNotWork":
                    XCTAssertTrue(start.reexecuted && scenario.reexec != .lookupFailsThenHost, "\(scenario)")
                case "lookupFailedAtStart":
                    XCTAssertEqual(scenario.responsible, .unavailableThenHost, "\(scenario)")
                case "lookupsDisagreed":
                    XCTAssertTrue(start.reexecuted && scenario.reexec == .lookupFailsThenHost, "\(scenario)")
                case let other:
                    XCTFail("unknown cause \(other)")
                }
            case let other:
                XCTFail("unknown conclusion \(other) in \(row.id)")
            }
        }
        for row in rows.setup.rows + causes { XCTAssertGreaterThan(matched[row.id, default: 0], 0, "no run matches \(row.id)") }
    }

    // MARK: - Quotes

    /// Every `[che-ical-mcp]`, `[drift]`, `[banner]`, `Authorization target:` and `WARNING:` line the rows
    /// quote is the start of a line the code prints in some start, and every line kind of the rows file is.
    func testEveryQuotedLineIsOneTheCodePrints() throws {
        let rows = try rows()
        let messages = try GrantStartModel.mainMessages()
        var printed = Set<String>()
        for scenario in GrantStartModel.Scenario.all {
            printed.formUnion(GrantStartModel.run(scenario, messages: messages).lines)
        }
        func isPrinted(_ quote: String) -> Bool { printed.contains { $0.hasPrefix(quote) } }
        for (key, literal) in rows.lines { XCTAssertTrue(isPrinted(literal), "\(key): no start prints \(literal)") }

        let cells = (rows.server.rows + rows.setup.rows + (rows.setup.causes ?? [])).flatMap {
            [$0.stderr, $0.checks, $0.line, $0.goes, $0.meaning, $0.action].compactMap { $0 }
        }
        let starts = ["[che-ical-mcp]", "[drift]", "[banner]", "Authorization target:", "WARNING:"]
        var checked = 0
        for cell in cells {
            let parts = cell.components(separatedBy: "`")
            for index in stride(from: 1, to: parts.count, by: 2) where starts.contains(where: parts[index].hasPrefix) {
                // The quote up to its first placeholder: an ellipsis, a parenthesised one, or an angle bracket.
                var quote = parts[index]
                for stop in [" …", "(…)", "<"] {
                    if let range = quote.range(of: stop) { quote = String(quote[..<range.lowerBound]) }
                }
                quote = quote.trimmingCharacters(in: .whitespaces)
                XCTAssertTrue(isPrinted(quote), "not a line the code prints: \(parts[index])")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 15)
    }

    /// What a reader matches on is what the machine matches on: every printed line a row's first cell quotes
    /// is a line kind its signature names, every line kind the signature requires is quoted there, and the
    /// second cell opens with the conclusion the row is checked for.
    func testEachRowsCellsSayWhatItsSignatureAndConclusionSay() throws {
        let rows = try rows()
        let starts = ["[che-ical-mcp]", "[drift]", "[banner]", "Authorization target:", "WARNING:"]
        func kinds(in cell: String) -> [(quote: String, key: String?)] {
            let parts = cell.components(separatedBy: "`")
            return stride(from: 1, to: parts.count, by: 2).compactMap { index -> (String, String?)? in
                var quote = parts[index]
                // A bare tag (`[che-ical-mcp]`) names no line.
                guard starts.contains(where: quote.hasPrefix), !starts.contains(quote), quote != "[drift]" else { return nil }
                for stop in [" …", "(…)", "<"] {
                    if let range = quote.range(of: stop) { quote = String(quote[..<range.lowerBound]) }
                }
                quote = quote.trimmingCharacters(in: .whitespaces)
                // The line kind whose literal the quote is, or opens, or is opened by.
                // The longest literal wins, in key order, so the answer does not depend on dictionary order.
                let key = rows.lines.filter { quote.hasPrefix($0.value) || $0.value.hasPrefix(quote) }
                    .sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }.first?.key
                return (parts[index], key)
            }
        }
        let all = rows.server.rows.map { ($0, $0.stderr, $0.checks) } + rows.setup.rows.map { ($0, $0.line, $0.goes) }
            + (rows.setup.causes ?? []).map { ($0, $0.stderr, Optional<String>.none) }
        for (row, first, second) in all {
            let cell = try XCTUnwrap(first)
            let signature = row.signature
            let named = Set((signature.all ?? []) + (signature.any ?? []) + (signature.none ?? []) + (signature.order ?? []).flatMap { $0 })
            for (quote, key) in kinds(in: cell) {
                let key = try XCTUnwrap(key, "\(row.id) quotes a line the rows file has no kind for: \(quote)")
                XCTAssertTrue(named.contains(key), "\(row.id) quotes `\(quote)`, which its signature does not name")
            }
            let quoted = Set(kinds(in: cell).compactMap(\.key))
            for key in (signature.all ?? []) + (signature.any ?? []) {
                XCTAssertTrue(quoted.contains(key), "\(row.id) requires \(key), which its first cell does not quote")
            }
            guard let second, let conclusion = row.conclusion else { continue }
            let opening: [String]
            switch conclusion {
            case "cheicalmcp": opening = ["CheICalMCP"]
            case "not-told": opening = ["Not told"]
            default: opening = ["Another process, not CheICalMCP", "The host", "The process named there"]
            }
            XCTAssertTrue(opening.contains(where: second.hasPrefix), "\(row.id) is checked as \(conclusion) but reads: \(second)")
        }
    }

    /// A signature's order and its `startup` and `banner` words are enforced: lines in the other order do not
    /// match, and a word the matcher does not know matches nothing.
    func testASignaturesOrderAndWordsAreEnforced() throws {
        let rows = try rows()
        let s2 = try XCTUnwrap(rows.server.rows.first { $0.id == "S2" })
        let reexec = try XCTUnwrap(rows.lines["reexecUnusable"]) + " …", ineffective = try XCTUnwrap(rows.lines["ineffective"]) + " …"
        func start(_ lines: [String]) -> GrantStartModel.Start {
            GrantStartModel.Start(startup: lines, banner: nil, target: nil, checked: .notKnown, reexecuted: true)
        }
        XCTAssertTrue(s2.signature.matches(start([reexec, ineffective]), lines: rows.lines))
        XCTAssertFalse(s2.signature.matches(start([ineffective, reexec]), lines: rows.lines))
        XCTAssertNotNil(s2.signature.order)
        // `only` is one line: the same line twice does not match.
        let s9 = try XCTUnwrap(rows.server.rows.first { $0.id == "S9" })
        XCTAssertTrue(s9.signature.matches(start([reexec]), lines: rows.lines))
        XCTAssertFalse(s9.signature.matches(start([reexec, reexec]), lines: rows.lines))
        var odd = GrantStartModel.Signature()
        odd.startup = "onyl"
        XCTAssertFalse(odd.matches(start([]), lines: rows.lines))
        odd = GrantStartModel.Signature()
        odd.banner = "print"
        XCTAssertFalse(odd.matches(start([]), lines: rows.lines))
        for row in rows.server.rows + rows.setup.rows + (rows.setup.causes ?? []) {
            XCTAssertTrue([nil, "none", "only"].contains(row.signature.startup), row.id)
            XCTAssertTrue([nil, "printed", "absent"].contains(row.signature.banner), row.id)
        }
    }

    /// Section 1 lists the steps of `SelfDisclaim.decide` in the order the code takes them.
    func testTheStartUpStepsAreInTheCodesOrder() throws {
        let code = try SourcePins.source("SelfDisclaim.swift")
        let body = try XCTUnwrap(code.range(of: "static func decide(")).upperBound
        let tokens = ["environment[disclaimedSentinel]", "flagsWithoutTCCAccess.contains", "environment[optOutVariable]",
                      "case .unavailable(let reason):", "where process.isSelf:", "flags.contains(\"--setup\")",
                      "hostIsRestricted(calendar:", "environment[forceVariable]", "hostGrantIsUsable(calendar:"]
        var from = body
        for token in tokens {
            let found = try XCTUnwrap(code.range(of: token, range: from..<code.endIndex), "decide no longer has \(token) in this order")
            from = found.upperBound
        }
        let text = try source()
        // Each step in full, so a change of what a step concludes is a change of this list.
        let steps = [
            "1. `CHE_ICAL_MCP_DISCLAIMED` is set: no re-exec. If another process is still responsible, it prints the `CHE_ICAL_MCP_DISCLAIMED is set but another process is still responsible for this one` line.",
            "2. The command is `--version`, `-v`, `--help`, `-h` or `--self-update`: no re-exec.",
            "3. `CHE_ICAL_MCP_NO_DISCLAIM` is set: no re-exec, and no line.",
            "4. The responsible process cannot be looked up: no re-exec, and it prints the `responsible process unavailable` line.",
            "5. CheICalMCP is already its own responsible process: nothing to do, and no line.",
            "6. The command is `--setup` (without `--print-tcc-path`) under a host: re-exec.",
            "7. A policy restricts the host's Calendar or Reminders access: no re-exec, and no line (#367).",
            "8. `CHE_ICAL_MCP_FORCE_DISCLAIM` is set: re-exec.",
            "9. The host has full access to both Calendar and Reminders: its grant is kept, and no line.",
            "10. Otherwise: re-exec.",
        ]
        var at = text.startIndex
        for step in steps {
            XCTAssertEqual(text.components(separatedBy: step + "\n").count - 1, 1, step)
            let found = try XCTUnwrap(text.range(of: step, range: at..<text.endIndex), step)
            at = found.upperBound
        }
    }
}
