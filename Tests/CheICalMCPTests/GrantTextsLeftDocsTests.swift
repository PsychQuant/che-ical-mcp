import XCTest

/// #696: sentences on Calendar and Reminders access that the scan of #672 (`GrantGuidanceTripwireTests`) does not
/// reach: the SSH and launchd sections, the bundle's guide, the first-use lines, one plugin rule and one command.
final class GrantTextsLeftDocsTests: XCTestCase {
    private func read(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    /// The text from `heading` to the next heading of any level, without the rule line that closes a chapter.
    private func section(_ heading: String, of file: String) throws -> String {
        let text = try read(file)
        let start = try XCTUnwrap(text.range(of: "\n\(heading)\n"), "\(file): \(heading)").upperBound
        let next = text.range(of: #"\n#{1,6} "#, options: .regularExpression, range: start..<text.endIndex)?.lowerBound ?? text.endIndex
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
        let line = "The first calendar call and the first reminder call can each make macOS ask for that access: approve it. When a call is refused and nothing was asked, its error links to what to do."
        for (file, count) in [("README.md", 2), ("plugin/README.md", 1)] {
            XCTAssertEqual(try read(file).components(separatedBy: line).count - 1, count, file)
        }
        XCTAssertEqual(try read("README_zh-TW.md").components(separatedBy: "第一次呼叫行事曆工具、第一次呼叫提醒事項工具時，macOS 可能各問一次存取權：請允許。呼叫被拒而 macOS 什麼都沒問時，錯誤訊息裡有連結說明怎麼做。").count - 1, 2)
        XCTAssertEqual(try section("## Permissions", of: "mcpb/PRIVACY.md").components(separatedBy: "\n").first,
                       "This extension uses two permissions of macOS. The first calendar call and the first reminder call can each make macOS ask for that one:")
        for file in ["README.md", "README_zh-TW.md", "plugin/README.md", "mcpb/README.md", "mcpb/PRIVACY.md"] {
            for earlier in [#"(?i)on first use, macOS (will )?(prompts?|asks?|requests?)"#, "(首次|第一次)使用時，?macOS"] {
                XCTAssertNil(try read(file).range(of: earlier, options: .regularExpression), "\(file): \(earlier)")
            }
        }
    }

    // spec-example: grant-guidance-single-source / one binary, by its fixed path
    func testOneBinaryByItsFixedPath() throws {
        let bundle = "$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP"
        let byHand = #"plutil -extract mcpServers.che-ical-mcp.command raw "$HOME/Library/Application Support/Claude/claude_desktop_config.json""#
        func block(after heading: String, of file: String) throws -> [String] {
            let text = try read(file)
            let start = try XCTUnwrap(text.range(of: heading), "\(file): \(heading)").upperBound
            let open = try XCTUnwrap(text.range(of: "```bash\n", range: start..<text.endIndex), file).upperBound
            let close = try XCTUnwrap(text.range(of: "```", range: open..<text.endIndex), file).lowerBound
            return text[open..<close].components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        XCTAssertEqual(try block(after: "### Step 1 — name the installed binary", of: "mcpb/README.md"), ["BINARY=\"\(bundle)\"", #""$BINARY" --version"#])
        XCTAssertEqual(try block(after: "### Step 3 — run `--setup` from Terminal", of: "mcpb/README.md"), [#""$BINARY" --setup"#])
        XCTAssertEqual(try block(after: "1. **Locate the binaries.**", of: "plugin/commands/check-tcc.md"), [#"ls -l "\#(bundle)" "$HOME/bin/CheICalMCP""#, byHand])
        XCTAssertEqual(try block(after: "2. **Run the diagnostic**:", of: "plugin/commands/check-tcc.md"), [#""<path from step 1>" --print-tcc-path"#])
        XCTAssertEqual(try block(after: "### Step 1: Identify the failing host", of: "plugin/skills/troubleshoot-tcc/SKILL.md").filter { !$0.hasPrefix("#") },
                       [#"ls "\#(bundle)""#, byHand, #"ls "$HOME/bin/CheICalMCP""#])
        for file in ["mcpb/README.md", "plugin/commands/check-tcc.md", "plugin/skills/troubleshoot-tcc/SKILL.md"] {
            for gone in ["head -1", "head -n", "find ", "mdfind", "sqlite3"] {
                let hits = try read(file).components(separatedBy: "\n").filter { $0.hasPrefix(gone) || $0.contains("$(" + gone) || $0.contains("| " + gone) || $0.trimmingCharacters(in: .whitespaces).hasPrefix(gone) }
                XCTAssertEqual(hits, [], "\(file): \(gone)")
            }
        }
        XCTAssertEqual(try section("### Verifying the fix worked", of: "mcpb/README.md"), "After Step 4, call the tool that failed. A calendar tool and a reminder tool each need their own access, so try one of each. The setup window's **Both granted** is a status, not a proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). If a call is still refused, start at Step 2 with the new error.")
        XCTAssertEqual(try section("## Verifying the fix worked", of: "plugin/skills/troubleshoot-tcc/SKILL.md"), "Call the tool that failed again, with the same arguments. A calendar tool and a reminder tool each need their own access, so a calendar call says nothing about reminders. A record in the TCC database and the lines of `--print-tcc-path` are no proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). If the call is still refused, start again at Step 2 with the new error.")
    }

    // spec-example: grant-guidance-single-source / the retry after an access error
    func testTheRetryAfterAnAccessError() throws {
        let rule = try read("plugin/rules/eventkit-error-debugging.md")
        XCTAssertTrue(rule.contains("4. Retry the original tool call once, after the user has changed something that the skill named. `--print-tcc-path` cannot stand in for that call: it reports the context it runs in, which can differ from the failing server's."))
        XCTAssertFalse(rule.contains("fullAccess (granted)"))
        XCTAssertTrue(try section("### launchd / Automation", of: "README.md").hasPrefix("CheICalMCP asks for nothing when its parent process is `launchd` itself, when there is no login session at the screen, or, except in `--setup`, when the variable `CI` is set; a job started through another program inside the login session can get a dialog (see Detection below). Make the grant before the job runs, with `--setup`:"))
    }

    private static let ssh = """
    macOS decides per process whose Calendar and Reminders access applies. What Terminal or Claude Code was given on the Mac does not carry over to an SSH session, and an SSH session can show no permission dialog. From v1.23.0 the start-up decision ([#343](https://github.com/PsychQuant/che-ical-mcp/issues/343)) applies over SSH as anywhere else; whether macOS then accepts CheICalMCP's own access has not been measured ([#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)).

    So there is one thing to try, and no promise that it works: give CheICalMCP its own access at the Mac itself ([section 4 of grant-attribution](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)), then call a tool over SSH. If it is still refused, collect what [section 2](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) lists and report it.

    Earlier versions of this section gave two workarounds that no longer stand (#696). Starting the server locally asks for nothing by itself. Full Disk Access for `sshd` is another permission: nothing in CheICalMCP reads it for Calendar or Reminders, and it opens every file on the Mac to SSH sessions. If you gave it only for this, you can take it back.
    """

    private static let sshZh = """
    行事曆與提醒事項的存取權，macOS 是依行程判斷的。在這台 Mac 上給 Terminal 或 Claude Code 的權限不會延伸到 SSH 連線，而 SSH 連線裡也不會出現授權對話框。v1.23.0 起，啟動時的判斷（[#343](https://github.com/PsychQuant/che-ical-mcp/issues/343)）在 SSH 底下和其他地方相同；macOS 之後會不會接受 CheICalMCP 自己的存取權，還沒有量過（[#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)）。

    所以能試的只有一件事，而且不保證有用：在那台 Mac 前面讓 CheICalMCP 有自己的存取權（[grant-attribution 第 4 節](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access)，英文），再從 SSH 呼叫工具。仍然被拒時，照[第 2 節](plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect)收集資料並回報。

    這一節以前寫的兩個方法已經不成立（#696）。在本機啟動 server，本身不會送出任何存取請求。給 `sshd` 完整磁碟存取權是另一種權限：CheICalMCP 沒有任何地方用它來讀行事曆或提醒事項，而且它讓 SSH 連線讀得到整台 Mac 的檔案。只為了這件事給過的，可以收回。
    """
}
