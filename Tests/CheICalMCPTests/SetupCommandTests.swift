import EventKit
import XCTest

@testable import CheICalMCP

final class SetupCommandTests: XCTestCase {

    // MARK: - --print-tcc-path's Binary path line (#343 verify round 3b, row 11)

    func testBinaryPathForDisplay_cleanPath_isPrintedAsIs_soItNamesTheSameFileAsTheSetupCommand() {
        // Escaping a clean path doubled its backslashes, so the Binary path line and the
        // single-quoted --setup line beneath it named different files.
        let path = "/Users/u/odd\\dir/CheICalMCP"
        XCTAssertEqual(EventKitManager.binaryPathForDisplay(path), path)
        XCTAssertEqual(EventKitManager.setupCommandHint(binaryPath: path), "'\(path)' --setup")
    }

    func testBinaryPathForDisplay_controlCharacters_areEscapedAndSaidSo() {
        let shown = EventKitManager.binaryPathForDisplay("/tmp/\u{1B}[2J/CheICalMCP")
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars(shown), shown)
        XCTAssertTrue(shown.contains("control characters"), shown)
    }

    // MARK: - Setup Access Decision (#143)

    /// The `--setup` path must check `authorizationStatus` BEFORE calling the
    /// blocking `requestFullAccess`. In a non-interactive session a `.notDetermined`
    /// status would hang forever on a TCC dialog that can never appear, so the
    /// decision must be `.skipWouldBlock` there — while an already-granted
    /// (`.fullAccess`) status must still report success WITHOUT skipping (the
    /// already-granted re-run case the diagnosis flagged).
    func testSetupDecision_notDetermined_nonInteractive_skipsToAvoidBlock() {
        XCTAssertEqual(
            setupAccessDecision(status: .notDetermined, isNonInteractive: true),
            .skipWouldBlock,
            ".notDetermined + non-interactive must skip requestFullAccess (would hang, #143)")
    }

    func testSetupDecision_notDetermined_interactive_requestsAccess() {
        XCTAssertEqual(
            setupAccessDecision(status: .notDetermined, isNonInteractive: false),
            .requestAccess,
            ".notDetermined + interactive must request access (TCC dialog can appear)")
    }

    func testSetupDecision_fullAccess_alreadyGranted_regardlessOfInteractivity() {
        // The already-granted re-run case: must NOT be lumped into the skip path.
        XCTAssertEqual(setupAccessDecision(status: .fullAccess, isNonInteractive: true), .alreadyGranted)
        XCTAssertEqual(setupAccessDecision(status: .fullAccess, isNonInteractive: false), .alreadyGranted)
    }

    func testSetupDecision_deniedAndRestricted_reportDenied() {
        XCTAssertEqual(setupAccessDecision(status: .denied, isNonInteractive: true), .denied)
        XCTAssertEqual(setupAccessDecision(status: .restricted, isNonInteractive: false), .denied)
    }

    func testSetupDecision_writeOnly_isPartial() {
        XCTAssertEqual(setupAccessDecision(status: .writeOnly, isNonInteractive: false), .writeOnly)
    }

    // MARK: - Help Message

    func testHelpMessageIncludesSetupFlag() {
        let help = AppVersion.helpMessage
        XCTAssertTrue(help.contains("--setup"), "Help message should document the --setup flag")
    }

    // MARK: - Error Messages

    func testAccessDeniedLaunchdMessage() {
        let error = EventKitError.accessDenied(type: "Calendar", isSSH: false, isNonInteractive: true)
        let message = error.errorDescription ?? ""
        XCTAssertTrue(message.contains("non-interactive"), "Error should mention non-interactive session")
        XCTAssertTrue(message.contains("--setup"), "Error should mention --setup workaround")
    }

    func testAccessDeniedSSHOnlyMessage() {
        let error = EventKitError.accessDenied(type: "Calendar", isSSH: true, isNonInteractive: false)
        let message = error.errorDescription ?? ""
        XCTAssertTrue(message.contains("SSH"), "SSH error should mention SSH")
        XCTAssertFalse(message.contains("--setup"), "SSH-only error should not mention --setup")
    }

    func testAccessDeniedSSHAndLaunchdMessage() {
        // When both SSH and non-interactive are true, message should cover both
        let error = EventKitError.accessDenied(type: "Calendar", isSSH: true, isNonInteractive: true)
        let message = error.errorDescription ?? ""
        XCTAssertTrue(message.contains("SSH"), "Combined error should mention SSH")
        XCTAssertTrue(message.contains("non-interactive"), "Combined error should mention non-interactive")
        XCTAssertTrue(message.contains("--setup"), "Combined error should mention --setup")
        XCTAssertTrue(message.contains("sshd"), "Combined error should mention sshd workaround")
        // #144 regression guard (Codex finding): the combined SSH + non-interactive
        // branch must NOT use launchd-only remediation wording — it fires for any
        // non-interactive context (CI runner / no TTY), not just launchd. The
        // generalized copy names the non-interactive job explicitly.
        XCTAssertTrue(
            message.contains("non-interactive job"),
            "Combined error remediation must be generalized (not launchd-specific) — see #144")
    }

    func testAccessDeniedNormalMessage() {
        let error = EventKitError.accessDenied(type: "Calendar", isSSH: false, isNonInteractive: false)
        let message = error.errorDescription ?? ""
        XCTAssertTrue(message.contains("System Settings"), "Normal error should mention System Settings")
        XCTAssertFalse(message.contains("non-interactive"), "Normal error should not mention non-interactive")
        XCTAssertFalse(message.contains("SSH"), "Normal error should not mention SSH")
    }

    // MARK: - #163 — binary-specific `--setup` remediation hint

    /// The pure hint formatter single-quotes the injected path and appends `--setup`.
    func testSetupCommandHint_formatsQuotedPathWithFlag() {
        let hint = EventKitManager.setupCommandHint(binaryPath: "/Users/x/bin/CheICalMCP")
        XCTAssertEqual(hint, "'/Users/x/bin/CheICalMCP' --setup")
    }

    /// Round 2 row 9: inside double quotes the shell still expands `$(…)` and backticks, so a
    /// pasted hint could run part of its own path. Single quotes expand nothing.
    func testSetupCommandHint_singleQuotesShellMetacharacters() {
        XCTAssertEqual(
            EventKitManager.setupCommandHint(binaryPath: "/Users/x/$(touch p)/`id`/CheICalMCP"),
            "'/Users/x/$(touch p)/`id`/CheICalMCP' --setup")
        XCTAssertEqual(
            EventKitManager.setupCommandHint(binaryPath: "/Users/o'neil/bin/CheICalMCP"),
            "'/Users/o'\\''neil/bin/CheICalMCP' --setup")
    }

    /// Verify round 3 row 10: escaping before quoting doubled every backslash, so the quoted
    /// path named a different file. Inside single quotes a backslash is literal.
    func testSetupCommandHint_keepsABackslashAsIs() {
        XCTAssertEqual(
            EventKitManager.setupCommandHint(binaryPath: "/Users/x/a\\b/CheICalMCP"),
            "'/Users/x/a\\b/CheICalMCP' --setup")
    }

    /// A path with control characters gets no runnable command, only a visible description.
    func testSetupCommandHint_printsNoCommandForAControlCharacterPath() {
        let hint = EventKitManager.setupCommandHint(binaryPath: "/bin/ev\u{07}il")
        XCTAssertFalse(hint.contains("' --setup"), hint)
        XCTAssertTrue(hint.contains("control characters"), hint)
    }

    /// Control chars in the path must be escaped (the hint can land in a terminal / response).
    func testSetupCommandHint_escapesControlChars() {
        let hint = EventKitManager.setupCommandHint(binaryPath: "/bin/ev\u{07}il")
        XCTAssertFalse(hint.contains("\u{07}"), "BEL must be escaped, not passed raw")
        XCTAssertTrue(hint.contains("--setup"))
    }

    /// The resolved hint reads the running binary's path from the kernel (`RunningBinaryPath`,
    /// #360; the xctest runner here) and still ends in `--setup`.
    func testResolvedSetupCommandHint_containsSetupFlag() {
        let hint = EventKitManager.resolvedSetupCommandHint()
        XCTAssertTrue(hint.contains("--setup"), "resolved hint must contain the --setup flag")
        XCTAssertTrue(hint.hasPrefix("'"), "resolved hint must quote the binary path")
    }

    /// The generic (no-context) denial message now includes the resolved `--setup` command,
    /// in addition to the System Settings instructions.
    func testAccessDeniedNormalMessage_includesResolvedSetupCommand() {
        let error = EventKitError.accessDenied(type: "Calendar", isSSH: false, isNonInteractive: false)
        let message = error.errorDescription ?? ""
        XCTAssertTrue(message.contains("--setup"),
            "generic denial must surface the --setup remediation command (#163)")
        XCTAssertTrue(message.contains(EventKitManager.resolvedSetupCommandHint()),
            "generic denial must embed the resolved binary-specific setup hint")
    }

    // MARK: - #163 — SetupRunner.evaluateEntity (injectable branch logic)

    func testEvaluateEntity_fullAccess_isAlreadyGranted() async {
        let outcome = await SetupRunner.evaluateEntity(status: .fullAccess, nonInteractive: false) {
            XCTFail("request must NOT be called when already granted"); return false
        }
        XCTAssertEqual(outcome, .alreadyGranted)
        XCTAssertFalse(outcome.isBad)
    }

    func testEvaluateEntity_notDetermined_interactive_requestGranted() async {
        let outcome = await SetupRunner.evaluateEntity(status: .notDetermined, nonInteractive: false) { true }
        XCTAssertEqual(outcome, .granted)
        XCTAssertFalse(outcome.isBad)
    }

    func testEvaluateEntity_notDetermined_interactive_requestDenied() async {
        let outcome = await SetupRunner.evaluateEntity(status: .notDetermined, nonInteractive: false) { false }
        XCTAssertEqual(outcome, .denied)
        XCTAssertTrue(outcome.isBad)
    }

    /// #625: the non-interactive path requests nothing, whatever the status, so `requestBoth`'s request
    /// closures are never called on its one call site (`nonInteractive: true`).
    func testEvaluateEntity_nonInteractive_neverRequests_forAnyStatus() async {
        let statuses: [EKAuthorizationStatus] = [.notDetermined, .restricted, .denied, .fullAccess, .writeOnly]
        for status in statuses {
            var requested = false
            _ = await SetupRunner.evaluateEntity(status: status, nonInteractive: true) {
                requested = true; return true
            }
            XCTAssertFalse(requested, "status \(status.rawValue): the non-interactive path requested")
        }
    }

    /// #625: `isBad`'s doc no longer says the caller prints manual-grant guidance (`requestBoth` prints it).
    func testIsBadDocDescribesTheCurrentGuidance() throws {
        let runner = try SourcePins.source("SetupRunner.swift")
        XCTAssertFalse(runner.contains("prints manual-grant guidance"))
        XCTAssertEqual(runner.components(separatedBy: "the caller exits non-zero, and `requestBoth` prints what to do").count - 1, 1)
    }

    /// #625: the skipped line no longer says to grant "manually (see below)": below is the per-state guidance.
    func testSkippedLineSaysNothingWasRequested() {
        let line = SetupEntityOutcome.skippedWouldBlock.message(label: "Calendar")
        XCTAssertFalse(line.contains("Grant manually"))
        XCTAssertTrue(line.hasSuffix("Nothing was requested; see below."), line)
    }

    /// #625: the guidance after the status lines says what to do for each entity's own state, refers to the app
    /// on the target line above instead of naming CheICalMCP, and is empty when nothing is wrong.
    func testGuidanceLines_perState() {
        XCTAssertEqual(SetupRunner.guidanceLines([("Calendar", .alreadyGranted), ("Reminders", .granted)]), [])
        let lines = SetupRunner.guidanceLines([("Calendar", .skippedWouldBlock), ("Reminders", .denied)])
        XCTAssertEqual(lines.first, "")
        XCTAssertEqual(lines.dropFirst().first, SetupRunner.guidanceHeader)
        let text = lines.joined(separator: "\n")
        XCTAssertFalse(text.contains("enable CheICalMCP"))
        XCTAssertFalse(text.contains("grant them manually"))
        XCTAssertEqual(lines.count, 4, "a blank line, the header and one line per entity not granted")
        // The header claims no owner for the grant: the run's own lines above can name no app (#625 round 3).
        XCTAssertEqual(SetupRunner.guidanceHeader, "What to do:")
    }

    /// It speaks of this run's detection only: an agent in a GUI session is detected as interactive.
    func testGuidanceLine_skipped_saysRunSetupInTheDesktopSessionAndClickGrant() {
        XCTAssertEqual(SetupRunner.guidanceLine(label: "Calendar", outcome: .skippedWouldBlock),
                       "  Calendar: nothing was requested. This run was detected as non-interactive, so no dialog can appear here. Run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac, and click Grant Calendar access in the window that opens.")
        XCTAssertFalse(SetupRunner.guidanceLine(label: "Calendar", outcome: .skippedWouldBlock)!.contains("from an agent"))
    }

    /// `.denied` also stands for a policy restriction: the line gives each its own branch, and names the app by
    /// this run's target line (which may say `unknown`), not CheICalMCP.
    func testGuidanceLine_denied_branchesDeniedAndRestricted() {
        XCTAssertEqual(SetupRunner.guidanceLine(label: "Reminders", outcome: .denied),
                       "  Reminders: denied or restricted. If it is denied, switch it on in System Settings → Privacy & Security → Reminders for the app named on this run's `Authorization target:` or `WARNING: macOS will record this grant for` line (`Authorization target: unknown` means it could not be found); if a policy restricts it, it cannot be changed there.")
    }

    func testGuidanceLine_writeOnly_saysUpgradeToFullAccess() {
        XCTAssertEqual(SetupRunner.guidanceLine(label: "Calendar", outcome: .writeOnly),
                       "  Calendar: write-only. In System Settings → Privacy & Security → Calendar, upgrade it to full access for the app named on this run's `Authorization target:` or `WARNING: macOS will record this grant for` line (`Authorization target: unknown` means it could not be found); an entry that is already on is not enough.")
    }

    func testGuidanceLine_error_saysRunSetupInTheDesktopSession() {
        XCTAssertEqual(SetupRunner.guidanceLine(label: "Calendar", outcome: .error("x")),
                       "  Calendar: the request failed. Run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac.")
    }

    func testGuidanceLine_grantedOutcomesHaveNone() {
        XCTAssertNil(SetupRunner.guidanceLine(label: "Calendar", outcome: .granted))
        XCTAssertNil(SetupRunner.guidanceLine(label: "Calendar", outcome: .alreadyGranted))
    }

    func testEvaluateEntity_notDetermined_nonInteractive_skipsWouldBlock() async {
        let outcome = await SetupRunner.evaluateEntity(status: .notDetermined, nonInteractive: true) {
            XCTFail("request must NOT be called in non-interactive skip path"); return false
        }
        XCTAssertEqual(outcome, .skippedWouldBlock)
        XCTAssertTrue(outcome.isBad)
    }

    func testEvaluateEntity_denied_reportsDenied() async {
        let outcome = await SetupRunner.evaluateEntity(status: .denied, nonInteractive: false) {
            XCTFail("request must NOT be called when already denied"); return false
        }
        XCTAssertEqual(outcome, .denied)
        XCTAssertTrue(outcome.isBad)
    }

    func testEvaluateEntity_writeOnly_isPartial() async {
        let outcome = await SetupRunner.evaluateEntity(status: .writeOnly, nonInteractive: false) {
            XCTFail("request must NOT be called for write-only"); return false
        }
        XCTAssertEqual(outcome, .writeOnly)
        XCTAssertTrue(outcome.isBad)
    }

    func testEvaluateEntity_requestThrows_errorIsSanitized() async {
        struct ControlCharError: LocalizedError {
            var errorDescription: String? { "bad\u{07}desc" }
        }
        let outcome = await SetupRunner.evaluateEntity(status: .notDetermined, nonInteractive: false) {
            throw ControlCharError()
        }
        guard case .error(let safe) = outcome else {
            return XCTFail("throwing request must map to .error, got \(outcome)")
        }
        XCTAssertFalse(safe.contains("\u{07}"), "framework error text must be control-char sanitized")
        XCTAssertTrue(safe.contains("bad") && safe.contains("desc"), "sanitized text keeps printable content")
        XCTAssertTrue(outcome.isBad)
    }

    /// `message(label:)` formats the per-entity status line the setup output prints.
    func testSetupEntityOutcome_messageFormatting() {
        XCTAssertEqual(SetupEntityOutcome.granted.message(label: "Calendar"), "Calendar access: ✓ granted")
        XCTAssertEqual(SetupEntityOutcome.alreadyGranted.message(label: "Reminders"), "Reminders access: ✓ already granted")
        XCTAssertTrue(SetupEntityOutcome.skippedWouldBlock.message(label: "Calendar").contains("⤼ skipped"))
        XCTAssertTrue(SetupEntityOutcome.writeOnly.message(label: "Calendar").contains("write-only"))
    }
}
