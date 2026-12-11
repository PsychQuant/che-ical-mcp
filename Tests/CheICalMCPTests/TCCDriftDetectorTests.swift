import EventKit
import XCTest
@testable import CheICalMCP

/// Pure unit tests for `TCCDriftDetector`. Per the test-naming convention in CLAUDE.md
/// this file is `*Tests.swift` (pure unit, no handler wiring, no subprocess spawn).
///
/// The 9 scenarios cover the 2-signal × happy/skip matrix plus banner-format invariants.
final class TCCDriftDetectorTests: XCTestCase {

    // The path the running binary is "at" for these tests. Tests configure TCC entries
    // and processes relative to this.
    private let runningPath = "/Users/test/bin/CheICalMCP"
    private let bundleID = "com.checheng.CheICalMCP"

    // Disk binary mtime: "Monday May 11 22:36 2026" — slightly later than the stale
    // process fixtures so a process started before this date is considered stale.
    private let diskMtime = TCCDriftFixtures.lstartDate("Mon May 11 22:36:00 2026")

    // MARK: - Signal detection

    func testNoDriftWhenTCCEntryMatchesAndNoStaleProcesses() {
        let tcc = FakeTCCDatabaseSource(entries: [
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: runningPath),
            TCCDriftFixtures.entry(service: "kTCCServiceReminders", client: runningPath)
        ])
        let processes = FakeProcessInventorySource(processes: [])

        let detector = TCCDriftDetector(
            tcc: tcc,
            processes: processes,
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertTrue(report.signals.isEmpty)
        XCTAssertTrue(report.skipReasons.isEmpty)
    }

    func testTCCPathMismatchSignalEmittedPerService() {
        let mcpbPath = "/Users/test/Library/Application Support/Claude/.../CheICalMCP"
        let tcc = FakeTCCDatabaseSource(entries: [
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: mcpbPath),
            TCCDriftFixtures.entry(service: "kTCCServiceReminders", client: mcpbPath)
        ])
        let processes = FakeProcessInventorySource(processes: [])

        let detector = TCCDriftDetector(
            tcc: tcc,
            processes: processes,
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        // Two signals — one per service.
        XCTAssertEqual(report.signals.count, 2)
        let services = report.signals.compactMap { signal -> String? in
            if case .tccPathMismatch(let service, _, _) = signal { return service }
            return nil
        }
        XCTAssertEqual(Set(services), Set(["kTCCServiceCalendar", "kTCCServiceReminders"]))
    }

    func testNoMismatchSignalWhenRuntimePathAlsoHasEntry() {
        // TCC.db has both the mcpb path AND the runtime path: drift detector should
        // recognize the runtime path is granted and stay silent.
        let mcpbPath = "/Users/test/Library/Application Support/Claude/.../CheICalMCP"
        let tcc = FakeTCCDatabaseSource(entries: [
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: mcpbPath),
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: runningPath)
        ])
        let processes = FakeProcessInventorySource(processes: [])

        let detector = TCCDriftDetector(
            tcc: tcc,
            processes: processes,
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertTrue(report.signals.isEmpty, "runtime path also granted → no mismatch")
    }

    func testStaleProcessesDetectedWhenStartedBeforeDiskMtime() {
        let processes = FakeProcessInventorySource(processes: [
            TCCDriftFixtures.process(
                pid: 99001,
                startedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026")
            ),
            TCCDriftFixtures.process(
                pid: 99002,
                startedAt: TCCDriftFixtures.lstartDate("Thu May 7 07:33:21 2026")
            )
        ])

        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(client: runningPath)
            ]),
            processes: processes,
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertEqual(report.signals.count, 1)
        if case .staleProcesses(let count, _, let samplePIDs) = report.signals.first {
            XCTAssertEqual(count, 2)
            XCTAssertEqual(Set(samplePIDs), Set([99001, 99002]))
        } else {
            XCTFail("expected .staleProcesses signal")
        }
    }

    func testProcessStartedAfterDiskMtimeIsNotStale() {
        let processes = FakeProcessInventorySource(processes: [
            TCCDriftFixtures.process(
                pid: 99003,
                startedAt: TCCDriftFixtures.lstartDate("Mon May 11 22:36:52 2026") // 52s after disk mtime
            )
        ])

        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(client: runningPath)
            ]),
            processes: processes,
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        XCTAssertTrue(detector.detect().signals.isEmpty)
    }

    func testStalePIDListLimitedToConfiguredCount() {
        // 7 stale processes; limit is default 5 → samplePIDs should have 5 items, count
        // should report the full 7.
        let staleProcesses: [RunningProcess] = (90000..<90007).map { pid in
            TCCDriftFixtures.process(
                pid: Int32(pid),
                startedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026")
            )
        }

        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(client: runningPath)
            ]),
            processes: FakeProcessInventorySource(processes: staleProcesses),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()
        guard case .staleProcesses(let count, _, let samplePIDs) = report.signals.first else {
            return XCTFail("expected .staleProcesses signal")
        }

        XCTAssertEqual(count, 7)
        XCTAssertEqual(samplePIDs.count, 5)
    }

    func testBothSignalsTogether() {
        let mcpbPath = "/Users/test/Library/Application Support/Claude/.../CheICalMCP"
        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: mcpbPath)
            ]),
            processes: FakeProcessInventorySource(processes: [
                TCCDriftFixtures.process(
                    pid: 99010,
                    startedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026")
                )
            ]),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        XCTAssertEqual(detector.detect().signals.count, 2)
    }

    // MARK: - Skip reasons

    func testTCCFailureProducesSkipReason() {
        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(failureReason: "sqlite3 not at /usr/bin/sqlite3"),
            processes: FakeProcessInventorySource(processes: []),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertTrue(report.signals.isEmpty)
        XCTAssertEqual(report.skipReasons.count, 1)
        XCTAssertTrue(
            report.skipReasons[0].contains("TCC check skipped"),
            "skip reason should be labeled TCC: \(report.skipReasons)"
        )
    }

    func testProcessFailureProducesSkipReason() {
        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(client: runningPath)
            ]),
            processes: FakeProcessInventorySource(failureReason: "ps exit 1: I/O error"),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertTrue(report.signals.isEmpty)
        XCTAssertEqual(report.skipReasons.count, 1)
        XCTAssertTrue(
            report.skipReasons[0].contains("process check skipped"),
            "skip reason should be labeled process: \(report.skipReasons)"
        )
    }

    func testMissingDiskMtimeSkipsProcessCheck() {
        // Without disk mtime there's no cutoff for "stale", so we shouldn't emit a
        // stale-process signal regardless of process state.
        let detector = TCCDriftDetector(
            tcc: FakeTCCDatabaseSource(entries: [
                TCCDriftFixtures.entry(client: runningPath)
            ]),
            processes: FakeProcessInventorySource(processes: [
                TCCDriftFixtures.process(
                    pid: 99020,
                    startedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026")
                )
            ]),
            runningBinaryPath: runningPath,
            diskBinaryMtime: nil
        )

        let report = detector.detect()

        XCTAssertTrue(report.signals.isEmpty)
        XCTAssertEqual(report.skipReasons.count, 1)
        XCTAssertTrue(report.skipReasons[0].contains("disk binary mtime unavailable"))
    }

    // MARK: - Banner format

    func testFormatBannerOKCase() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []),
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        XCTAssertTrue(banner.contains("che-ical-mcp 1.10.0"))
        XCTAssertTrue(banner.contains("TCC OK, no stale processes"))
        XCTAssertTrue(banner.contains("PID 12345"))
        XCTAssertTrue(banner.contains(runningPath))
        // OK case is at most 2 lines (banner header + binary path). One trailing newline.
        let nonEmpty = banner.split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertLessThanOrEqual(nonEmpty.count, 2)
    }

    // #163 — banner surfaces the `--setup` remediation when Calendar is not granted.

    func testFormatBannerSurfacesSetupHintWhenCalendarNotGranted() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []),
            version: "1.12.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID,
            calendarAccessGranted: false
        )

        XCTAssertTrue(banner.contains("Calendar access not granted"),
            "banner must flag missing Calendar access")
        XCTAssertTrue(banner.contains("--setup"),
            "banner must surface the --setup remediation command")
        XCTAssertTrue(banner.contains(runningPath),
            "banner --setup hint must reference the resolved running binary path")
    }

    // #368 — a `restricted` Calendar status is a policy; `--setup` cannot change it.

    func testFormatBannerRestrictedCalendar_namesThePolicyAndOffersNoSetup() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []),
            version: "1.12.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID,
            calendarAccessGranted: false,
            calendarRestricted: true
        )

        XCTAssertTrue(banner.contains("Calendar access is restricted by a policy"), banner)
        XCTAssertTrue(banner.contains("configuration profile or Screen Time"), banner)
        XCTAssertTrue(banner.contains("allow Calendar access for the process macOS checks"), banner)
        // Round-3 LOW 13: the banner does not know the attribution (it may be unavailable), so it
        // does not claim CheICalMCP is the process macOS checks.
        XCTAssertFalse(banner.contains("access for CheICalMCP"), banner)
        XCTAssertFalse(banner.contains("' --setup"), "no runnable --setup command for a policy: \(banner)")
        XCTAssertFalse(banner.contains("Calendar access not granted — grant via"), banner)
    }

    /// Verify DA (#368), round 2 (P4): with Calendar restricted, the Reminders line follows the
    /// Reminders status. `--setup` is offered only for `notDetermined` (it prompts only from
    /// that status); `denied` → the switch; `writeOnly` → Options… → full access; `restricted`
    /// and `fullAccess` → no Reminders line.
    private func restrictedCalendarBanner(reminders: EKAuthorizationStatus,
                                          signals: [DriftSignal] = []) -> String {
        TCCDriftDetector.formatBanner(
            report: DriftReport(signals: signals, skipReasons: []), version: "1.12.0",
            runningBinaryPath: runningPath, pid: 12345, bundleID: bundleID,
            calendarAccessGranted: false, calendarRestricted: true, remindersStatus: reminders)
    }

    func testRestrictedCalendar_notDeterminedReminders_offersSetup() {
        let b = restrictedCalendarBanner(reminders: .notDetermined)
        XCTAssertTrue(b.contains("Calendar access is restricted by a policy"), b)
        // #671: the line says the status and this binary's own command, and the next line links to the reference.
        XCTAssertTrue(b.contains("[banner] Reminders access not granted — status notDetermined; this binary's --setup command: '\(runningPath)' --setup\n[banner] For Reminders: \(GrantGuidance.whatToDoInSetup)\n"), b)
        XCTAssertFalse(b.contains("grant via"), b)
    }

    func testRestrictedCalendar_deniedReminders_offersTheSwitchNotSetup() {
        let b = restrictedCalendarBanner(reminders: .denied)
        // #671: no switch is named; the line says a `--setup` run does not ask again, then the link.
        XCTAssertTrue(b.contains("[banner] Reminders access denied\n[banner] For Reminders: \(GrantGuidance.whatToDoInSetup)\n"), b)
        XCTAssertFalse(b.contains("does not ask again"), "the status may be a host's, and a --setup run may read another: \(b)")
        XCTAssertFalse(b.contains("switch that entry"), b)
        XCTAssertFalse(b.contains("Don't Allow"), "a denied status is not proof the switch is off (#154): \(b)")
        XCTAssertFalse(b.contains("for CheICalMCP"), "the status may be a host's (round 3): \(b)")
        XCTAssertFalse(b.contains("' --setup"), b)
    }

    func testRestrictedCalendar_writeOnlyReminders_offersOptionsFullAccess() {
        let b = restrictedCalendarBanner(reminders: .writeOnly)
        XCTAssertTrue(b.contains("[banner] Reminders access is write-only\n[banner] For Reminders: \(GrantGuidance.whatToDoInSetup)\n"), b)
        XCTAssertFalse(b.contains("Options…"), "#671: no control is named: \(b)")
        XCTAssertFalse(b.contains("' --setup"), b)
    }

    func testRestrictedCalendar_restrictedOrGrantedReminders_printsNoRemindersLine() {
        for status in [EKAuthorizationStatus.restricted, .fullAccess] {
            XCTAssertFalse(restrictedCalendarBanner(reminders: status).contains("[banner] Reminders"))
        }
    }

    func testRestrictedCalendar_hostSignal_stillHidesTheRemindersLine() {
        let b = restrictedCalendarBanner(
            reminders: .notDetermined,
            signals: [.hostRestrictedByPolicy(host: .claudeCode(version: "2.1.206"), hostPath: "/x/claude")])
        XCTAssertFalse(b.contains("[banner] Reminders"), b)
        XCTAssertFalse(b.contains("' --setup"), b)
    }

    /// The `main.swift` wiring, extracted (round 2): statuses → the banner's inputs.
    func testBannerStatusInputs_mapStatusesToTheBannerFlags() {
        let restricted = TCCDriftDetector.BannerStatusInputs(calendar: .restricted, reminders: .denied)
        XCTAssertFalse(restricted.calendarAccessGranted)
        XCTAssertTrue(restricted.calendarRestricted)
        XCTAssertEqual(restricted.remindersStatus, .denied)
        XCTAssertFalse(restricted.eventKitAccessGranted)
        XCTAssertTrue(restricted.eventKitRestricted)
        let granted = TCCDriftDetector.BannerStatusInputs(calendar: .fullAccess, reminders: .fullAccess)
        XCTAssertTrue(granted.calendarAccessGranted)
        XCTAssertFalse(granted.calendarRestricted)
        XCTAssertTrue(granted.eventKitAccessGranted)
        XCTAssertFalse(granted.eventKitRestricted)
        let half = TCCDriftDetector.BannerStatusInputs(calendar: .fullAccess, reminders: .restricted)
        XCTAssertFalse(half.eventKitAccessGranted)
        XCTAssertTrue(half.eventKitRestricted)
        XCTAssertFalse(half.calendarRestricted)
    }

    func testFormatBannerNotRestricted_keepsTheSetupLine() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []),
            version: "1.12.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID,
            calendarAccessGranted: false,
            calendarRestricted: false
        )

        XCTAssertTrue(banner.contains("[banner] Calendar access not granted — this binary's --setup command: '\(runningPath)' --setup\n[banner] \(GrantGuidance.whatToDoForAServer)\n"), banner)
        XCTAssertFalse(banner.contains("restricted by a policy"), banner)
    }

    func testFormatBannerRestrictedWithHostSignal_printsNoSecondRestrictedLine() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(
                signals: [.hostRestrictedByPolicy(host: .claudeCode(version: "2.1.206"), hostPath: "/x/claude")],
                skipReasons: []),
            version: "1.12.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID,
            calendarAccessGranted: false,
            calendarRestricted: true
        )

        XCTAssertFalse(banner.contains("[banner] Calendar access is restricted by a policy"),
            "the host signal already explains the restriction: \(banner)")
        XCTAssertFalse(banner.contains("' --setup"), banner)
    }

    /// Round 5: the restricted-Calendar lines make no `--print-tcc-path` claim — run from
    /// Terminal it reports Terminal's context, not the server's — and print no command, so no
    /// hardcoded `CheICalMCP --print-tcc-path` either (the `.mcpb` binary is not on PATH).
    func testRestrictedCalendar_linesMakeNoPrintTCCPathClaim() {
        let mcpb = "/Users/test/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP"
        for path in [mcpb, "/path/with\u{07}bel/CheICalMCP"] {
            for reminders in [EKAuthorizationStatus.denied, .writeOnly] {
                let b = TCCDriftDetector.formatBanner(
                    report: DriftReport(signals: [], skipReasons: []), version: "1.12.0",
                    runningBinaryPath: path, pid: 1, bundleID: bundleID,
                    calendarAccessGranted: false, calendarRestricted: true, remindersStatus: reminders)
                let restrictedLines = b.components(separatedBy: "\n").filter {
                    $0.hasPrefix("[banner] Calendar access is restricted") || $0.hasPrefix("[banner] Reminders")
                }
                XCTAssertEqual(restrictedLines.count, 2, b)
                for line in restrictedLines {
                    XCTAssertFalse(line.contains("--print-tcc-path"), line)
                    XCTAssertFalse(line.contains("shows which"), line)
                }
                XCTAssertFalse(b.unicodeScalars.contains { $0.value == 0x07 }, b)
            }
        }
    }

    /// Round-3 LOW 20: the control-char variant of the Reminders line prints no runnable command.
    func testRestrictedCalendar_notDeterminedReminders_controlCharPath_printsNoCommand() {
        let path = "/path/with\u{07}bel/CheICalMCP"
        let b = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []), version: "1.12.0",
            runningBinaryPath: path, pid: 12345, bundleID: bundleID,
            calendarAccessGranted: false, calendarRestricted: true, remindersStatus: .notDetermined)
        let line = b.components(separatedBy: "\n").first { $0.hasPrefix("[banner] Reminders") } ?? ""
        XCTAssertTrue(line.contains("its path has control chars, so no command is printed"), b)
        XCTAssertFalse(line.contains("' --setup"), b)
        XCTAssertFalse(b.unicodeScalars.contains { $0.value == 0x07 }, "escaped: \(b)")
    }

    /// #357: no banner signal prints a reset, for either kind of path.
    func testFormatBanner_noSignalPrintsAReset() {
        let signals: [DriftSignal] = [
            .tccPathMismatch(service: "kTCCServiceCalendar", runningBinaryPath: runningPath, recordedClient: "/o/CheICalMCP"),
            .tccPathMismatch(service: "kTCCServiceReminders", runningBinaryPath: runningPath, recordedClient: "/o/CheICalMCP"),
            .csreqMismatch(service: "kTCCServiceCalendar", hasEntitlement: false),
            .csreqMismatch(service: "kTCCServiceReminders", hasEntitlement: true),
        ]
        for path in [runningPath, "/path/with\n[banner] FAKE/CheICalMCP"] {
            let banner = TCCDriftDetector.formatBanner(
                report: DriftReport(signals: signals, skipReasons: []), version: "1.0.0",
                runningBinaryPath: path, pid: 1, bundleID: bundleID)
            TCCRemedyAssertions.assertNoReset(banner)
        }
    }

    /// #357: the control-char variant of the path-mismatch line gives this binary's --setup
    /// only, and no runnable command.
    func testFormatBanner_pathMismatchWithControlCharPath_givesOnlyThisBinarysSetup() {
        let path = "/path/with\u{07}bel/CheICalMCP"
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [.tccPathMismatch(service: "kTCCServiceCalendar",
                                                           runningBinaryPath: path, recordedClient: "/o/CheICalMCP")],
                                skipReasons: []),
            version: "1.0.0", runningBinaryPath: path, pid: 1, bundleID: bundleID)
        // #671: this binary is named without a runnable command (its path has a control character), then the
        // link to the section that says what to read in a `--setup` run.
        XCTAssertTrue(banner.contains("[drift]   TCC entry:   /o/CheICalMCP\n[drift]   → this binary: "), banner)
        XCTAssertTrue(banner.contains("(its path has control chars, so no command is printed)\n[drift]   → \(GrantGuidance.whatToDoInSetup)\n"), banner)
        XCTAssertFalse(banner.contains("tccutil"), banner)
        XCTAssertFalse(banner.contains("' --setup"), banner)
    }

    func testFormatBannerNoSetupHintWhenCalendarGranted() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: []),
            version: "1.12.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID,
            calendarAccessGranted: true
        )

        XCTAssertFalse(banner.contains("Calendar access not granted"),
            "granted Calendar access must NOT emit the --setup remediation line")
    }

    func testFormatBannerIncludesActionableCommands() {
        let report = DriftReport(
            signals: [
                .tccPathMismatch(
                    service: "kTCCServiceCalendar",
                    runningBinaryPath: runningPath,
                    recordedClient: "/other/path/CheICalMCP"
                ),
                .staleProcesses(
                    count: 3,
                    oldestStartedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026"),
                    samplePIDs: [99100, 99101, 99102]
                )
            ],
            skipReasons: []
        )

        let banner = TCCDriftDetector.formatBanner(
            report: report,
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        // Per-signal lines + their actionable hints.
        XCTAssertTrue(banner.contains("TCC.db Calendar entry path mismatch"))
        // #357: the bundle-id reset is gone; a path mismatch gives this binary's --setup only
        // (the recorded row belongs to another install).
        // #671: this binary's own command (a command, not a claim about whose grant is checked), then the link
        // to the section that says what to read in that run before using its window.
        XCTAssertTrue(banner.contains("[drift]   → this binary's --setup command: '\(runningPath)' --setup\n[drift]   → \(GrantGuidance.whatToDoInSetup)\n"), banner)
        XCTAssertFalse(banner.contains("tccutil"), banner)
        XCTAssertTrue(banner.contains("3 stale CheICalMCP processes running"))
        XCTAssertTrue(banner.contains("pkill -f"))
        // Drift status surfaces signal count.
        XCTAssertTrue(banner.contains("drift detected (2 signals)"))
    }

    func testFormatBannerSurfacesSkipReasons() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(signals: [], skipReasons: ["TCC check skipped: db locked"]),
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        XCTAssertTrue(banner.contains("TCC check skipped: db locked"))
    }

    // MARK: - Verify-round-2 regression tests (B1/B2/B3)

    /// B2 fix: Calendar grants the mcpb path but Reminders grants the runtime path.
    /// Pre-fix code would suppress Calendar mismatch because *any* service matched the
    /// runtime path (global `runtimeHasMatch`). Post-fix the check is per-service, so
    /// Calendar mismatch must still surface.
    func testCalendarMismatchEmittedEvenWhenRemindersMatches() {
        let mcpbPath = "/Users/test/Library/Application Support/Claude/.../CheICalMCP"
        let tcc = FakeTCCDatabaseSource(entries: [
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: mcpbPath),
            TCCDriftFixtures.entry(service: "kTCCServiceReminders", client: runningPath)
        ])

        let detector = TCCDriftDetector(
            tcc: tcc,
            processes: FakeProcessInventorySource(),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        let report = detector.detect()

        XCTAssertEqual(report.signals.count, 1, "Calendar mismatch must surface even when Reminders matches")
        if case .tccPathMismatch(let service, _, let recorded) = report.signals.first {
            XCTAssertEqual(service, "kTCCServiceCalendar")
            XCTAssertEqual(recorded, mcpbPath)
        } else {
            XCTFail("expected Calendar tccPathMismatch signal")
        }
    }

    /// B2 fix: bundle-ID-only entries (no `/` prefix) carry path-independent grants
    /// and cannot produce a path mismatch — they are filtered out before per-service
    /// comparison. Ensure they don't accidentally produce a signal AND don't satisfy
    /// the runtime-match condition for path-style entries either.
    func testBundleIDOnlyEntriesProduceNoMismatch() {
        let tcc = FakeTCCDatabaseSource(entries: [
            TCCDriftFixtures.entry(service: "kTCCServiceCalendar", client: "com.checheng.CheICalMCP"),
            TCCDriftFixtures.entry(service: "kTCCServiceReminders", client: "com.checheng.CheICalMCP")
        ])

        let detector = TCCDriftDetector(
            tcc: tcc,
            processes: FakeProcessInventorySource(),
            runningBinaryPath: runningPath,
            diskBinaryMtime: diskMtime
        )

        XCTAssertTrue(detector.detect().signals.isEmpty, "bundle-ID-only entries should not produce path-mismatch signals")
    }

    /// B1 fix: every interpolated value must pass through `escapeForStderr`. Inject
    /// a `\r[banner] FORGED` substring into a `skipReason` and assert the literal
    /// newline / CR doesn't reach the output (gets escaped to `\\r`).
    func testFormatBannerEscapesControlCharsInSkipReasons() {
        let banner = TCCDriftDetector.formatBanner(
            report: DriftReport(
                signals: [],
                skipReasons: ["TCC check skipped: \r[banner] FORGED"]
            ),
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        // Literal `\r` must NOT appear within a banner-emitted line (would forge
        // a fake banner line on the operator's terminal).
        XCTAssertFalse(
            banner.contains("\r[banner] FORGED"),
            "raw \\r should be escaped to prevent log forging"
        )
        // Escaped form `\r` (literal backslash + 'r') should appear in its place.
        XCTAssertTrue(banner.contains("\\r"), "expected escaped \\r in sanitized output")
    }

    /// B1 fix: `recordedClient` is read from TCC.db which is user-writable with FDA.
    /// Inject `\n[banner] FAKE` into a recorded TCC entry and assert the newline
    /// doesn't slip through.
    func testFormatBannerEscapesControlCharsInRecordedClient() {
        let injected = "/path/with/newline\n[banner] FAKE"
        let report = DriftReport(
            signals: [
                .tccPathMismatch(
                    service: "kTCCServiceCalendar",
                    runningBinaryPath: runningPath,
                    recordedClient: injected
                )
            ],
            skipReasons: []
        )

        let banner = TCCDriftDetector.formatBanner(
            report: report,
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        // The injected newline must not split into a second `[banner] FAKE` line.
        let bannerLines = banner.split(separator: "\n").map(String.init)
        XCTAssertFalse(
            bannerLines.contains { $0 == "[banner] FAKE" },
            "raw \\n in recordedClient should not produce a forged banner line"
        )
        XCTAssertTrue(banner.contains("\\n"), "expected escaped \\n in sanitized output")
    }

    /// B3 fix: actionable command lines must use shell-safe single-quote escaping
    /// for paths that could contain shell-special characters.
    func testShellSingleQuoteEscapesEmbeddedQuotes() {
        XCTAssertEqual(TCCDriftDetector.shellSingleQuote("/usr/bin/foo"), "'/usr/bin/foo'")
        XCTAssertEqual(
            TCCDriftDetector.shellSingleQuote("/Users/O'Hara/CheICalMCP"),
            "'/Users/O'\\''Hara/CheICalMCP'"
        )
        // Paths with $ / ` / \\ / " are all safe inside single quotes — only ' needs escape
        XCTAssertEqual(
            TCCDriftDetector.shellSingleQuote("/path/with\"double$quote/CheICalMCP"),
            "'/path/with\"double$quote/CheICalMCP'"
        )
    }

    /// B3 fix: when TCC.db service column has an unknown value, no copy-pasteable
    /// `tccutil reset` command should be emitted (would either fail with bad service
    /// name, or worse, become a social-engineering vector if `service` is poisoned).
    /// Instead the banner emits a manual-remediation hint.
    func testFormatBannerSuppressesActionableCommandForUnknownService() {
        let report = DriftReport(
            signals: [
                .tccPathMismatch(
                    service: "kTCCServiceContacts",  // not in whitelist
                    runningBinaryPath: runningPath,
                    recordedClient: "/some/other/path"
                )
            ],
            skipReasons: []
        )

        let banner = TCCDriftDetector.formatBanner(
            report: report,
            version: "1.10.0",
            runningBinaryPath: runningPath,
            pid: 12345,
            bundleID: bundleID
        )

        // Restated after #357 (no reset is ever printed): no runnable command for an unknown
        // service, and no pane named after it.
        XCTAssertFalse(banner.contains("' --setup"), banner)
        XCTAssertFalse(banner.contains("Privacy & Security → kTCCService"), banner)
        XCTAssertTrue(
            banner.contains("unrecognized TCC service"),
            "must emit manual-remediation hint instead"
        )
    }

    /// Round-2 R1: shellSingleQuote alone preserves shell semantics but does not
    /// escape control chars in the stderr stream. A path containing a literal `\n`
    /// would inject a real newline inside the single quotes, splitting the banner
    /// line on stderr (forged-banner vector survives the B3 single-quote fix).
    ///
    /// Fix: detect control chars via `pathHasControlChars` BEFORE passing to
    /// `shellSingleQuote`. When control chars are present, emit a safe-display hint
    /// (path is already escaped via `safePath` interpolation) and suppress the
    /// copy-pasteable command. This avoids the double-escape problem (escaping the
    /// shellSingleQuote output would convert `\` in the `'\''` splice to `\\`,
    /// breaking the shell command for paths with apostrophes — Codex round-2 catch).
    func testFormatBannerSuppressesCopyPasteCommandForPathWithControlChars() {
        let pathWithNewline = "/path/with/newline\n[banner] FAKE"
        let report = DriftReport(
            signals: [
                .tccPathMismatch(
                    service: "kTCCServiceCalendar",
                    runningBinaryPath: pathWithNewline,
                    recordedClient: "/other/path"
                ),
                .staleProcesses(
                    count: 1,
                    oldestStartedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026"),
                    samplePIDs: [99200]
                )
            ],
            skipReasons: []
        )

        let banner = TCCDriftDetector.formatBanner(
            report: report,
            version: "1.10.0",
            runningBinaryPath: pathWithNewline,
            pid: 12345,
            bundleID: bundleID
        )

        // 1. No forged banner line should appear (the `\n[banner] FAKE` would otherwise
        //    split into a real banner-prefix line on stderr).
        let bannerLines = banner.split(separator: "\n").map(String.init)
        XCTAssertFalse(
            bannerLines.contains { $0 == "[banner] FAKE" },
            "control char in runtime path must not split banner line. Got: \(banner)"
        )
        // 2. Newline should be escaped (`\n`) when surfacing the path safely.
        XCTAssertTrue(banner.contains("\\n"), "expected escaped \\n in safe-display hint")
        // 3. No copy-paste command — the `'/path/...'` shell-quoted form is suppressed.
        XCTAssertFalse(
            banner.contains("' --setup"),
            "should not emit a copy-paste --setup command for path with control chars"
        )
        XCTAssertFalse(
            banner.contains("pkill -f '/path"),
            "should not emit copy-paste pkill command for path with control chars"
        )
        // 4. Manual-remediation hint should appear.
        XCTAssertTrue(
            banner.contains("manual remediation"),
            "expected manual-remediation hint when path has control chars"
        )
    }

    /// `pathHasControlChars` correctness — quick unit tests for the guard helper.
    func testPathHasControlCharsDetectsCommonInjections() {
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/usr/bin/CheICalMCP"))
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/Users/test/O'Hara/CheICalMCP"))
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/Volumes/External Drive/CheICalMCP"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\n[banner]"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\rcarriage"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\u{1B}escape"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\u{7F}DEL"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\tab"))
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars(""))
        // #152 — C1 control band (0x80-0x9F) must be detected, matching
        // escapeForStderr's #150 definition. The 8-bit CSI (0x9B) is the
        // load-bearing case (alternate form of ESC [).
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\u{80}C1start"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\u{9B}CSI"))
        XCTAssertTrue(TCCDriftDetector.pathHasControlChars("/path/with\u{9F}C1end"))
        // Boundary: NBSP (0xA0, first printable above C1) must NOT trip the gate.
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/path/with\u{A0}nbsp"))
        // Printable Unicode (accents / CJK) above C1 must pass.
        XCTAssertFalse(TCCDriftDetector.pathHasControlChars("/Users/José/中文/CheICalMCP"))
    }

    /// B3 fix: paths with shell-special characters in the runtime path land in the
    /// banner's actionable command via `shellSingleQuote`, not raw double-quote
    /// concatenation. Verify the banner emits the quoted form.
    func testFormatBannerUsesSingleQuotesForActionableCommand() {
        let pathWithQuote = "/Users/test/O'Hara/CheICalMCP"
        let report = DriftReport(
            signals: [
                .tccPathMismatch(
                    service: "kTCCServiceCalendar",
                    runningBinaryPath: pathWithQuote,
                    recordedClient: "/other/path"
                ),
                .staleProcesses(
                    count: 1,
                    oldestStartedAt: TCCDriftFixtures.lstartDate("Wed May 6 15:32:14 2026"),
                    samplePIDs: [99100]
                )
            ],
            skipReasons: []
        )

        let banner = TCCDriftDetector.formatBanner(
            report: report,
            version: "1.10.0",
            runningBinaryPath: pathWithQuote,
            pid: 12345,
            bundleID: bundleID
        )

        // Round-2 R1 redesign: copy-paste commands are emitted in their POSIX
        // single-quote form ONLY when the path has no control chars. The path here
        // (`/Users/test/O'Hara/CheICalMCP`) is control-char-free so the command IS
        // emitted, in the raw POSIX `'…'\''…'` form (no double-escape because
        // there are no stderr-injection risks to defend against for this path).
        let expectedQuoted = "'/Users/test/O'\\''Hara/CheICalMCP'"
        XCTAssertTrue(
            banner.contains(expectedQuoted),
            "--setup actionable command must use POSIX single-quote escaping for paths with apostrophes. Got: \(banner)"
        )
        XCTAssertTrue(
            banner.contains("pkill -f " + expectedQuoted),
            "pkill actionable command must use POSIX single-quote escaping. Got: \(banner)"
        )
    }
}
