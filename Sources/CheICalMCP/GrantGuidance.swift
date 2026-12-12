import Foundation

/// #671: where every printed or returned text sends the reader for what to do about Calendar and
/// Reminders access.
///
/// A text of this binary says what its own run read: a status, the process its lookup named, its
/// own command. It does not say whose grant macOS checks for another process, and it gives no click
/// or switch to change. What to do is written in one place, the grant-attribution reference (#672),
/// and the texts link to it.
enum GrantGuidance {
    static let sourceURL = "https://github.com/PsychQuant/che-ical-mcp/blob/main/"
        + "plugin/skills/troubleshoot-tcc/references/grant-attribution.md"

    /// The reference's section on reading a server's stderr and what each output establishes.
    static let readingURL = sourceURL + "#3-reading-the-servers-stderr"
    /// The reference's section on a `--setup` run: what its line means and what to do in the window.
    static let setupURL = sourceURL + "#4-giving-cheicalmcp-its-own-access"

    static let whatToDoForAServer = "What to do: \(readingURL)"
    static let whatToDoInSetup = "What to do: \(setupURL)"
    /// A tool error is not a start's stderr, so it links to the part of section 3 that is about tool errors.
    static let toolErrorURL = sourceURL + "#from-a-tool-error"
    static let whatToDoForAToolError = "What to do: \(toolErrorURL)"

    /// The words every access-denied answer puts before the process its lookup named.
    static let checkedPrefix = "Process macOS checks, by a lookup made when this answer was written: "

    /// The one sentence of an access-denied answer that names the process macOS checks, as this
    /// call's own lookup read it. The answer goes to an MCP client, so an app is named only by a
    /// plain name and a path is never echoed.
    static func checkedLine(_ attribution: ResponsibleHostKind?) -> String {
        let named: String
        switch attribution {
        // "(this binary)" and "the app" keep the two kinds apart by more than the name: an app whose name
        // only looks like this binary's (another script's letters) passes the name check.
        case .selfBinary?: named = "CheICalMCP (this binary)"
        case .claudeCode(let version)?: named = version.map { "Claude Code \($0)" } ?? "Claude Code"
        case .appBundle(let name)?:
            // An app bundle that carries this binary's name is another process: its line must not read
            // as the `.selfBinary` one (the cross-model review of 2026-12-11).
            if name.caseInsensitiveCompare("CheICalMCP") == .orderedSame {
                named = "an app named CheICalMCP, which is not this binary"
            } else {
                named = ResponsibleProcessFormatter.responseSafeAppName(name).map { "the app \($0)" } ?? "an app this answer does not name"
            }
        case .otherExecutable?, .unknown?: named = "another process, which this answer does not name"
        case nil: named = "not known (the lookup failed)"
        }
        return checkedPrefix + named + "."
    }
}
