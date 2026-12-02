import Darwin
import Foundation
import XCTest
@testable import CheICalMCP

/// #600 (PR #603 Codex seat M2): the one place a test launches a program. Every `Process` and every
/// `posix_spawn` of the tests is made here (two files that launch only `/bin/sleep` and
/// `/usr/bin/sqlite3` aside), and each gets `CHE_ICAL_DENY_LIVE_STORE=1`, so a launched server, which
/// does not load XCTest, still refuses the live store (`LiveStoreGuard.checkStore`) and answers access
/// denied without reading the status. Its startup (banner, `--print-tcc-path`) still reads the
/// authorization status, which never prompts.
///
/// #591 (PR #603 verify), #613: the server binary is located here only, as the debug build, and before
/// a launch the images it will run are read for the deny variable's name. A release build compiles
/// that name out (`LiveStoreGuard` declares it under `#if DEBUG`; a release image was read to carry
/// none, and `LiveStoreGuardTests` pins the one literal there). So a release image is refused when it
/// is `spawn`'s binary (always read), `process`'s executable (read unless it resolves, after `..` and
/// symlinks, under `/bin` or `/usr/bin`), or the image `process` is told a system program will run
/// (`running:`). An image a system program finds in its arguments is not read, so
/// `LiveStoreGuardTests` also pins that no file launching through here spells a build path, and that
/// no other test file launches anything.
enum LaunchedBinary {
    /// The debug build `swift test` makes, in the package root (SwiftPM runs tests there).
    static func debugBuild() throws -> URL {
        let path = FileManager.default.currentDirectoryPath + "/.build/debug/CheICalMCP"
        guard FileManager.default.isExecutableFile(atPath: path) else {
            throw XCTSkip("CheICalMCP binary not found at \(path). Run `swift build` first.")
        }
        return URL(fileURLWithPath: path)
    }

    /// A process for `executable` with `environment` (the test runner's when nil) plus the deny
    /// variable; the caller sets its pipes and runs it. `binary` is the server image a system
    /// program such as `/usr/bin/env` or `/bin/sh` will run; an executable that does not resolve under
    /// `/bin` or `/usr/bin` is the image itself. Each image is checked to be a debug build.
    static func process(_ executable: URL, arguments: [String] = [], environment: [String: String]? = nil,
                        running binary: URL? = nil) throws -> Process {
        try requireDebugImages(executable: executable, binary: binary)
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = Self.environment(environment)
        return process
    }

    /// `posix_spawn` of `binary` with `environment` plus the deny variable, then `extraEntries`
    /// appended as written (an environment `Process` cannot build, #361). `binary` is read whatever its
    /// path: `spawn` launches the server only (#613). Returns the child's pid.
    static func spawn(_ binary: URL, arguments: [String], environment: [String: String], extraEntries: [String] = [],
                      fileActions: inout posix_spawn_file_actions_t?) throws -> pid_t {
        // An entry after the helper's own could unset the deny variable (a later duplicate wins, #361).
        guard !extraEntries.contains(where: { $0.hasPrefix(LiveStoreGuard.childDenyVariable + "=") }) else {
            throw LaunchRefused(reason: "an extra entry may not set \(LiveStoreGuard.childDenyVariable)")
        }
        try requireDebugImage(binary)
        let entries = Self.environment(environment).map { "\($0.key)=\($0.value)" } + extraEntries
        let envp: [UnsafeMutablePointer<CChar>?] = entries.map { strdup($0) } + [nil]
        let argv: [UnsafeMutablePointer<CChar>?] = ([binary.path] + arguments).map { strdup($0) } + [nil]
        defer { (envp + argv).forEach { free($0) } }
        var pid: pid_t = 0
        let result = posix_spawn(&pid, binary.path, &fileActions, nil, argv, envp)
        guard result == 0 else { throw LaunchRefused(reason: "posix_spawn of \(binary.path) failed: \(result)") }
        return pid
    }

    private static func environment(_ base: [String: String]?) -> [String: String] {
        var environment = base ?? ProcessInfo.processInfo.environment
        environment[LiveStoreGuard.childDenyVariable] = "1"
        return environment
    }

    struct LaunchRefused: Error, CustomStringConvertible {
        let reason: String
        var description: String { reason }
    }

    private static func requireDebugImages(executable: URL, binary: URL?) throws {
        // #613: decided on the resolved path, so `/bin/../<image>` is not a system program.
        let resolved = executable.standardizedFileURL.resolvingSymlinksInPath().path
        let system = ["/bin/", "/usr/bin/"].contains { resolved.hasPrefix($0) }
        for image in (system ? [] : [executable]) + (binary.map { [$0] } ?? []) {
            try requireDebugImage(image)
        }
    }

    private static func requireDebugImage(_ image: URL) throws {
        guard try carriesTheDenyVariable(image) else {
            throw LaunchRefused(reason: "\(image.path) does not carry \(LiveStoreGuard.childDenyVariable): not a debug build, so a launched child would reach the live store")
        }
    }

    /// Images already read, by path and modification date (a rebuilt binary is read again).
    private final class Checked: @unchecked Sendable {
        let lock = NSLock()
        var images: [String: Bool] = [:]
    }
    private static let checked = Checked()

    private static func carriesTheDenyVariable(_ image: URL) throws -> Bool {
        let path = image.resolvingSymlinksInPath().path
        let modified = (try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = "\(path)@\(modified)"
        checked.lock.lock(); defer { checked.lock.unlock() }
        if let known = checked.images[key] { return known }
        let data = try Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped)
        let needle = Array(LiveStoreGuard.childDenyVariable.utf8)
        let found = data.withUnsafeBytes { bytes in
            needle.withUnsafeBytes { memmem(bytes.baseAddress, bytes.count, $0.baseAddress, $0.count) != nil }
        }
        checked.images[key] = found
        return found
    }
}
