import Foundation

/// #600: no test reaches the live EventKit store or the process-wide undo history. Two checks, both
/// in DEBUG builds only (the release bodies are empty):
///
/// - `check` guards the entries to the live objects: `EventKitManager.shared`,
///   `CalendarUndoManager.shared` and `LiveAuthorizationStatusSource`. It stops the process when XCTest
///   is loaded in it (`XCTestCase` resolves).
/// - `checkStore` guards every touch of a store and every access request: any manager's
///   `eventStore` (`forTesting` managers included), each use of the write stores, `NewObjectSave`'s
///   fresh store and `SetupRunner.requestBoth`. It stops the process under XCTest, and also in a
///   binary a test spawned, which does not load XCTest: every test that launches the binary sets
///   `CHE_ICAL_DENY_LIVE_STORE=1` (`LiveStoreGuardTests` pins that). In such a child the access gate
///   also answers access denied before it reads the status (`EventKitManager.ensureCalendarAccess`), so
///   a tool call there neither prompts nor reads; its startup (the banner, `--print-tcc-path`) still
///   reads the authorization status, which never prompts.
///
/// Each use is checked, not only the first. Tests build the server with doubles for every source and
/// an undo history of their own (`TestServer.make`); a test that leaves a source at its default, or
/// the undo history at `.shared`, reaches `shared` while the server is built and stops here with the
/// call stack, whatever its spelling.
///
/// `allowingLiveStore` lifts both checks for its scope. No test needs it (PR #603 Codex seat M3):
/// only its own scope test calls it, and `LiveStoreGuardTests` pins that.
enum LiveStoreGuard {
    #if DEBUG
    /// Whether this process runs tests: `XCTestCase` resolves only when XCTest is loaded.
    static let isUnderXCTest: Bool = NSClassFromString("XCTestCase") != nil

    /// The variable a test sets on every binary it launches.
    static let childDenyVariable = "CHE_ICAL_DENY_LIVE_STORE"

    /// Whether this process is a binary a test launched (`CHE_ICAL_DENY_LIVE_STORE=1`).
    static let isDeniedChild: Bool = ProcessInfo.processInfo.environment[childDenyVariable] == "1"

    @TaskLocal static var liveStoreAllowed = false

    /// Runs `body` with both checks lifted. `body` returns nothing, so no store leaves the scope
    /// through its result. No test but `LiveStoreGuardTests`' own scope test calls it.
    static func allowingLiveStore(_ body: () async throws -> Void) async rethrows {
        try await $liveStoreAllowed.withValue(true) { try await body() }
    }

    /// The message an entry check stops with, or nil when `what` may be used here: outside XCTest,
    /// or inside `allowingLiveStore`.
    static func violation(_ what: StaticString) -> String? {
        guard isUnderXCTest, !liveStoreAllowed else { return nil }
        return "#600 LiveStoreGuard: \(what) was used under XCTest. Build the server with TestServer.make "
            + "(every source a double, an undo history of its own), or wrap the test in "
            + "LiveStoreGuard.allowingLiveStore if it must reach the real store."
    }

    /// The message a store check stops with: as `violation`, and also in a launched test binary.
    static func storeViolation(_ what: StaticString) -> String? {
        if let message = violation(what) { return message }
        guard isDeniedChild, !liveStoreAllowed else { return nil }
        return "#600 LiveStoreGuard: \(what) was used in a binary a test launched (\(childDenyVariable)=1)."
    }

    /// Stops the process, with the call stack, when an entry to the live objects is used under XCTest.
    static func check(_ what: StaticString) {
        stop(violation(what))
    }

    /// Stops the process, with the call stack, when a store is touched or access is asked for under
    /// XCTest or in a launched test binary.
    static func checkStore(_ what: StaticString) {
        stop(storeViolation(what))
    }

    private static func stop(_ message: String?) {
        guard let message else { return }
        let stack = Thread.callStackSymbols.prefix(24).joined(separator: "\n")
        FileHandle.standardError.write(Data((message + "\n" + stack + "\n").utf8))
        preconditionFailure(message)
    }
    #else
    @inline(__always) static func check(_ what: StaticString) {}
    @inline(__always) static func checkStore(_ what: StaticString) {}
    #endif
}
