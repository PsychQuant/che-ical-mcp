import EventKit
import CheMCPKit
import Foundation
import MCP

// #743 — the plugin's PreToolUse hook asks whether an event call would write a period of days as a timed event.
// First of all: no EventKit, no permission, no re-exec, and always exit 0.
if CommandLine.arguments.dropFirst().first == MultiDayGuard.option {
    let answer = MultiDayGuard.answer(
        to: (try? FileHandle.standardInput.readToEnd()) ?? Data(),
        dataDirectory: ProcessInfo.processInfo.environment["CLAUDE_PLUGIN_DATA"],
        macZone: .current,
        now: Date())
    if let answer { print(answer) }
    exit(0)
}

// #343 — before any dispatch, re-exec in place as our own responsible process, so macOS
// charges Calendar and Reminders access to CheICalMCP (which carries the purpose strings)
// instead of to the host. Under the Claude Code daemon the host is either the app that
// launched the daemon or Claude Code's own binary, which can never be prompted. The rule
// reads the host context's status and is the same for every host: full Calendar and
// Reminders access keeps the host's grant, as does a policy restriction on either service
// (#367); anything else re-execs (as do `--setup` and an explicit CHE_ICAL_MCP_FORCE_DISCLAIM,
// which yields to a restriction). Both reason sets are closed (SelfDisclaimSkipReason,
// SelfDisclaimReexecReason); any failure is fail-open.
/// #361: what the sentinel says, read before it is removed, which keeps it out of the environments of
/// the subprocesses we spawn (ps, sqlite3).
func takeCarriedReexec() -> CarriedReexec? {
    defer { unsetenv(SelfDisclaim.disclaimedSentinel) }
    return ProcessInfo.processInfo.environment[SelfDisclaim.disclaimedSentinel].map(CarriedReexec.init(sentinel:))
}

let responsibleAtStart = LiveResponsibleProcessSource().responsibleProcess(for: getpid())
var hostReadAtStart: HostAuthorization?   // #361: what the decision read, for the record
var carriedReexec: CarriedReexec?         // #361: set in the re-executed image
let startupDecision = SelfDisclaim.decide(
    arguments: CommandLine.arguments,
    environment: ProcessInfo.processInfo.environment,
    responsible: responsibleAtStart,
    hostAuthorization: {
        // Class methods only: this image is about to be replaced, so no EKEventStore is built
        // here (verify round 3, row 15).
        let read = HostAuthorization(
            calendar: EKEventStore.authorizationStatus(for: .event),
            reminders: EKEventStore.authorizationStatus(for: .reminder))
        hostReadAtStart = read
        return read
    })
switch startupDecision {
case .reexec(let reason):
    // #361: the one line that says why, at every re-exec, and the same facts carried across it.
    let hostKind: ResponsibleHostKind?
    if case .resolved(let process) = responsibleAtStart { hostKind = process.kind } else { hostKind = nil }
    let record = SelfDisclaimRecord(reason: reason, host: hostReadAtStart, kind: hostKind)
    SelfDisclaim.writeStartupLine(record.startLine(hostName: SelfDisclaimRecord.hostName(hostKind)))
    let failure = SelfDisclaim.reexecAsOwnResponsibleProcess(arguments: CommandLine.arguments, record: record)
    let message = "[che-ical-mcp] could not re-exec as its own responsible process "
        + "(\(EventKitErrorSanitizer.escapeForStderr(failure))); continuing under the host's TCC attribution (#343)\n"
    SelfDisclaim.writeStartupLine(message)
case .skip(.alreadyDisclaimed):
    carriedReexec = takeCarriedReexec()
case .skip(.disclaimIneffective):
    // The sentinel is set but another process still owns the attribution: the re-exec did not
    // take effect, or the variable leaked in from an earlier run. Say so instead of skipping
    // silently. The record matters most here: it is what tells those two apart (#361 verify).
    carriedReexec = takeCarriedReexec()
    let message = "[che-ical-mcp] \(SelfDisclaim.disclaimedSentinel) is set but another process is still "
        + "responsible for this one (the re-exec did not take effect, or the variable was inherited); "
        + "continuing under the host's TCC attribution (#343)\n"
    SelfDisclaim.writeStartupLine(message)
case .skip(.responsibilityUnavailable(let reason)):
    let message = "[che-ical-mcp] responsible process unavailable "
        + "(\(EventKitErrorSanitizer.escapeForStderr(reason))); continuing under the host's TCC attribution (#343)\n"
    SelfDisclaim.writeStartupLine(message)
case .skip:
    break
}

// Handle command line arguments
if CommandLine.arguments.contains("--version") || CommandLine.arguments.contains("-v") {
    print(AppVersion.versionString)
    exit(0)
}

if CommandLine.arguments.contains("--help") || CommandLine.arguments.contains("-h") {
    print(AppVersion.helpMessage)
    exit(0)
}

if CommandLine.arguments.contains("--self-update") {
    do {
        try await SelfUpdate.run(KitConfiguration.selfUpdate())
        exit(0)
    } catch {
        // #49 verify Finding 4: SelfUpdateError does NOT conform to
        // TrustedErrorMessage because its detail strings come from
        // URLSession / FileManager localizedDescription (framework-
        // controlled, not author-controlled). Route through
        // escapeForStderr to defend against CWE-117 control-char
        // injection on the stderr path.
        let message = (error as? LocalizedError)?.errorDescription
                      ?? error.localizedDescription
        let safe = EventKitErrorSanitizer.escapeForStderr(message)
        FileHandle.standardError.write(Data("Self-update failed: \(safe)\n".utf8))
        exit(1)
    }
}

if CommandLine.arguments.contains("--print-tcc-path") {
    // #109: TCC diagnostic flag — prints the runtime binary's path + bundle ID +
    // current EventKit authorization status + ready-to-paste `--setup` / sqlite3 commands
    // (no `tccutil reset <bundle id>`: it fails with -10814 for a bare binary, #357).
    // Designed for the .mcpb-installed scenario where users can't easily find the
    // extracted binary path on their own.

    // #360: the kernel's path of this binary, not argv[0] resolved against the cwd.
    let absolute = RunningBinaryPath.current()

    let bundleID = Bundle.main.bundleIdentifier ?? "com.checheng.CheICalMCP"

    let calStatus = EKEventStore.authorizationStatus(for: .event)
    let remStatus = EKEventStore.authorizationStatus(for: .reminder)
    let statusString = TCCStatusFormatter.describe

    // #343: the status below belongs to whichever process macOS charges the access to —
    // print it first, from the kernel, so nobody has to infer it from the parent chain.
    let attribution = ResponsibleProcessFormatter.attributionSection(
        selfPid: ProcessInfo.processInfo.processIdentifier,
        result: LiveResponsibleProcessSource().responsibleProcess(for: getpid()),
        startupDecision: startupDecision,
        reexec: carriedReexec)

    print("""
        CheICalMCP TCC diagnostic info (\(AppVersion.current))

        Binary path:
          \(EventKitManager.binaryPathForDisplay(absolute))

        Bundle identifier:
          \(bundleID)

        \(attribution)

        Current EventKit authorization status:
          Calendar:   \(statusString(calStatus))
          Reminders:  \(statusString(remStatus))

        \(EventKitManager.printTCCPathRepromptSection(
            binaryPath: absolute,
            calendarStatus: calStatus, remindersStatus: remStatus))

        Inspect TCC database directly:
          sqlite3 ~/Library/Application\\ Support/com.apple.TCC/TCC.db \\
            "SELECT service, client, auth_value, datetime(last_modified,'unixepoch','localtime') FROM access WHERE client LIKE '%CheICalMCP%'"
          (auth_value: 0=denied, 1=unknown, 2=granted, 3=limited)

        System Settings panes for these two services:
          System Settings → Privacy & Security → Calendar
          System Settings → Privacy & Security → Reminders

        Additional signing info:
          \(TCCDriftDetector.pathHasControlChars(absolute)
            ? "(binary path has control characters; run codesign -dv on it by hand)"
            : "codesign -dv \(TCCDriftDetector.shellSingleQuote(absolute))")
        """)

    // #169: the EventKit status above is context-dependent (attribution follows the
    // responsible process, not the binary — #168). Show the parent chain so users can
    // see WHICH context this query ran under, plus the warning that stops them from
    // reading a Terminal-context status as a Claude-Desktop verdict. Capture failure
    // degrades to a visible "(parent chain unavailable: …)" line — never silent.
    let chainResult = LiveParentChainSource().captureChain(from: getppid())
    print("")
    print(ParentChainFormatter.executionContextSection(
        selfPid: ProcessInfo.processInfo.processIdentifier,
        selfPath: absolute,
        result: chainResult))
    exit(0)
}

if CommandLine.arguments.contains("--setup") {
    // Non-interactive detection for --setup deliberately uses `includeCI: false` (#143):
    // `--setup` is the human-run manual remediation path — a person in Terminal.app who
    // happens to have CI=1 exported can still see the TCC dialog, so CI must NOT force a
    // skip here (unlike the MCP server gate, which passes includeCI: true). Both call
    // sites now share the pure `NonInteractiveDetection` helper (#149).
    let nonInteractive = NonInteractiveDetection.isNonInteractive(
        env: ProcessInfo.processInfo.environment,
        ppid: getppid(),
        hasGUISession: NonInteractiveDetection.hasGUISession,
        includeCI: false)
    if nonInteractive {
        print("WARNING: --setup appears to be running in a non-interactive session.")
        print("Permission dialogs cannot appear here.\n")
    }

    // #622: each path prints its own opening lines; the interactive one opens the window, which
    // requests nothing until a Grant button is clicked.
    for line in SetupRunner.openingLines(nonInteractive: nonInteractive) { print(line) }
    // One lookup for the run: the target line prints it, and the window is given the same result (#671).
    let setupTarget = LiveResponsibleProcessSource().responsibleProcess(for: getpid())
    print(ResponsibleProcessFormatter.setupTargetLine(setupTarget) + "\n")

    // The interactive requests must run inside a foreground NSApplication so EventKit's TCC
    // dialogs can present. A bare CLI async request has no foreground-app context or running
    // run loop, so on macOS 14+/26 the FIRST request (Calendar) silently returns denied while
    // a later one (Reminders) slips through (#163). SetupRunner mirrors che-apple-mail-mcp's
    // SetupWindow.run() (che-apple-mail-mcp#213). The non-interactive path can't present a dialog anyway, so it
    // reports status headlessly (skip / already-granted) and exits — never entering the loop.
    if nonInteractive {
        let bad = await SetupRunner.requestBoth(nonInteractive: true)   // prints the per-state guidance (#625)
        exit(bad ? 1 : 0)
    } else {
        // Top-level code is @MainActor-isolated (SE-0343), so we can drive
        // NSApplication directly on the main thread.
        // runInteractive() never returns; the app ends when the setup window is closed
        // (requests happen only from the window's Grant buttons, #622).
        // The window's sentence points to the line printed above: write it out before the window opens,
        // also where stdout is a file (the cross-model review of 2026-12-11).
        fflush(stdout)
        SetupRunner.runInteractive(target: SetupGrantTarget(setupTarget))
    }
}

// CLI mode: invoke tools directly without MCP server
if CommandLine.arguments.contains("--cli") {
    let server = try await CheICalMCPServer()
    await CLIRunner.run(executor: server, tools: CheICalMCPServer.defineTools(),
                        usageName: KitConfiguration.usageName, args: CommandLine.arguments,
                        errorFormatter: { KitConfiguration.formatCLIError($0).jsonMessage })
    exit(0)
}

// MCP server mode (default) — emit a startup banner with drift signals first
// (#122). Wrapped in do/catch so a banner failure never blocks the server: every
// drift signal is advisory and the banner is opt-out via CHE_ICAL_MCP_NO_BANNER.
emitStartupBanner()

let server = try await CheICalMCPServer()
await server.run()

/// #122 — drift detector banner. Single-shot at startup, stderr only, non-blocking.
///
/// Skip conditions: env `CHE_ICAL_MCP_NO_BANNER` set. CLI side-channels (`--version` /
/// `--help` / `--setup` / `--print-tcc-path` / `--self-update` / `--cli`) all exit
/// before reaching this function — no need to re-check.
///
/// All call sites below use `try?` to swallow underlying failures (symlink resolution,
/// attribute fetch); the inner detector calls are non-throwing by design (subprocess
/// failures surface as `failureReason` skip-reasons in the banner). No `do/catch` is
/// needed — verify finding F1 (#122) removed the prior dead-catch wrapper.
func emitStartupBanner() {
    let env = ProcessInfo.processInfo.environment
    if let v = env["CHE_ICAL_MCP_NO_BANNER"], !v.isEmpty {
        return
    }

    // The kernel's path (`proc_pidpath`), canonicalized with realpath(3) like #129's argv[0]
    // resolution, so the multi-hop symlink fixes of #121 / #128 still hold; argv[0] is only the
    // fallback, because a bare argv[0] resolves against the current directory (#360).
    let resolvedPath = RunningBinaryPath.current()

    let mtime: Date? = {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: resolvedPath) else {
            return nil
        }
        return attrs[.modificationDate] as? Date
    }()

    // #163: cheap status reads (never trigger a dialog) so the banner can surface the
    // `--setup` command when Calendar isn't granted for this binary. Reuses the same
    // probe the authorization gate uses. Read BEFORE detector construction (#175): both
    // services gate the host-attribution check (#343) — a Reminders-only breakage deserves
    // the explanation too (verify DA-1) — and the kernel lookup only happens on the
    // ungranted path.
    let statusSource = LiveAuthorizationStatusSource()
    // Statuses → banner inputs in one tested pure function (#368).
    let inputs = TCCDriftDetector.BannerStatusInputs(
        calendar: statusSource.authorizationStatus(for: .event),
        reminders: statusSource.authorizationStatus(for: .reminder))

    let detector = TCCDriftDetector(
        tcc: LiveTCCDatabaseSource(),
        processes: LiveProcessInventorySource(),
        runningBinaryPath: resolvedPath,
        diskBinaryMtime: mtime,
        eventKitAccessGranted: inputs.eventKitAccessGranted,
        eventKitRestricted: inputs.eventKitRestricted
    )
    let report = detector.detect()
    let bundleID = Bundle.main.bundleIdentifier ?? "com.checheng.CheICalMCP"
    let banner = TCCDriftDetector.formatBanner(
        report: report,
        version: AppVersion.current,
        runningBinaryPath: resolvedPath,
        pid: ProcessInfo.processInfo.processIdentifier,
        bundleID: bundleID,
        calendarAccessGranted: inputs.calendarAccessGranted,
        calendarRestricted: inputs.calendarRestricted,
        remindersStatus: inputs.remindersStatus
    )
    FileHandle.standardError.write(Data(banner.utf8))
}
