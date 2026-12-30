import Foundation

/// Centralized version management
enum AppVersion {
    /// Current version - update this when releasing
    static let current = "2.1.0"

    /// App name — the on-disk binary / product name, shown in `--version`,
    /// `--help` usage lines, and used as the argv0 fallback. Must match the
    /// executable's actual filename (`CheICalMCP`), NOT the manifest id.
    static let name = "CheICalMCP"

    /// MCP protocol server identity (`serverInfo.name`). MUST equal
    /// `mcpb/manifest.json` `name` so Claude Desktop's tool-injection layer can
    /// reconcile the running server against its extension id — a mismatch makes
    /// Desktop 1.18286.0 silently drop the entire server from conversations
    /// (#166). Distinct from `name` above, which is the binary/product name.
    static let mcpServerName = "che-ical-mcp"

    /// Full display name
    static let displayName = "macOS Calendar & Reminders MCP Server"

    /// Version string for display
    static var versionString: String {
        "\(name) \(current)"
    }

    /// Help message
    static var helpMessage: String {
        """
        \(displayName)

        Usage: \(name) [options]
               \(name) --cli <tool> [--key value ...]
               echo '{"tool":"...","arguments":{}}' | \(name) --cli

        Options:
          --version, -v    Show version information
          --help, -h       Show this help message
          --setup          Open the setup window, which requests access only when
                           a Grant button is clicked; in a non-interactive session,
                           report Calendar & Reminders access and request nothing.
          --print-tcc-path Print binary's runtime path, bundle ID, current TCC
                           authorization status, execution context (parent process
                           chain — the status is context-dependent), this binary's
                           --setup command and a sqlite3 query. Diagnostic helper for
                           .mcpb-installed users who need to locate the extracted
                           binary for --setup.
          --self-update    Check GitHub Releases for a newer binary, download
                           and install it at the current binary's path. Use
                           on an install without the plugin. With the plugin,
                           update the plugin instead: at the next start of
                           Claude Code its wrapper installs the plugin's
                           version, or keeps a newer one (#49, #730).
          --check-event-input
                           For the plugin's hook (#743): read the hook's JSON from
                           stdin and print a refusal when an event call would write
                           a period of days as a timed event. Reads no calendar.
          --cli <tool>     Run a tool directly without MCP server.
                           Pass arguments as --key value pairs, or pipe JSON via stdin.

        Version: \(current)
        Repository: https://github.com/PsychQuant/che-ical-mcp
        """
    }
}
