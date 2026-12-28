# self-hosted-plugin-marketplace Specification

## Purpose

TBD - created by archiving change 'co-locate-plugin-marketplace'. Update Purpose after archive.

## Requirements

### Requirement: che-ical-mcp repo hosts its own Claude Code marketplace

The che-ical-mcp repository SHALL contain a `.claude-plugin/marketplace.json` at its root that defines a marketplace listing the `che-ical-mcp` plugin. Adding the repository as a marketplace via git SHALL make the plugin discoverable and installable without depending on any external aggregator repository.

#### Scenario: User adds the repo as a marketplace and installs the plugin

- **WHEN** a user runs `/plugin marketplace add kiki830621/che-ical-mcp`
- **THEN** Claude Code loads the marketplace from the repo root `.claude-plugin/marketplace.json`
- **AND** the marketplace lists a plugin named `che-ical-mcp`
- **AND** running `/plugin install che-ical-mcp@che-ical-mcp` installs the plugin

#### Scenario: Marketplace entry resolves the co-located plugin via same-repo source

- **WHEN** the marketplace entry's `source` is a same-repo relative path to the co-located plugin directory
- **THEN** the plugin is fetched from within the same repository when the marketplace is added via git
- **AND** no physical copy of the plugin in an external aggregator repository is required for installation


<!-- @trace
source: co-locate-plugin-marketplace
updated: 2026-06-23
code:
  - .tmp-claude-desktop-bug-report.md
-->

---
### Requirement: Claude Code plugin definition is co-located in the repo

The che-ical-mcp repository SHALL contain the full Claude Code plugin definition in a dedicated `plugin/` subdirectory, including the plugin manifest, MCP server wiring, binary wrapper, commands, hooks, and rules, so the repository is a self-contained distribution unit for the Claude Code channel.

#### Scenario: Installed plugin exposes the expected commands and wiring

- **WHEN** the `che-ical-mcp` plugin is installed from the co-located definition
- **THEN** the plugin manifest (`plugin/.claude-plugin/plugin.json`), MCP config (`plugin/.mcp.json`), and binary wrapper (`plugin/bin/che-ical-mcp-wrapper.sh`) are present
- **AND** the plugin's commands, hooks, and rules behave identically to the prior aggregator-hosted definition

#### Scenario: Wrapper still auto-downloads the release binary

- **WHEN** the installed plugin's wrapper runs and the expected binary is absent
- **THEN** the wrapper downloads the matching release binary as it did under the aggregator-hosted definition


<!-- @trace
source: co-locate-plugin-marketplace
updated: 2026-06-23
code:
  - .tmp-claude-desktop-bug-report.md
-->

---
### Requirement: Plugin version is consistent across all distribution artifacts

The plugin version recorded in `.claude-plugin/marketplace.json`, `plugin/.claude-plugin/plugin.json`, `mcpb/manifest.json`, and the Swift version source SHALL be consistent. A consistency check SHALL fail the build or release when any of these versions diverge.

#### Scenario: Divergent versions fail the consistency check

- **WHEN** the version in `.claude-plugin/marketplace.json` differs from `plugin/.claude-plugin/plugin.json` or `mcpb/manifest.json`
- **THEN** the version consistency check fails

##### Example: version sources that MUST match

| Artifact | Version field |
| -------- | ------------- |
| `.claude-plugin/marketplace.json` | plugin entry `version` |
| `plugin/.claude-plugin/plugin.json` | `version` |
| `mcpb/manifest.json` | `version` |
| Swift version source / `Info.plist` | `CFBundleShortVersionString` |

<!-- @trace
source: co-locate-plugin-marketplace
updated: 2026-06-23
code:
  - .tmp-claude-desktop-bug-report.md
-->

---
### Requirement: The wrapper starts the server only with a binary that is not older than the plugin's pin

The plugin's wrapper SHALL take the version in `plugin.json` as the pin. When the installed binary reports a version older than the pin, the wrapper SHALL download the pinned release's `CheICalMCP` asset from `https://github.com/<repo>/releases/download/v<pin>/CheICalMCP`. With a pin, it SHALL look up the newest release only after that address answered HTTP 404 without a redirect, and SHALL read it from the redirect of `https://github.com/<repo>/releases/latest`. Every lookup and download SHALL start at `github.com` (the parts of an asset go to the address it redirects to), and the wrapper SHALL NOT address one to `api.github.com`. A response with a text content type SHALL count as a failed download. When the server supports byte ranges, the asset SHALL be downloaded in parts at once; a failed part SHALL lead to one plain download. An asset SHALL NOT be installed unless its SHA-256 is the one published as `CheICalMCP.sha256`. The wrapper SHALL ignore `~/.curlrc`. The download SHALL run in a background process that a signal to the wrapper does not end. The wrapper SHALL wait up to 20 seconds for a download, its own or the one another wrapper's live lock stands for, and SHALL decide again when another's lock becomes free in that time. A download that has not ended by then SHALL count as a release that could not be installed here.

After the download section, when the installed binary still reports a version older than the pin, the wrapper SHALL NOT start it and SHALL end with exit status 1 and a line on standard error that names the pinned version, the installed version and the cause. There are two exceptions, in which the installed binary is started with a warning: the pinned asset's address answered HTTP 404 without a redirect (no release, or no such asset, under the pinned tag yet), and the pinned release was downloaded before and its asset reports an older version or no version.

A binary that reports a version newer than the pin SHALL be started without a download. A binary that reports no version is outside this requirement.

#### Scenario: The pinned release cannot be downloaded

- **WHEN** the installed binary reports a version older than the pin, the download of the pinned asset fails with anything other than an HTTP 404 without a redirect, and no earlier download recorded that the pinned release's asset reports an older version or none
- **THEN** the installed file is left as it is, the wrapper ends with exit status 1 without starting it, and its message names the pin, the installed version and the cause

##### Example: a failed download does not start the older binary

- **GIVEN** a pin of 1.23.0, an installed binary that reports 1.22.0, a release v1.23.0, and a download that fails with no HTTP response
- **WHEN** the wrapper runs
- **THEN** it exits 1, prints nothing on standard output, and standard error has "the plugin wants v1.23.0", "reports v1.22.0", "the download of release v1.23.0 failed (HTTP status 000, curl exit 7)" and "The older binary is not started"; the next run, with the download working, installs 1.23.0 and starts it

#### Scenario: The pinned tag has no release yet

- **WHEN** the pinned asset's address answers HTTP 404
- **THEN** the wrapper looks up the newest release, installs it when it is newer than what is installed, and starts the installed binary with a warning

##### Example: an unreleased pin still starts the installed binary

- **GIVEN** a pin of 1.23.0, an installed binary that reports 1.22.0, no release v1.23.0, and a lookup of the newest release that fails
- **WHEN** the wrapper runs
- **THEN** the binary that reports 1.22.0 is started, standard error has "no download URL found, keeping existing binary", and no line says a binary was not started

#### Scenario: No request to the API

- **WHEN** the wrapper downloads or looks up a release
- **THEN** every lookup and download starts at `github.com`, and none goes to `api.github.com`

##### Example: no case asks api.github.com

- **GIVEN** every case of `scripts/tests/plugin-wrapper-test.sh`, whose `curl` stand-in logs each URL
- **WHEN** the cases have run
- **THEN** no logged URL contains `api.github.com`, and an upgrade to a pinned release that exists asked for the pinned asset and its checksum, and not for the newest release

#### Scenario: The download takes longer than the wrapper waits

- **WHEN** the download of the pinned release has not ended after the wrapper's 20 seconds
- **THEN** the wrapper ends with exit status 1 without starting the older binary, and the download goes on and installs the pinned release for the next start

##### Example: a slow download outlives the wrapper

- **GIVEN** a pin of 1.23.0, an installed binary that reports 1.22.0, and an asset that takes 30 seconds to download
- **WHEN** the wrapper runs, and runs again after the download has ended
- **THEN** the first run exits 1 and says the download goes on in the background, the second starts the binary that reports 1.23.0, and the asset was downloaded once

<!-- @trace
source: idd-703-wrapper-installs-the-pin
updated: 2026-12-12
code:
  - CHANGELOG.md
  - plugin/bin/che-ical-mcp-wrapper.sh
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/ArchivedChangesDocsTests.swift
tests:
  - scripts/tests/plugin-wrapper-test.sh
-->

---
### Requirement: The session check leaves installing to the wrapper

The plugin's `SessionStart` hook `check-mcp.sh` SHALL print one line on the server, a further line when a newer plugin is out, and one line with the time, and SHALL exit 0. It SHALL NOT foretell which version the wrapper will install.

- **The server** is the executable file `~/bin/CheICalMCP`. The line SHALL give its version, or say that none is installed and that the plugin installs it when Claude Code starts it, or that the installed one reports no version, or that it is older than the plugin, with both versions. The last three SHALL say how to try again when the tools are missing. The server SHALL be run with `--version` and waited for until it ends, but for two seconds at most; then what is left of it and of its process group SHALL be ended, also when it ended by itself. Its version is the first line it has printed, in the form the wrapper accepts; a line that is not whole by then, or is longer than 4096 bytes, gives none. On a macOS older than 14 the line SHALL say only that 14 is needed, and the server SHALL NOT be run.
- **The plugin's version** is the member `version` of the object in its `plugin.json`, read by a JSON parser, when it is x.y.z and nothing else. Anything there that is no file with such JSON, a property list or a named pipe among them, gives none.
- **A version of macOS that cannot be read** SHALL be taken for 14.
- **The newest plugin** SHALL be looked for on macOS 15 or later, when the plugin's version is x.y.z, by one request that asks where `releases/latest` leads, with a limit of five seconds and, as in the wrapper, without curl's configuration file. The answer SHALL count only when the request succeeds and redirects (a status from 300 to 399 but 304) to the page of a release x.y.z of this project on github.com; the letters of the address MAY be capitals or not, it MAY name port 443, and a query or a fragment MAY follow it. The line on a newer plugin SHALL give both versions and the command that updates a plugin installed from a marketplace.
- The hook SHALL download no binary, write no file (no key log of the request either), register no server, and print no address of a download.

#### Scenario: A session starts

- **WHEN** Claude Code starts a session with the plugin
- **THEN** the hook says which server is installed and whether a newer plugin is out, and changes nothing on the Mac

##### Example: what the session check prints

- **GIVEN** a home folder with the plugin's version, a newer one, an older one, none, a folder in its place, a binary whose first line is no version, two that give it only after 2.6 seconds, one through a child and one that ignores signals, two that go on for 2.6 seconds after a first line, one that has printed half of it by then, one that leaves a process behind, one with a line of 9000 bytes, and one that ends in time; a newer release, its address in other letters, with a port, a query and a fragment, a lookup that fails, is empty, is no redirect, or leads to another project or page; a `plugin.json` with another `version` inside, an empty one, one with a line end, a broken text, no text, a property list or a named pipe; a version of macOS that cannot be read; and macOS 100, 14 and 13
- **WHEN** the hook runs in each
- **THEN** its output is, whole and with the time, the one written in the test, the names, modes, sizes, times of change and contents in the home folder and in the plugin's are as before, no temporary file is left, no server is left running, and its requests are none or the one lookup, as the test lists them
