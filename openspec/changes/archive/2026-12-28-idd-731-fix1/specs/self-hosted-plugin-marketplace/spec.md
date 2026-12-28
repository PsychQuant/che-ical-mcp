## MODIFIED Requirements

### Requirement: The session check leaves installing to the wrapper

The plugin's `SessionStart` hook `check-mcp.sh` SHALL print one line on the server at `~/bin/CheICalMCP`, a further line when a newer plugin is out, and one line with the time, and SHALL exit 0. The first line SHALL say what is found: the installed version; that none is installed, which is so unless an executable file is at that path, and that the plugin installs it when Claude Code starts it; that the installed one, asked with `--version`, reports no version within two seconds; or that the installed one is older than the plugin, with both versions. The last three SHALL say how to try again when the tools are missing. On a macOS older than 14 the line SHALL say only that 14 is needed, and the installed server SHALL NOT be run. The hook SHALL read both versions as the wrapper does and SHALL NOT foretell which version the wrapper will install. The further line SHALL give both versions and the command that updates a plugin installed from a marketplace; there SHALL be none before macOS 15, none when the version of macOS, the plugin's version or the newest release cannot be read, and none when the lookup of the newest release fails, takes longer than five seconds or leads to anything but a release of this project. The hook SHALL download no binary, write no file, a key log of the lookup included, register no server, and print no address of a download; its one request SHALL ask where `releases/latest` leads.

#### Scenario: A session starts

- **WHEN** Claude Code starts a session with the plugin
- **THEN** the hook says which server is installed and whether a newer plugin is out, and changes nothing on the Mac

##### Example: what the session check prints

- **GIVEN** a home folder with the plugin's version, a newer one, an older one, none, a folder in its place, a binary whose first line is no version, and one that does not answer in time; a newer release, a lookup that ends too late, is empty, or leads to another project or page; a plugin version and a version of macOS that cannot be read; and macOS 14 and 13
- **WHEN** the hook runs in each
- **THEN** its output is, whole and with the time, the one written in the test, the names, times and contents in the home folder are as before, no temporary file is left, and its requests are none or the one lookup, as the test lists them
