import XCTest

/// #696: sentences on Calendar and Reminders access that the scan of #672 (`GrantGuidanceTripwireTests`) does not
/// reach: the SSH and launchd sections, the bundle's guide, the first-use lines, one plugin rule and one command.
final class GrantTextsLeftDocsTests: XCTestCase {
    private func read(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        // What a reader sees: without HTML comments. A fence of another kind would hide text from the checks below.
        let text = try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
            .replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: "", options: .regularExpression)
        XCTAssertNil(text.range(of: #"(?m)^[ >]*(~~~|````)"#, options: .regularExpression), "\(relative): only fences of three backticks")
        return text
    }

    /// The text from `heading` to the next heading of its level or above, without the rule line that closes a chapter.
    private func section(_ heading: String, of file: String) throws -> String {
        let text = try read(file)
        XCTAssertEqual(text.components(separatedBy: "\n").filter { $0.trimmingCharacters(in: .whitespaces) == heading }.count, 1, "\(file): \(heading)")
        let start = try XCTUnwrap(text.range(of: "\n\(heading)\n"), "\(file): \(heading)").upperBound
        let next = text.range(of: "\n#{1,\(heading.prefix { $0 == "#" }.count)} ", options: .regularExpression, range: start..<text.endIndex)?.lowerBound ?? text.endIndex
        let body = String(text[start..<next]).trimmingCharacters(in: .whitespacesAndNewlines)
        return body.hasSuffix("\n---") ? String(body.dropLast(4)).trimmingCharacters(in: .whitespacesAndNewlines) : body
    }

    // spec-example: grant-guidance-single-source / the texts on SSH
    func testTheTextsOnSSH() throws {
        XCTAssertEqual(try section("### SSH Access", of: "README.md"), Self.ssh)
        XCTAssertEqual(try section("### SSH 存取", of: "README_zh-TW.md"), Self.sshZh)
    }

    // spec-example: grant-guidance-single-source / the first-use lines
    func testTheFirstUseLines() throws {
        let line = "The first calendar call and the first reminder call can each make macOS ask for that access: approve it. When a call is refused, its error links to what to do."
        let zh = "第一次呼叫行事曆工具、第一次呼叫提醒事項工具時，macOS 可能各問一次存取權：請允許。呼叫被拒時，錯誤訊息裡有連結說明怎麼做。"
        /// The paragraph with index `n` after the command block that ends with `command`.
        func paragraph(_ n: Int, after command: String, of file: String) throws -> String {
            let text = try read(file)
            let end = try XCTUnwrap(text.range(of: command + "\n```\n\n"), "\(file): \(command)").upperBound
            return String(text[end...]).components(separatedBy: "\n\n")[n]
        }
        let add = "claude mcp add --scope user --transport stdio che-ical-mcp -- ~/bin/CheICalMCP"
        XCTAssertEqual(try paragraph(0, after: add, of: "README.md"), line + " Building from source, upgrading in place, or running under SSH / launchd / VS Code? See [Installation](#installation) for the full guide.")
        XCTAssertEqual(try paragraph(0, after: add, of: "README_zh-TW.md"), zh + "想從原始碼建置、就地升級，或在 SSH／launchd／VS Code 下執行？完整說明見下方 [安裝方式](#安裝方式)。")
        XCTAssertEqual(try section("### Grant Permissions", of: "README.md").components(separatedBy: "\n\n").first, line)
        XCTAssertEqual(try section("### 授予權限", of: "README_zh-TW.md").components(separatedBy: "\n\n").first, zh)
        XCTAssertEqual(try paragraph(1, after: "+x ~/bin/CheICalMCP", of: "plugin/README.md"), line)
        XCTAssertEqual(try section("## Permissions", of: "mcpb/PRIVACY.md").components(separatedBy: "\n\n").first,
                       "This extension uses two permissions of macOS. The first calendar call and the first reminder call can each make macOS ask for that one. When a call is refused, its error links to what to do.")
    }

    // spec-example: grant-guidance-single-source / one binary, by its fixed path
    func testOneBinaryByItsFixedPath() throws {
        let bundle = "$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP"
        /// Every line of every block of a file.
        func commands(of file: String) throws -> [String] {
            var inside = false, lines: [String] = []
            for raw in try read(file).components(separatedBy: "\n") {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("```") { inside.toggle() } else if inside, !line.isEmpty { lines.append(line) }
            }
            return lines
        }
        XCTAssertEqual(try commands(of: "plugin/commands/check-tcc.md"), [])
        XCTAssertEqual(try commands(of: "plugin/skills/troubleshoot-tcc/SKILL.md"), [])
        XCTAssertEqual(try commands(of: "mcpb/README.md"), ["ls \"\(bundle)\"", "\"\(bundle)\" --setup", "CheICalMCP Setup — opening the setup window...",
                       "(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access. Close the window to finish.)"])
        let table = """
        | The failing server | Command |
        |---|---|
        | Claude Desktop, from the `.mcpb` | `"$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --print-tcc-path` |
        | Claude Code, from the plugin | `"$HOME/bin/CheICalMCP" --print-tcc-path` |
        | Written into a client's configuration by hand | Ask the user for the path of the `CheICalMCP` file itself: the configuration's `command` can be a program that starts it. Put that path in single quotes, with each `'` in it written as `'\\''`, then `--print-tcc-path` |
        """
        for file in ["plugin/commands/check-tcc.md", "plugin/skills/troubleshoot-tcc/SKILL.md"] {
            let lines = try read(file).components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            let start = try XCTUnwrap(lines.firstIndex(of: "| The failing server | Command |"), file)
            XCTAssertEqual(lines[start...].prefix { $0.hasPrefix("|") }.joined(separator: "\n"), table, file)
            // No other line gives a command that starts the binary, searches or queries.
            for (n, line) in lines.enumerated() where !(start..<(start + 5)).contains(n) {
                XCTAssertNil(line.range(of: #"/CheICalMCP" -|\$BINARY|`(command )?(find|mdfind|sqlite3|plutil) "#, options: .regularExpression), "\(file): \(line)")
            }
            XCTAssertEqual(lines.filter { $0.contains("When the user has not said which client fails, or when that client has more than one, ask; run nothing for the others.") }.count, 1, file)
        }
        XCTAssertEqual(try section("### Verifying the fix worked", of: "mcpb/README.md"), "After Step 4, call the tool that failed once more, and only that one. The setup window's **Both granted** is a status, not a proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). If the call is still refused, do not go through the steps again: collect what [section 2 of grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) lists and report it.")
        XCTAssertEqual(try section("## Verifying the fix worked", of: "plugin/skills/troubleshoot-tcc/SKILL.md"), "Call the tool that failed once more, with the same arguments, unless that was already done after the change. When it works, stop: a second call would write a second time. No call of a tool that did not fail is needed. A record in the TCC database and the lines of `--print-tcc-path` are no proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). When the call is still refused, do not go through the steps again: collect and report as step 5 of the plugin's rule on access errors says.")
    }

    // spec-example: grant-guidance-single-source / the retry after an access error
    func testTheRetryAfterAnAccessError() throws {
        XCTAssertEqual(try section("## What to do", of: "plugin/rules/eventkit-error-debugging.md"), Self.steps)
        XCTAssertTrue(try section("### launchd / Automation", of: "README.md").hasPrefix("CheICalMCP asks for nothing when its parent process is `launchd` itself, when there is no login session at the screen, or, except in `--setup`, when the variable `CI` is set; a job started through another program inside the login session can get a dialog (see Detection below). Make the grant before the job runs, with `--setup`:"))
    }

    private static let steps = """
    1. **Stop**. Do not retry the failing tool.
    2. **Invoke the `troubleshoot-tcc` skill** or run the `/check-tcc` slash command (both wrap the v1.9.0 `--print-tcc-path` diagnostic flag).
    3. Read the binary's output carefully — it self-describes the current state and the appropriate fix path.
    4. Once something about the access has changed, whether the user changed it on their own or after the skill, call the original tool once more; when the skill has already done that, this is that call, and it is not made again. When it works, stop. `--print-tcc-path` cannot stand in for that call: it reports the context it runs in, which can differ from the failing server's.
    5. **If the call still fails**, it can be a bug. Collect and report:
       - the full error message, the `--print-tcc-path` output, the tool's name and its arguments, with everything in them that is the user's own replaced by a placeholder (titles, names, notes, places, dates and times, identifiers and paths are examples, not the whole list)
       - show the user this text, and file it at https://github.com/PsychQuant/che-ical-mcp/issues only when the user agrees: that page is public
    """

    private static let ssh = """
    macOS decides per process whose Calendar and Reminders access applies. What Terminal or Claude Code was given on the Mac does not carry over to an SSH session, and an SSH session may be unable to show a permission dialog. From v1.23.0 the start-up decision ([#343](https://github.com/PsychQuant/che-ical-mcp/issues/343)) applies over SSH as anywhere else; whether macOS then accepts CheICalMCP's own access has not been measured ([#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)).

    So there is one thing to try, and no promise that it works: give CheICalMCP its own access at the Mac itself ([section 4 of grant-attribution](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)), then call a tool over SSH. If it is still refused, collect what [section 2](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) lists and report it.

    Earlier versions of this section gave two workarounds that no longer stand (#696). Starting the server locally asks for nothing by itself. Full Disk Access for `sshd` is another permission: nothing in CheICalMCP reads it for Calendar or Reminders, and it lets SSH sessions read files that macOS otherwise keeps from them. If you gave it only for this, you can take it back.
    """

    private static let sshZh = """
    行事曆與提醒事項的存取權，macOS 是依行程判斷的。在這台 Mac 上給 Terminal 或 Claude Code 的權限不會延伸到 SSH 連線，而 SSH 連線裡可能無法顯示授權對話框。v1.23.0 起，啟動時的判斷（[#343](https://github.com/PsychQuant/che-ical-mcp/issues/343)）在 SSH 底下和其他地方相同；macOS 之後會不會接受 CheICalMCP 自己的存取權，還沒有量過（[#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)）。

    所以能試的只有一件事，而且不保證有用：在那台 Mac 前面讓 CheICalMCP 有自己的存取權（[grant-attribution 第 4 節](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)，英文），再從 SSH 呼叫工具。仍然被拒時，照[第 2 節](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect)收集資料並回報。

    這一節以前寫的兩個方法已經不成立（#696）。在本機啟動 server，本身不會送出任何存取請求。給 `sshd` 完整磁碟存取權是另一種權限：CheICalMCP 沒有任何地方用它來讀行事曆或提醒事項，而且它讓 SSH 連線讀得到 macOS 原本不給它讀的檔案。只為了這件事給過的，可以收回。
    """
}
