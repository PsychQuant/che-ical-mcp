import Foundation
@testable import CheICalMCP

/// #600 (PR #603 Codex seat M2): the environment of every binary a test launches. It adds
/// `CHE_ICAL_DENY_LIVE_STORE=1`, so the child, which does not load XCTest, still refuses the live
/// store (`LiveStoreGuard.checkStore`) and answers access denied without reading the status. Its
/// startup (banner, `--print-tcc-path`) still reads the authorization status, which never prompts.
/// `LiveStoreGuardTests` pins that every launch of the binary in the tests goes through here.
enum LaunchedBinary {
    static func environment(_ base: [String: String]? = nil) -> [String: String] {
        var environment = base ?? ProcessInfo.processInfo.environment
        environment[LiveStoreGuard.childDenyVariable] = "1"
        return environment
    }
}
