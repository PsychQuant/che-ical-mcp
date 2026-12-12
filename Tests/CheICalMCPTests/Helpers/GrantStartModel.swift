import EventKit
import Foundation
@testable import CheICalMCP

/// #672: one start of the binary, built from the code that decides and prints it, so the rows of the
/// grant-attribution source can be checked against what the code does.
///
/// What runs for real: `SelfDisclaim.decide`, `SelfDisclaimRecord.startLine`, `TCCDriftDetector.detect`
/// (on fakes), `TCCDriftDetector.formatBanner` and `ResponsibleProcessFormatter.setupTargetLine`.
/// What is modelled: the `switch startupDecision` of `main.swift`, which cannot run in a test. Its three
/// messages are read from the source of `main.swift`; the re-exec itself is an input of the scenario
/// (it took effect, failed, did not take effect, or the lookup after it failed).
///
/// Its limits: the TCC database and the process list are empty, so no `[drift] TCC.db` or stale-process
/// line is printed; a lookup that fails gives the status of `ownAccess`, an arbitrary input, since the
/// code does not know whose status EventKit then reports; and the later lookups (the banner's, `--setup`'s)
/// differ from the first only in the ways `Responsible` and `Reexec` list.
enum GrantStartModel {

    enum Access: String, CaseIterable {
        case full, remindersMissing, none, denied, calendarRestricted

        var calendar: EKAuthorizationStatus {
            switch self {
            case .full, .remindersMissing: return .fullAccess
            case .none: return .notDetermined
            case .denied: return .denied
            case .calendarRestricted: return .restricted
            }
        }

        var reminders: EKAuthorizationStatus {
            switch self {
            case .full: return .fullAccess
            case .remindersMissing, .none, .calendarRestricted: return .notDetermined
            case .denied: return .denied
            }
        }
    }

    enum Responsible: String, CaseIterable {
        /// `unavailableThenHost`: the lookup fails at the start-up decision and names a host afterwards.
        case own, terminal, unnamedHost, unavailable, unavailableThenHost

        static let terminalPath = "/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal"

        var result: ResponsibleProcessResult {
            switch self {
            case .own: return .resolved(ResponsibleProcess(pid: 10, path: "/opt/che/CheICalMCP", isSelf: true))
            case .terminal: return .resolved(ResponsibleProcess(pid: 11, path: Self.terminalPath, isSelf: false))
            case .unnamedHost: return .resolved(ResponsibleProcess(pid: 12, path: nil, isSelf: false))
            case .unavailable, .unavailableThenHost: return .unavailable(reason: "lookup failed")
            }
        }

        /// What the lookups after the start-up decision return, when no re-exec changes it.
        var later: ResponsibleProcessResult { self == .unavailableThenHost ? Responsible.terminal.result : result }
    }

    enum Command: String, CaseIterable {
        case server, serverWithoutBanner, cli, setup

        var flags: [String] {
            switch self {
            case .server, .serverWithoutBanner: return []
            case .cli: return ["--cli"]
            case .setup: return ["--setup"]
            }
        }
    }

    /// `lookupFailsThenHost`: after the re-exec the start-up lookup fails, and a later one names the host.
    enum Reexec: String, CaseIterable { case tookEffect, failed, noEffect, lookupFailsAfter, lookupFailsThenHost }

    enum Variables: String, CaseIterable {
        case none, optOut, inherited, optOutAndInherited, force, forceAndOptOut

        var environment: [String: String] {
            var out: [String: String] = [:]
            if self == .optOut || self == .optOutAndInherited || self == .forceAndOptOut {
                out[SelfDisclaim.optOutVariable] = "1"
            }
            if self == .inherited || self == .optOutAndInherited { out[SelfDisclaim.disclaimedSentinel] = "1" }
            if self == .force || self == .forceAndOptOut { out[SelfDisclaim.forceVariable] = "1" }
            return out
        }

        var hasOptOut: Bool { environment[SelfDisclaim.optOutVariable] != nil }
        var hasInherited: Bool { environment[SelfDisclaim.disclaimedSentinel] != nil }
    }

    struct Scenario: CustomStringConvertible {
        let variables: Variables
        let responsible: Responsible
        /// The access of the host when the start-up decision reads it.
        let hostAccess: Access
        /// The access of the host when the banner reads it, later in the same start.
        let hostAccessAtBanner: Access
        /// The access of CheICalMCP's own grant; also what is read when the lookup is unavailable.
        let ownAccess: Access
        let command: Command
        let reexec: Reexec

        var description: String {
            "\(variables.rawValue)/\(responsible.rawValue)/host:\(hostAccess.rawValue)>\(hostAccessAtBanner.rawValue)/own:\(ownAccess.rawValue)/"
                + "\(command.rawValue)/\(reexec.rawValue)"
        }

        static var all: [Scenario] {
            var out: [Scenario] = []
            for variables in Variables.allCases {
                for responsible in Responsible.allCases {
                    for hostAccess in Access.allCases {
                        for ownAccess in Access.allCases {
                            for command in Command.allCases {
                                for reexec in Reexec.allCases {
                                    // The host's access changes between the two reads in one way: it had
                                    // full access and lost some of it.
                                    for later in hostAccess == .full ? [Access.full, .remindersMissing, .none] : [hostAccess] {
                                        out.append(Scenario(
                                            variables: variables, responsible: responsible, hostAccess: hostAccess,
                                            hostAccessAtBanner: later, ownAccess: ownAccess, command: command, reexec: reexec))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return out
        }
    }

    /// What macOS checks for the process once the start is over.
    enum Checked: Equatable { case cheICalMCP, host(name: String), notKnown }

    struct Start {
        /// The `[che-ical-mcp]` lines, in the order printed.
        let startup: [String]
        /// The banner's lines, or `nil` when no banner is printed.
        let banner: [String]?
        /// The line a `--setup` run prints, or `nil` for another command.
        let target: String?
        let checked: Checked
        /// Whether the start-up decision was a re-exec.
        let reexecuted: Bool

        var lines: [String] { startup + (banner ?? []) + (target.map { [$0] } ?? []) }
    }

    /// The first string literal of each `let message = "[che-ical-mcp] …"` of `main.swift`, in file order:
    /// the failed re-exec, the ineffective sentinel, the unavailable lookup.
    static func mainMessages() throws -> [String] {
        let lines = try SourcePins.source("main.swift").components(separatedBy: "\n")
        /// The text between the first and the last quote of a line.
        func literal(_ line: Substring) -> String? {
            guard let open = line.firstIndex(of: "\""), let close = line.lastIndex(of: "\""), open < close else { return nil }
            return String(line[line.index(after: open)..<close])
        }
        var out: [String] = []
        for (index, line) in lines.enumerated() where line.contains("let message = \"[che-ical-mcp] ") {
            var text = literal(Substring(line)) ?? ""
            // The literals the message is continued with, on the lines that start with `+`.
            for next in lines[(index + 1)...] {
                let trimmed = next.drop { $0 == " " }
                guard trimmed.hasPrefix("+ "), let more = literal(trimmed) else { break }
                text += more
            }
            text = text.replacingOccurrences(of: "\\(SelfDisclaim.disclaimedSentinel)", with: SelfDisclaim.disclaimedSentinel)
            out.append(text.replacingOccurrences(of: "\\n", with: ""))
        }
        return out
    }

    static func run(_ scenario: Scenario, messages: [String]) -> Start {
        let failedMessage = messages[0], ineffectiveMessage = messages[1], unavailableMessage = messages[2]
        let arguments = ["CheICalMCP"] + scenario.command.flags
        let first = scenario.responsible.result
        var hostRead: HostAuthorization?
        let decision = SelfDisclaim.decide(
            arguments: arguments, environment: scenario.variables.environment, responsible: first,
            hostAuthorization: {
                let read = HostAuthorization(calendar: scenario.hostAccess.calendar, reminders: scenario.hostAccess.reminders)
                hostRead = read
                return read
            })

        var startup: [String] = []
        var final = scenario.responsible.later
        var reexecuted = false
        switch decision {
        case .reexec(let reason):
            reexecuted = true
            let kind: ResponsibleHostKind?
            if case .resolved(let process) = first { kind = process.kind } else { kind = nil }
            let record = SelfDisclaimRecord(reason: reason, host: hostRead, kind: kind)
            startup.append(record.startLine(hostName: SelfDisclaimRecord.hostName(kind)).trimmingCharacters(in: .newlines))
            switch scenario.reexec {
            case .failed:
                startup.append(failedMessage)
            case .tookEffect, .noEffect, .lookupFailsAfter, .lookupFailsThenHost:
                var atStart = final
                switch scenario.reexec {
                case .tookEffect: final = Responsible.own.result; atStart = final
                case .lookupFailsAfter: final = Responsible.unavailable.result; atStart = final
                case .lookupFailsThenHost: atStart = Responsible.unavailable.result; final = Responsible.terminal.result
                default: break
                }
                var environment = scenario.variables.environment
                environment[SelfDisclaim.disclaimedSentinel] = record.encoded
                let second = SelfDisclaim.decide(
                    arguments: arguments, environment: environment, responsible: atStart,
                    hostAuthorization: { HostAuthorization(calendar: .notDetermined, reminders: .notDetermined) })
                if second == .skip(.disclaimIneffective) { startup.append(ineffectiveMessage) }
            }
        case .skip(.disclaimIneffective):
            startup.append(ineffectiveMessage)
        case .skip(.responsibilityUnavailable):
            startup.append(unavailableMessage)
        case .skip:
            break
        }

        let checked: Checked
        let access: Access
        switch final {
        case .unavailable:
            checked = .notKnown
            access = scenario.ownAccess
        case .resolved(let process) where process.isSelf:
            checked = .cheICalMCP
            access = scenario.ownAccess
        case .resolved(let process):
            checked = .host(name: SelfDisclaimRecord.hostName(process.kind))
            access = scenario.hostAccessAtBanner
        }

        var banner: [String]?
        if scenario.command == .server {
            let inputs = TCCDriftDetector.BannerStatusInputs(calendar: access.calendar, reminders: access.reminders)
            let path = "/opt/che/CheICalMCP"
            let detector = TCCDriftDetector(
                tcc: FakeTCCDatabaseSource(entries: []),
                processes: FakeProcessInventorySource(processes: []),
                runningBinaryPath: path,
                diskBinaryMtime: nil,
                codeSignature: FakeCodeSignatureSource(),
                responsibleProcess: FakeResponsibleProcessSource(result: final),
                eventKitAccessGranted: inputs.eventKitAccessGranted,
                eventKitRestricted: inputs.eventKitRestricted)
            let text = TCCDriftDetector.formatBanner(
                report: detector.detect(), version: "0.0.0", runningBinaryPath: path, pid: 1,
                bundleID: "com.checheng.CheICalMCP",
                calendarAccessGranted: inputs.calendarAccessGranted,
                calendarRestricted: inputs.calendarRestricted,
                remindersStatus: inputs.remindersStatus)
            banner = text.components(separatedBy: "\n").filter { !$0.isEmpty }
        }
        let target = scenario.command == .setup ? ResponsibleProcessFormatter.setupTargetLine(final) : nil
        return Start(startup: startup, banner: banner, target: target, checked: checked, reexecuted: reexecuted)
    }

    /// A row's signature, as the rows file writes it.
    struct Signature: Decodable {
        var startup: String?
        var banner: String?
        var all: [String]?
        var any: [String]?
        var none: [String]?
        /// Groups of line kinds: the first line of each group comes before the first line of the next.
        var order: [[String]]?

        func matches(_ start: Start, lines literal: [String: String]) -> Bool {
            func has(_ key: String) -> Bool {
                guard let prefix = literal[key] else { return false }
                return start.lines.contains { $0.hasPrefix(prefix) }
            }
            let named = (all ?? []) + (any ?? [])
            switch startup {
            case nil: break
            case "none"?: if !start.startup.isEmpty { return false }
            case "only"?:
                let prefixes = named.compactMap { literal[$0] }
                // One line, of a kind the signature names.
                if start.startup.count != 1 || !start.startup.allSatisfy({ line in prefixes.contains { line.hasPrefix($0) } }) { return false }
            default: return false   // a value this does not know matches nothing
            }
            switch banner {
            case nil: break
            case "printed"?: if start.banner == nil { return false }
            case "absent"?: if start.banner != nil { return false }
            default: return false
            }
            if let all, !all.allSatisfy(has) { return false }
            if let any, !any.contains(where: has) { return false }
            if let none, none.contains(where: has) { return false }
            if let order {
                var last = -1
                for group in order {
                    let prefixes = group.compactMap { literal[$0] }
                    guard let index = start.lines.firstIndex(where: { line in prefixes.contains { line.hasPrefix($0) } }),
                          index > last else { return false }
                    last = index
                }
            }
            return true
        }
    }
}
