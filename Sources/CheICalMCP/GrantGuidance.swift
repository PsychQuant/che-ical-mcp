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

    /// The words every access-denied answer puts before the process its lookup named.
    static let checkedPrefix = "Process macOS checks, by this call's lookup: "

    /// The one sentence of an access-denied answer that names the process macOS checks, as this
    /// call's own lookup read it. The answer goes to an MCP client, so an app is named only by a
    /// plain name and a path is never echoed.
    static func checkedLine(_ attribution: ResponsibleHostKind?) -> String {
        let named: String
        switch attribution {
        case .selfBinary?: named = "CheICalMCP"
        case .claudeCode(let version)?: named = version.map { "Claude Code \($0)" } ?? "Claude Code"
        case .appBundle(let name)?:
            named = ResponsibleProcessFormatter.responseSafeAppName(name) ?? "an app this answer does not name"
        case .otherExecutable?, .unknown?: named = "another process, which this answer does not name"
        case nil: named = "not known (the lookup failed)"
        }
        return checkedPrefix + named + "."
    }
}
