## MODIFIED Requirements

### Requirement: The session check leaves installing to the wrapper

The plugin's `SessionStart` hook `check-mcp.sh` SHALL print one line on the server, a further line when a newer plugin is out, and one line with the time, and SHALL exit 0. It SHALL NOT foretell which version the wrapper will install.

- **The server** is the executable file `~/bin/CheICalMCP`. The line SHALL give its version, or say that none is installed and that the plugin installs it when Claude Code starts it, or that the installed one reports no version, or that it is older than the plugin, with both versions. The last three SHALL say how to try again when the tools are missing. The version is what the first line of `--version` gives within two seconds, in the form the wrapper accepts; a server that has not printed it by then SHALL be ended, and one that has SHALL be left to end by itself. On a macOS older than 14 the line SHALL say only that 14 is needed, and the server SHALL NOT be run.
- **The plugin's version** is the member `version` of the object in its `plugin.json`, read by a JSON parser.
- **A version of macOS that cannot be read** SHALL be taken for 14.
- **The newest plugin** SHALL be looked for on macOS 15 or later, when the plugin's version is x.y.z, by one request that asks where `releases/latest` leads, with a limit of five seconds and, as in the wrapper, without curl's configuration file. The answer SHALL count only when the request succeeds and redirects (a status from 300 to 399 but 304) to the page of a release x.y.z of this project on github.com; the letters of the address MAY be capitals or not. The line on a newer plugin SHALL give both versions and the command that updates a plugin installed from a marketplace.
- The hook SHALL download no binary, write no file (no key log of the request either), register no server, and print no address of a download.

#### Scenario: A session starts

- **WHEN** Claude Code starts a session with the plugin
- **THEN** the hook says which server is installed and whether a newer plugin is out, and changes nothing on the Mac

##### Example: what the session check prints

- **GIVEN** a home folder with the plugin's version, a newer one, an older one, none, a folder in its place, a binary whose first line is no version, two that give it only after 2.6 seconds, one through a child and one that ignores signals, and one that goes on after it gave it; a newer release, its address in other letters, a lookup that fails, is empty, is no redirect, or leads to another project or page; a `plugin.json` with another `version` inside, an empty one or a broken text; a version of macOS that cannot be read; and macOS 100, 14 and 13
- **WHEN** the hook runs in each
- **THEN** its output is, whole and with the time, the one written in the test, the names, modes, sizes, times of change and contents in the home folder and in the plugin's are as before, no temporary file is left, and its requests are none or the one lookup, as the test lists them
