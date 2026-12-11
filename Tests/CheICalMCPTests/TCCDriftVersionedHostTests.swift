import XCTest
@testable import CheICalMCP

/// Coverage for the host-attribution signal (#175, reworked in #343). When EventKit is not
/// granted and macOS charges the access to a host instead of CheICalMCP, the banner must
/// name that host and what to do about it, instead of letting the user discover it as a
/// silent `access denied` on their first tool call.
///
/// #343: the host is the *responsible process* the kernel reports, not a `versions/` path
/// found on the parent chain. A daemon-launched worker (responsible = Claude Code) and a
/// spare-claimed session (responsible = the app that launched the daemon) have the same
/// chain shape, so the chain-based check named the wrong client.
final class TCCDriftVersionedHostTests: XCTestCase {

    private let runningPath = "/Users/test/bin/CheICalMCP"
    private let versionedHostPath = "\(NSHomeDirectory())/.local/share/claude/versions/2.1.206"
    private let vsCodePath = "/Applications/Visual Studio Code.app/Contents/MacOS/Electron"

    private func resolved(_ path: String, isSelf: Bool = false) -> ResponsibleProcessResult {
        .resolved(ResponsibleProcess(pid: 300, path: path, isSelf: isSelf))
    }

    private func makeDetector(
        responsible: ResponsibleProcessResult,
        eventKitAccessGranted: Bool,
        eventKitRestricted: Bool = false
    ) -> TCCDriftDetector {
        TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: []),
            processes: FakeProcessInventorySource(processes: []),
            runningBinaryPath: runningPath,
            diskBinaryMtime: nil,
            responsibleProcess: FakeResponsibleProcessSource(result: responsible),
            eventKitAccessGranted: eventKitAccessGranted,
            eventKitRestricted: eventKitRestricted
        )
    }

    private func hasHostSignal(_ report: DriftReport) -> Bool {
        report.signals.contains { signal in
            if case .hostAttributedUngranted = signal { return true }
            return false
        }
    }

    // MARK: - Detection

    func testSignal_whenClaudeCodeIsResponsibleAndUngranted() {
        let report = makeDetector(responsible: resolved(versionedHostPath), eventKitAccessGranted: false).detect()
        XCTAssertTrue(report.signals.contains(
            .hostAttributedUngranted(host: .claudeCode(version: "2.1.206"), hostPath: versionedHostPath)))
    }

    func testSignal_whenAnAppIsResponsibleAndUngranted() {
        // The opt-out case: CHE_ICAL_MCP_NO_DISCLAIM under a daemon launched from VS Code.
        let report = makeDetector(responsible: resolved(vsCodePath), eventKitAccessGranted: false).detect()
        XCTAssertTrue(report.signals.contains(
            .hostAttributedUngranted(host: .appBundle(name: "Visual Studio Code"), hostPath: vsCodePath)))
    }

    func testRestrictedHost_getsThePolicySignal_notTheUngrantedOne() {
        // #367: a host a policy restricts keeps its attribution on purpose; the ungranted
        // signal's remedy (restart, --setup, the System Settings switch) cannot change a policy.
        let report = makeDetector(
            responsible: resolved(vsCodePath), eventKitAccessGranted: false, eventKitRestricted: true).detect()
        XCTAssertEqual(report.signals, [.hostRestrictedByPolicy(host: .appBundle(name: "Visual Studio Code"), hostPath: vsCodePath)])
        // Self-attributed and restricted is the access-denied message's case, not a host signal.
        let me = makeDetector(
            responsible: resolved(runningPath, isSelf: true), eventKitAccessGranted: false, eventKitRestricted: true).detect()
        XCTAssertTrue(me.signals.isEmpty)
    }

    func testBanner_restrictedHost_namesThePolicyAndPrintsNoRemedyCommand() {
        let report = DriftReport(
            signals: [.hostRestrictedByPolicy(host: .claudeCode(version: "2.1.206"), hostPath: versionedHostPath)],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.23.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertTrue(banner.contains(versionedHostPath), banner)
        XCTAssertTrue(banner.contains("configuration profile"), banner)
        XCTAssertTrue(banner.contains("#367"), banner)
        XCTAssertFalse(banner.contains("--setup"), banner)
        XCTAssertFalse(banner.contains("Restart the MCP client"), banner)
    }

    func testNoSignal_whenSelfResponsible_evenUnderAClaudeCodeParent() {
        // #343 regression: after the re-exec CheICalMCP is its own responsible process
        // while its parent is still Claude Code. The old check found `versions/` on the
        // chain and blamed the host; the right advice here is the existing --setup line.
        let report = makeDetector(
            responsible: resolved(runningPath, isSelf: true), eventKitAccessGranted: false).detect()
        XCTAssertFalse(hasHostSignal(report))
        XCTAssertFalse(report.skipReasons.contains { $0.contains("TCC attribution") },
                       "a resolved self attribution is a clean miss, not a skip")
    }

    func testNoSignal_whenGranted() {
        let report = makeDetector(responsible: resolved(versionedHostPath), eventKitAccessGranted: true).detect()
        XCTAssertFalse(hasHostSignal(report))
    }

    func testSkipReason_whenResponsibilityUnavailable() {
        let report = makeDetector(
            responsible: .unavailable(reason: "responsibility SPI not found in this macOS"),
            eventKitAccessGranted: false).detect()
        XCTAssertFalse(hasHostSignal(report))
        XCTAssertTrue(report.skipReasons.contains { $0.contains("TCC attribution check skipped") },
                      "lookup failure must degrade visibly, not silently (#122 advisory contract)")
    }

    func testDetector_grantedPath_neverQueriesTheKernel() {
        // Granted users pay nothing for this check — observable, not just structural.
        let spy = SpyResponsibleProcessSource(result: resolved(versionedHostPath))
        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: []),
            processes: FakeProcessInventorySource(processes: []),
            runningBinaryPath: runningPath,
            diskBinaryMtime: nil,
            responsibleProcess: spy,
            eventKitAccessGranted: true
        )
        _ = detector.detect()
        XCTAssertEqual(spy.callCount, 0)
    }

    // MARK: - Banner rendering

    func testBanner_claudeCodeHost_explainsItCannotBePrompted() {
        let report = DriftReport(
            signals: [.hostAttributedUngranted(host: .claudeCode(version: "2.1.206"), hostPath: versionedHostPath)],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertTrue(banner.contains(versionedHostPath))
        XCTAssertTrue(banner.contains("no Calendar or Reminders purpose string"))
        // #671 (#661 item 3): the cause list is gone from the banner; the reference holds the start-up decision.
        XCTAssertFalse(banner.contains("CHE_ICAL_MCP_NO_DISCLAIM"))
        XCTAssertTrue(banner.contains("#343"))
    }

    func testBanner_appHost_namesTheAppsGrant() {
        let report = DriftReport(
            signals: [.hostAttributedUngranted(host: .appBundle(name: "Visual Studio Code"), hostPath: vsCodePath)],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertTrue(banner.contains("[drift]   → macOS checks Visual Studio Code for this process.\n"), banner)
    }

    func testBanner_hostSignal_printsTheSharedRemedyWithSetupOnce() {
        // Verify round 2 row 1: the banner hid `--setup` here ("the dead end") while the
        // access-denied message offered it. Under the status-aware rule `--setup` is the
        // remedy after a restart, so the banner prints the same steps — `--setup` once.
        let report = DriftReport(
            signals: [.hostAttributedUngranted(host: .claudeCode(version: "2.1.206"), hostPath: versionedHostPath)],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        // #671: the shared remedy is one line, the link; the banner and the access-denied answer both end in it.
        XCTAssertEqual(banner.components(separatedBy: "[drift]   → \(GrantGuidance.whatToDoForAServer)\n").count - 1, 1, banner)
        XCTAssertFalse(banner.contains("Restart the MCP client"), banner)
        XCTAssertFalse(banner.contains("Open System Settings"), banner)
        XCTAssertFalse(banner.contains("--setup"), banner)
    }

    func testBanner_hostSignal_quotesAnApostropheOnce() {
        // Verify round 3 row 2: the step was escaped after quoting, so `'\''` became `'\\''`
        // and the pasted command left the quotes.
        let path = "/Users/o'neil/bin/CheICalMCP"
        let report = DriftReport(
            signals: [.hostAttributedUngranted(host: .appBundle(name: "Terminal"), hostPath: "/x")],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: path,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        // #671: the host signal prints no command, so there is no quoting to get wrong; the path is not in its steps.
        XCTAssertFalse(banner.contains("--setup"), banner)
        XCTAssertFalse(banner.components(separatedBy: "\n").contains { $0.hasPrefix("[drift]") && $0.contains("o'neil") }, banner)
    }

    func testBanner_hostSignal_withAControlCharacterPath_printsNoCopyPasteCommand() {
        let hostile = "/tmp/\u{1B}[2J/CheICalMCP"
        let report = DriftReport(
            signals: [.hostAttributedUngranted(host: .appBundle(name: "Terminal"), hostPath: "/x")],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: hostile,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertFalse(banner.unicodeScalars.contains { $0.value == 0x1B })
        XCTAssertFalse(banner.contains("' --setup"), "no runnable command for a path with control characters")
        XCTAssertTrue(banner.contains("[drift]   → \(GrantGuidance.whatToDoForAServer)"), banner)
    }

    func testBanner_keepsSetupLineWithoutAHostSignal() {
        // Self-attributed and ungranted (the #343 default after an upgrade): --setup is the fix.
        let report = DriftReport(signals: [], skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertTrue(banner.contains("--setup"))
    }

    func testBanner_escapesHostileHostPath() {
        let report = DriftReport(
            signals: [.hostAttributedUngranted(
                host: .otherExecutable(path: "/tmp/\u{1B}[2J/x"), hostPath: "/tmp/\u{1B}[2J/x")],
            skipReasons: [])
        let banner = TCCDriftDetector.formatBanner(
            report: report, version: "1.22.0", runningBinaryPath: runningPath,
            pid: 123, bundleID: "com.checheng.CheICalMCP", calendarAccessGranted: false)
        XCTAssertFalse(banner.unicodeScalars.contains { $0.value == 0x1B },
                       "the host path names a file anyone can create — same CWE-117 stderr discipline")
    }
}
