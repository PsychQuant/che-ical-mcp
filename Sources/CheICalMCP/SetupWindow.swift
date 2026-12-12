import CheMCPKit
import Foundation
@preconcurrency import EventKit
#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
#endif

/// Per-entity display state shown in the SetupWindow. Derived from
/// `EKAuthorizationStatus` (plus an `.error` state when a grant request throws).
/// Pure value so the mapping is unit-testable without AppKit/SwiftUI (#164).
enum SetupEntityState: Equatable {
    case granted
    case writeOnly
    case denied
    case notDetermined
    case error(String)

    /// Map a raw TCC status into a display state.
    static func from(_ status: EKAuthorizationStatus) -> SetupEntityState {
        switch status {
        case .fullAccess: return .granted
        case .writeOnly: return .writeOnly
        case .denied, .restricted: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }

    var isGranted: Bool { self == .granted }

    /// Whether this entity's row offers a control that opens its System Settings privacy pane (#622):
    /// denied, write-only and error, the states a request from the window cannot fix. A granted row
    /// needs none, and Grant presents the system dialog for a row that is not yet determined.
    var offersSettingsPane: Bool {
        switch self {
        case .denied, .writeOnly, .error: return true
        case .granted, .notDetermined: return false
        }
    }

    /// Short human-readable summary shown under the entity name.
    var summary: String {
        switch self {
        case .granted: return "full access granted"
        // #671: the state only. The rows show the status of the process macOS checks for this run, which
        // is not always CheICalMCP, so they do not say what to click.
        case .writeOnly: return "write-only (partial)"
        case .denied: return "denied or restricted"
        case .notDetermined: return "not yet determined"
        case .error(let m): return "error — \(m)"
        }
    }
}

/// The System Settings privacy pane of each entity (#622). A pure value so the mapping is testable
/// without opening System Settings.
enum SetupSettingsPane {
    static func urlString(for entity: EKEntityType) -> String {
        entity == .reminder
            ? "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"
            : "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
    }
}

#if canImport(AppKit) && canImport(SwiftUI)
/// The `--setup` GUI: a launch-on-demand window showing live Calendar / Reminders
/// status, per-entity Grant buttons that fire EventKit's `requestFullAccess*` (the
/// system dialog), the resolved binary path being authorized, a Copy button for it, and, in a
/// row that is denied, write-only or in an error state, a button that opens that entity's
/// System Settings pane (#622). Re-checks on a timer so it flips to Ready the instant access is granted.
///
/// Mirrors che-apple-mail-mcp's `SetupWindow` (che-apple-mail-mcp#213), but richer:
/// EventKit has a request API (FDA does not), so this can grant directly rather than
/// only sending the user to System Settings. Gated behind `--setup` (see `SetupRunner`):
/// AppKit/SwiftUI are load-time deps, but this runloop only *starts* under interactive
/// `--setup` — the stdio MCP path never enters it. (#164, follow-up to #163)
/// Which process a grant made in this run's window is recorded for (#671), as the lookup `main.swift`
/// made for the run's target line read it. The window is given that result; it makes no lookup of its own.
enum SetupGrantTarget: Equatable {
    case cheICalMCP, otherProcess, unknown

    init(_ result: ResponsibleProcessResult) {
        switch result {
        case .unavailable: self = .unknown
        case .resolved(let process): self = process.isSelf ? .cheICalMCP : .otherProcess
        }
    }

    /// The sentence the window shows above its rows. It names no other process: the run's line in
    /// Terminal does, and a name would have to be made safe to display.
    var sentence: String {
        switch self {
        case .cheICalMCP:
            return "A grant made in this window is recorded for CheICalMCP (the Authorization target line this run printed before the window opened)."
        case .otherProcess:
            return "A grant made in this window is NOT recorded for CheICalMCP: see the WARNING line this run printed before the window opened, before using a button."
        case .unknown:
            return "This run could not find which process a grant made here is recorded for: see the Authorization target line it printed before the window opened, before using a button."
        }
    }
}

@MainActor
final class SetupModel: ObservableObject {
    @Published var calendar: SetupEntityState
    @Published var reminders: SetupEntityState

    /// Absolute path of the binary being authorized — surfaced so `.mcpb` users can see
    /// WHICH (buried) binary the grant applies to.
    let binaryPath: String

    /// Which process a grant made here is recorded for (#671).
    let target: SetupGrantTarget

    private let probe: AuthorizationStatusSource
    private var timer: Timer?

    init(
        target: SetupGrantTarget,
        probe: AuthorizationStatusSource = LiveAuthorizationStatusSource(),
        binaryPath: String = RunningBinaryPath.current()  // kernel path first (#360)
    ) {
        self.target = target
        self.probe = probe
        self.binaryPath = binaryPath
        self.calendar = SetupEntityState.from(probe.authorizationStatus(for: .event))
        self.reminders = SetupEntityState.from(probe.authorizationStatus(for: .reminder))
    }

    var isReady: Bool { calendar.isGranted && reminders.isGranted }

    /// Re-read both statuses from TCC (cheap, never prompts).
    func refresh() {
        calendar = SetupEntityState.from(probe.authorizationStatus(for: .event))
        reminders = SetupEntityState.from(probe.authorizationStatus(for: .reminder))
    }

    /// Start live polling so the window flips to Ready the moment the user grants.
    /// Idempotent: a view re-appear (miniaturize/deminiaturize) must not leak a second
    /// repeating timer — mirrors che-apple-mail-mcp's SetupModel.
    func start() {
        stop()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Whether a repeating poll timer is currently scheduled (test-visibility for the
    /// start() idempotency guard).
    var isPolling: Bool { timer != nil }

    /// Request full access for one entity. On `.notDetermined` this presents the system
    /// dialog; after a denial the framework no longer re-prompts (use Open System Settings).
    /// Framework error text is sanitized at the boundary (#146).
    func grant(_ entity: EKEntityType) async {
        do {
            // #482: `nil` keeps where this ran before the requirement took an isolation (the
            // generic executor); this window's source owns its own store, which no actor shares.
            _ = try await probe.requestFullAccess(for: entity, isolation: nil)
        } catch {
            let safe = EventKitErrorSanitizer.escapeForStderr(error.localizedDescription)
            set(entity, .error(safe))
            return
        }
        // Re-read the authoritative status rather than trusting the bool.
        refresh()
    }

    private func set(_ entity: EKEntityType, _ state: SetupEntityState) {
        switch entity {
        case .event: calendar = state
        case .reminder: reminders = state
        @unknown default: break
        }
    }

    /// Deep-link to the System Settings privacy pane for an entity (denial fallback). Called from
    /// that entity's row (#622).
    func openSettings(_ entity: EKEntityType) {
        if let url = URL(string: SetupSettingsPane.urlString(for: entity)) {
            NSWorkspace.shared.open(url)
        }
    }

    func copyBinaryPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(binaryPath, forType: .string)
    }
}

@MainActor
final class SetupAppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private let target: SetupGrantTarget

    init(target: SetupGrantTarget) {
        self.target = target
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let hosting = NSHostingController(rootView: SetupView(target: target))
        let win = NSWindow(contentViewController: hosting)
        win.title = "CheICalMCP — Calendar & Reminders Setup"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.setContentSize(NSSize(width: 480, height: 460))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct SetupView: View {
    @StateObject private var model: SetupModel

    init(target: SetupGrantTarget) {
        _model = StateObject(wrappedValue: SetupModel(target: target))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Calendar & Reminders access setup").font(.title2).bold()

            Text(model.target.sentence)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)

            entityRow("Calendar", state: model.calendar, entity: .event)
            entityRow("Reminders", state: model.reminders, entity: .reminder)

            Divider()

            Text("This binary:")
                .font(.caption).foregroundColor(.secondary)
            Text(model.binaryPath)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Copy binary path") { model.copyBinaryPath() }

            Spacer()

            if model.isReady {
                Text("✅ Both granted — Calendar & Reminders ready.")
                    .foregroundColor(.green).bold()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(minWidth: 460, minHeight: 430, alignment: .topLeading)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    @ViewBuilder private func entityRow(_ name: String, state: SetupEntityState, entity: EKEntityType) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(state.isGranted ? Color.green : (state == .notDetermined ? Color.gray : Color.red))
                .frame(width: 12, height: 12)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).bold()
                Text(state.summary).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                if !state.isGranted {
                    Button("Grant \(name) access") {
                        Task { await model.grant(entity) }
                    }
                }
                // #622: this row's own pane; before, one button always opened Calendars.
                if state.offersSettingsPane {
                    Button("Open System Settings") { model.openSettings(entity) }
                }
            }
        }
    }
}
#endif

/// Entry point for the interactive `--setup` window: a foreground `NSApplication` hosting
/// `SetupView`. Never returns. A build without AppKit or SwiftUI stops at a compile-time error
/// (#621): the headless fallback that stood there blocked the main actor on a semaphore while the
/// task that would signal it waited for the main actor, and the package targets macOS only, so a
/// corrected fallback could never be built or run.
enum SetupWindow {
    @MainActor
    static func run(target: SetupGrantTarget) -> Never {
        #if canImport(AppKit) && canImport(SwiftUI)
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)            // foreground app -> TCC dialogs can attach
        let delegate = SetupAppDelegate(target: target)
        app.delegate = delegate
        app.run()                                    // window-driven; exits when the window closes
        exit(0)                                      // unreachable — satisfies Never
        #else
        #error("The interactive --setup window needs AppKit and SwiftUI; this package targets macOS only (#621).")
        #endif
    }
}
