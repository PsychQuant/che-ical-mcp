import EventKit
import XCTest

@testable import CheICalMCP

/// Pure-unit tests for `EventKitManager.accessDeniedMessage(...)` — the injectable
/// formatter behind `EventKitError.accessDenied`'s `errorDescription` (#158).
///
/// #671: every branch says what this call read, in one order (the status, the process its lookup named,
/// the session, this server's own `--setup` command) and links to the grant-attribution reference for what
/// to do. It names no click and no switch, and makes no claim about whose grant is checked beyond the
/// lookup's own result. The tests keep the names they had while the answer carried steps (#154, #158, #343,
/// #357, #367, #368, #649); each now holds what its branch says and that its old step is gone.
final class AccessDeniedMessageTests: XCTestCase {

    private let hint = "\"/buried/path/CheICalMCP\" --setup"
    private let whatToDo = "What to do: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#3-reading-the-servers-stderr"

    private func message(
        _ type: String = "Calendar", ssh: Bool = false, nonInteractive: Bool = false, mcpb: Bool = false,
        denied: Bool = false, attribution: ResponsibleHostKind? = nil, restricted: Bool = false
    ) -> String {
        EventKitManager.accessDeniedMessage(
            type: type, isSSH: ssh, isNonInteractive: nonInteractive, isMCPB: mcpb, deniedByStatus: denied,
            setupHint: hint, attribution: attribution, restrictedByPolicy: restricted)
    }

    private static let attributions: [ResponsibleHostKind?] = [
        nil, .selfBinary, .claudeCode(version: "2.1.309"), .appBundle(name: "Visual Studio Code"),
        .appBundle(name: "Evil\u{202E}App"), .otherExecutable(path: "/sbin/launchd"), .unknown]

    /// Every combination of the inputs, with the inputs.
    private func everyAnswer() -> [(text: String, attribution: ResponsibleHostKind?, restricted: Bool)] {
        var out: [(String, ResponsibleHostKind?, Bool)] = []
        for type in ["Calendar", "Reminders"] {
            for ssh in [false, true] { for nonInteractive in [false, true] {
                for mcpb in [false, true] { for denied in [false, true] { for restricted in [false, true] {
                    for attribution in Self.attributions {
                        out.append((message(type, ssh: ssh, nonInteractive: nonInteractive, mcpb: mcpb, denied: denied,
                                            attribution: attribution, restricted: restricted), attribution, restricted))
                    }
                } } }
            } }
        }
        return out
    }

    // MARK: - #671: one shape for every branch

    /// The reading rule (#671 item 3): every answer has exactly one line that starts with
    /// `GrantGuidance.checkedPrefix`, and what follows it names the process the lookup read, or says it is
    /// not named or not known. No other line of the answer says "macOS checks".
    func testEveryAnswerNamesTheCheckedProcessOnOneLine() {
        for (text, attribution, _) in everyAnswer() {
            let lines = text.components(separatedBy: "\n")
            let named = lines.filter { $0.hasPrefix(GrantGuidance.checkedPrefix) }
            XCTAssertEqual(named, [GrantGuidance.checkedLine(attribution)], text)
            XCTAssertEqual(lines.filter { $0.contains("macOS checks") }.count, 1, text)
            XCTAssertEqual(lines.last, whatToDo, text)
        }
        XCTAssertEqual(GrantGuidance.checkedLine(.selfBinary), "Process macOS checks, by this call's lookup: CheICalMCP.")
        XCTAssertEqual(GrantGuidance.checkedLine(.claudeCode(version: "2.1.309")), "Process macOS checks, by this call's lookup: Claude Code 2.1.309.")
        XCTAssertEqual(GrantGuidance.checkedLine(.claudeCode(version: nil)), "Process macOS checks, by this call's lookup: Claude Code.")
        XCTAssertEqual(GrantGuidance.checkedLine(.appBundle(name: "Terminal")), "Process macOS checks, by this call's lookup: Terminal.")
        XCTAssertEqual(GrantGuidance.checkedLine(.otherExecutable(path: "/sbin/launchd")),
                       "Process macOS checks, by this call's lookup: another process, which this answer does not name.")
        XCTAssertEqual(GrantGuidance.checkedLine(.unknown),
                       "Process macOS checks, by this call's lookup: another process, which this answer does not name.")
        XCTAssertEqual(GrantGuidance.checkedLine(nil), "Process macOS checks, by this call's lookup: not known (the lookup failed).")
    }

    /// No answer tells the reader to click, switch, enable, allow, run or restart anything.
    func testNoAnswerGivesAStepToTake() {
        let steps = ["Click", "click", "Switch ", "switch CheICalMCP", "toggle", "Enable", "enable ", "Allow the", "Restart",
                     "Run ", "run its setup", "Open System Settings", "1. ", "2. ", "grant Full Disk Access", "manually add"]
        for (text, _, _) in everyAnswer() {
            for step in steps { XCTAssertFalse(text.contains(step), "\(step) in:\n\(text)") }
        }
    }

    // MARK: - #154 dead-end signature (deniedByStatus + .mcpb)

    func testMCPBDeniedByStatus_doesNotLeadWithSetup() {
        let msg = message(mcpb: true, denied: true)
        XCTAssertTrue(msg.hasPrefix("Calendar access denied. The status this server read is `denied`: macOS shows no prompt for it, and a `--setup` run does not ask again from that status."), msg)
    }

    func testMCPBDeniedByStatus_namesRealBlockerAndSignature() {
        let msg = message(mcpb: true, denied: true)
        XCTAssertTrue(msg.contains("This server is the Claude Desktop `.mcpb` install."), msg)
        XCTAssertTrue(msg.contains("A `denied` status here can be the #154 case: a TCC record made for an older build that this binary no longer satisfies (anthropics/claude-code#63032)."), msg)
    }

    func testMCPBDeniedByStatus_pointsAtWorkingAlternatives() {
        let msg = message(mcpb: true, denied: true)
        XCTAssertTrue(msg.contains("Not dependent on this access: the Claude Code plugin install (`claude plugin install che-ical-mcp@psychquant-claude-plugins`), or `.ics` import for one-off data."), msg)
        // The System Settings switch it offered is gone (#671).
        XCTAssertFalse(msg.contains("System Settings → Privacy & Security"), msg)
    }

    func testMCPBDeniedByStatus_settingsPaneTracksType() {
        // The answer names no pane any more; the entity is in its first words.
        XCTAssertTrue(message("Reminders", mcpb: true, denied: true).hasPrefix("Reminders access denied."))
        XCTAssertFalse(message("Reminders", mcpb: true, denied: true).contains("Privacy & Security"))
    }

    // MARK: - #357: no access-denied text carries a reset

    func testNoAccessDeniedBranchCarriesAReset() {
        for (text, _, _) in everyAnswer() { XCTAssertFalse(text.contains("tccutil"), text) }
    }

    func testUnknownAuthStateMessage_givesTheSwitchRemedy() {
        // #671: it gives no switch and no `--setup` step; it says an update is the fix and links to the reference.
        let msg = EventKitError.unknownAuthState(type: "Calendar", statusValue: 99).errorDescription ?? ""
        XCTAssertTrue(msg.contains("raw value: 99"), msg)
        XCTAssertTrue(msg.contains("Updating CheICalMCP to a release that recognizes the new state is the fix."), msg)
        XCTAssertTrue(msg.hasSuffix(whatToDo), msg)
        XCTAssertFalse(msg.contains("switch"), msg)
        XCTAssertFalse(msg.contains("--setup"), msg)
        XCTAssertFalse(msg.contains("tccutil"), msg)
    }

    func testNonInteractiveBranch_saysAnUnlistedEntryIsAddedBySetup() {
        // #649: it said that running `--setup` triggers the dialog and that "step 1 adds" CheICalMCP to the
        // pane. Neither is said now: a request follows a Grant click, and what lists an app was not measured.
        let msg = message("Reminders", nonInteractive: true)
        XCTAssertFalse(msg.contains("manually add"), msg)
        XCTAssertFalse(msg.contains("step 1 adds it"), msg)
        XCTAssertFalse(msg.contains("to trigger the TCC permission dialog"), msg)
    }

    // MARK: - First-run .mcpb (notDetermined path)

    func testMCPBFirstRun_stillLeadsWithSetup() {
        // It no longer leads with a step. It says the install, gives this server's own command, and links.
        let msg = message(mcpb: true)
        XCTAssertEqual(msg, """
            Calendar access denied.
            Process macOS checks, by this call's lookup: not known (the lookup failed).
            This server is the Claude Desktop `.mcpb` install.
            This server's --setup command: \(hint)
            \(whatToDo)
            """)
        XCTAssertFalse(msg.contains("#154"), msg)
    }

    // MARK: - The session lines

    func testSSHBranch_unchanged() {
        // #671 changed it: the SSH workarounds (run locally first, Full Disk Access for sshd) are gone.
        let msg = message(ssh: true)
        XCTAssertTrue(msg.contains("\nThis server runs in an SSH session.\n"), msg)
        XCTAssertFalse(msg.contains("Full Disk Access"), msg)
        XCTAssertFalse(msg.contains("LOCALLY"), msg)
    }

    func testSSHNonInteractiveBranch_unchanged() {
        let msg = message(ssh: true, nonInteractive: true)
        XCTAssertTrue(msg.contains("\nThis server runs in an SSH session.\nThis server runs in a non-interactive session (launchd, a CI runner, or no GUI login session), where macOS cannot show a permission prompt.\n"), msg)
        XCTAssertFalse(msg.contains("sshd"), msg)
    }

    func testNonInteractiveBranch_usesInjectedHint() {
        let msg = message(nonInteractive: true)
        XCTAssertTrue(msg.contains("\nThis server's --setup command: \(hint)\n"), msg)
    }

    func testGenericBranch_unchanged() {
        XCTAssertEqual(message(attribution: .selfBinary), """
            Calendar access denied.
            Process macOS checks, by this call's lookup: CheICalMCP.
            This server's --setup command: \(hint)
            \(whatToDo)
            """)
    }

    // MARK: - #343: the answer names the process macOS checks

    private func generic(_ attribution: ResponsibleHostKind?) -> String {
        message(attribution: attribution)
    }

    func testGenericBranch_withoutAttribution_doesNotBlameTerminal() {
        let msg = generic(nil)
        XCTAssertFalse(msg.contains("Terminal"), msg)
        XCTAssertTrue(msg.contains("not known (the lookup failed)"), msg)
    }

    func testSelfAttribution_leadsWithItsOwnGrantAndSetup() {
        let msg = generic(.selfBinary)
        XCTAssertTrue(msg.contains("lookup: CheICalMCP.\n"), msg)
        XCTAssertTrue(msg.contains(hint), msg)
    }

    func testClaudeCodeAttribution_explainsItCannotBePrompted_andGivesTheSharedRemedy() {
        // The answer names Claude Code and gives the link; the cause list and the three steps are gone
        // (#661 item 3, #671). `advice(for:)` still says it has no purpose string, where the banner prints it.
        let msg = generic(.claudeCode(version: "2.1.309"))
        XCTAssertTrue(msg.contains("lookup: Claude Code 2.1.309.\n"), msg)
        XCTAssertTrue(msg.hasSuffix(whatToDo), msg)
        for gone in ["CHE_ICAL_MCP_NO_DISCLAIM", "CHE_ICAL_MCP_DISCLAIMED", "Restart the MCP client", "re-exec"] {
            XCTAssertFalse(msg.contains(gone), gone)
        }
    }

    func testAppAttribution_namesTheApp() {
        let msg = generic(.appBundle(name: "Visual Studio Code"))
        XCTAssertTrue(msg.contains("lookup: Visual Studio Code.\n"), msg)
        XCTAssertFalse(msg.contains("enable Visual Studio Code"), msg)
    }

    func testOtherExecutableAttribution_givesTheSharedRemedy() {
        let msg = generic(.otherExecutable(path: "/sbin/launchd"))
        XCTAssertTrue(msg.contains("lookup: another process, which this answer does not name.\n"), msg)
        XCTAssertFalse(msg.contains("/sbin/launchd"), msg)
        XCTAssertTrue(msg.hasSuffix(whatToDo), msg)
    }

    func testAppNameOutsideTheSafeSet_isNotEchoedIntoTheResponse() {
        for name in ["Evil\u{202E}App", "A\nB", "x`y", "<script>", String(repeating: "a", count: 65)] {
            let msg = generic(.appBundle(name: name))
            XCTAssertFalse(msg.contains(name), msg)
            XCTAssertTrue(msg.contains("lookup: an app this answer does not name.\n"), msg)
        }
    }

    func testAppNameLength_isCountedInScalars() {
        // 64 scalars pass, 65 do not; a combining mark counts.
        XCTAssertTrue(generic(.appBundle(name: String(repeating: "a", count: 64))).contains(String(repeating: "a", count: 64)))
        let combining = String(repeating: "e\u{301}", count: 33)   // 66 scalars, 33 characters
        XCTAssertFalse(generic(.appBundle(name: combining)).contains(combining))
    }

    // MARK: - #367 / #368: a policy restriction

    func testRestrictedByPolicy_namesThePolicyAndOffersNoPromptOrSwitch() {
        let msg = message(denied: true, attribution: .selfBinary, restricted: true)
        XCTAssertEqual(msg, """
            Calendar access is restricted on this Mac (TCC status `restricted`): a configuration profile (MDM) or a Screen Time restriction controls it, so no prompt will appear and no switch in System Settings changes it. Only whoever manages this Mac can allow it.
            Process macOS checks, by this call's lookup: CheICalMCP.
            \(whatToDo)
            """)
        XCTAssertFalse(msg.contains("--setup"), msg)
    }

    func testRestrictedByPolicy_asksForAccessForTheProcessMacOSChecks() {
        // The process is on its own line, as in every answer, for each kind of host.
        for (attribution, named) in [
            (ResponsibleHostKind.selfBinary, "CheICalMCP"), (.claudeCode(version: "2.1.309"), "Claude Code 2.1.309"),
            (.appBundle(name: "Terminal"), "Terminal"), (.otherExecutable(path: "/x"), "another process, which this answer does not name"),
        ] {
            let msg = message(denied: true, attribution: attribution, restricted: true)
            XCTAssertTrue(msg.contains("\nProcess macOS checks, by this call's lookup: \(named).\n"), msg)
        }
        XCTAssertTrue(message(denied: true, attribution: nil, restricted: true).contains("not known (the lookup failed)"))
        // A restriction takes precedence over the SSH and `.mcpb` wording of the first line.
        XCTAssertTrue(message(ssh: true, mcpb: true, denied: true, restricted: true).hasPrefix("Calendar access is restricted on this Mac"))
    }

    func testSelfAttributionAlreadyDenied_doesNotPromiseAPrompt() {
        let msg = message(denied: true, attribution: .selfBinary)
        XCTAssertTrue(msg.contains("macOS shows no prompt for it"), msg)
        XCTAssertFalse(msg.contains("Allow the macOS prompt"), msg)
        XCTAssertFalse(msg.contains("#154"), msg)   // the #154 sentence is the `.mcpb` install's
    }

    func testAttribution_doesNotOverrideTheSSHBranch() {
        let msg = message(ssh: true, attribution: .claudeCode(version: "2.1.309"))
        XCTAssertTrue(msg.contains("This server runs in an SSH session."), msg)
        XCTAssertTrue(msg.contains("lookup: Claude Code 2.1.309."), msg)
    }

    func testSSHPrecedesDeniedByStatus() {
        // Both are said now: the status first, then the session.
        let msg = message(ssh: true, mcpb: true, denied: true)
        let status = try! XCTUnwrap(msg.range(of: "The status this server read is `denied`"))
        let session = try! XCTUnwrap(msg.range(of: "This server runs in an SSH session."))
        XCTAssertLessThan(status.lowerBound, session.lowerBound)
    }
}
