import EventKit
import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// Runs `--setup`: the interactive path shows the setup window inside a foreground
/// `NSApplication` so EventKit's TCC dialogs can actually present; the non-interactive path
/// reports each entity's status headlessly.
///
/// **Why an NSApplication.** `requestFullAccessToEvents()` presents a system
/// modal that requires the requesting process to be a foreground app (regular
/// activation policy) with a running main run loop to pump the dialog. A bare
/// CLI async call (`await store.requestFullAccessToEvents()`) has neither, so on
/// macOS 14+/26 the *first* request silently returns `false` without ever
/// showing a dialog while a later request sometimes slips through — the
/// Calendar-denied / Reminders-granted asymmetry users hit (#163). che-apple-mail-mcp
/// solved the analogous Full Disk Access onboarding the same way
/// (`SetupWindow.run()` → `NSApplication.run()`, che-apple-mail-mcp#213); we mirror it here,
/// and since #164 with a SwiftUI window too, whose Grant buttons call EventKit's request API
/// directly (FDA has none).
/// Outcome of evaluating one EventKit entity during `--setup`. A pure value so the
/// branch logic is unit-testable without an `EKEventStore` or stdout capture (#163).
enum SetupEntityOutcome: Equatable {
    case alreadyGranted
    case granted
    case denied
    case skippedWouldBlock
    case writeOnly
    /// Framework error during the request; payload is already stderr-sanitized.
    case error(String)

    /// Whether this outcome means setup did not fully succeed: the caller exits non-zero, and `requestBoth` prints what to do (#625).
    var isBad: Bool {
        switch self {
        case .alreadyGranted, .granted:
            return false
        case .denied, .skippedWouldBlock, .writeOnly, .error:
            return true
        }
    }

    /// The status line printed for this entity (e.g. `label == "Calendar"`).
    func message(label: String) -> String {
        switch self {
        case .alreadyGranted:
            return "\(label) access: ✓ already granted"
        case .granted:
            return "\(label) access: ✓ granted"
        case .denied:
            return "\(label) access: ✗ denied"
        case .skippedWouldBlock:
            return "\(label) access: ⤼ skipped — non-interactive session; requestFullAccess would block on a TCC dialog that can't appear here (#143). Nothing was requested; see below."
        case .writeOnly:
            return "\(label) access: ◐ write-only (partial — upgrade to full access in System Settings)"
        case .error(let safeMessage):
            return "\(label) access: ✗ error — \(safeMessage)"
        }
    }
}

enum SetupRunner {
    /// Map one entity's authorization `status` (and, when the decision is
    /// `.requestAccess`, the injected `request` result) into a `SetupEntityOutcome`.
    /// The `request` closure is injected so tests can drive every branch
    /// (granted / denied / throwing) without an `EKEventStore` or a real TCC round-trip.
    /// Framework error text is escaped at the boundary (#146): control chars in
    /// `localizedDescription` must not pass raw to a terminal.
    static func evaluateEntity(
        status: EKAuthorizationStatus,
        nonInteractive: Bool,
        request: () async throws -> Bool
    ) async -> SetupEntityOutcome {
        switch setupAccessDecision(status: status, isNonInteractive: nonInteractive) {
        case .alreadyGranted:
            return .alreadyGranted
        case .requestAccess:
            do {
                return try await request() ? .granted : .denied
            } catch {
                return .error(EventKitErrorSanitizer.escapeForStderr(error.localizedDescription))
            }
        case .skipWouldBlock:
            return .skippedWouldBlock
        case .denied:
            return .denied
        case .writeOnly:
            return .writeOnly
        }
    }

    /// Report Calendar then Reminders status for the non-interactive path, through the pure
    /// `setupAccessDecision` switch via ``evaluateEntity(status:nonInteractive:request:)``.
    /// Only the non-interactive path calls it (#621), with `nonInteractive: true`, for which
    /// `setupAccessDecision` never returns `.requestAccess` (#143):
    /// so the request closures below are never called there, and the run requests nothing (#625).
    /// After both status lines it prints ``guidanceLines(_:)`` for the entities not granted (#625).
    /// Returns `true` if any entity was denied / skipped / write-only / errored
    /// (caller exits non-zero). Must run on the main actor. Interactive requests
    /// come from the setup window's Grant buttons (see ``runInteractive()``).
    @MainActor
    static func requestBoth(nonInteractive: Bool) async -> Bool {
        LiveStoreGuard.checkStore("SetupRunner.requestBoth")   // #600
        let store = EKEventStore()
        var reports: [(label: String, outcome: SetupEntityOutcome)] = []

        func run(_ label: String, entity: EKEntityType,
                 request: () async throws -> Bool) async {
            let status = EKEventStore.authorizationStatus(for: entity)
            let outcome = await evaluateEntity(status: status, nonInteractive: nonInteractive, request: request)
            print(outcome.message(label: label))
            reports.append((label, outcome))
        }

        await run("Calendar", entity: .event) { try await store.requestFullAccessToEvents() }
        await run("Reminders", entity: .reminder) { try await store.requestFullAccessToReminders() }
        for line in guidanceLines(reports) { print(line) }
        return reports.contains { $0.outcome.isBad }
    }

    /// The header of the guidance block. It says nothing about whose grant it is: the lines above can name no
    /// app (`Authorization target: unknown`), and a run from Terminal.app may name another (#625).
    static let guidanceHeader = "Not granted:"

    /// The state of each entity that is not granted, then the link to the reference for what to do
    /// (#671). Empty when every entity is granted. Before #671 each line told the reader what to click or
    /// switch on, for an app the run could not always name.
    static func guidanceLines(_ reports: [(label: String, outcome: SetupEntityOutcome)]) -> [String] {
        let lines = reports.compactMap { guidanceLine(label: $0.label, outcome: $0.outcome) }
        return lines.isEmpty ? [] : ["", guidanceHeader] + lines + [GrantGuidance.whatToDoInSetup]
    }

    /// One entity's state; nil for a granted one. `.denied` also stands for a status a policy
    /// restricts (`setupAccessDecision`).
    static func guidanceLine(label: String, outcome: SetupEntityOutcome) -> String? {
        switch outcome {
        case .alreadyGranted, .granted:
            return nil
        case .skippedWouldBlock:
            return "  \(label): not determined. Nothing was requested: this run was detected as non-interactive, so no dialog can appear here."
        case .denied:
            return "  \(label): denied or restricted."
        case .writeOnly:
            return "  \(label): write-only."
        case .error:
            return "  \(label): the request failed."
        }
    }

    /// The lines `--setup` prints before it branches (#622). The non-interactive path requests nothing (#143):
    /// it reports each entity's status, and since #625 its two lines say so and how to grant access (from #13
    /// until #625 they said it requests and that dialogs appear). The interactive path opens the setup window,
    /// which requests nothing until a Grant button is clicked and ends when it is closed; the system dialog
    /// follows a click on a row that is not yet determined, and none follows on a denied row
    /// (a write-only row was not measured).
    static func openingLines(nonInteractive: Bool) -> [String] {
        nonInteractive
            ? ["CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.",
               "(No permission dialog can appear here. \(GrantGuidance.whatToDoInSetup))"]
            : ["CheICalMCP Setup — opening the setup window...",
               "(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: \(GrantGuidance.setupURL). Close the window to finish.)"]
    }

    /// Interactive path: present the SwiftUI `SetupWindow` inside a foreground
    /// `NSApplication` (#164) so the user sees live status + Grant buttons + the
    /// authorization-target binary path, and the TCC dialogs can present. Never returns;
    /// the app ends when the window is closed. The window-driving lives in `SetupWindow`, which
    /// does not compile without AppKit and SwiftUI (#621).
    @MainActor
    static func runInteractive(target: SetupGrantTarget) -> Never {
        SetupWindow.run(target: target)
    }
}
