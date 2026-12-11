## ADDED Requirements

### Requirement: The wrapper starts the server only with a binary that is not older than the plugin's pin

The plugin's wrapper SHALL take the version in `plugin.json` as the pin. When the installed binary reports a version older than the pin, the wrapper SHALL download the pinned release's `CheICalMCP` asset from `https://github.com/<repo>/releases/download/v<pin>/CheICalMCP`. With a pin, it SHALL look up the newest release only after that address answered HTTP 404 without a redirect, and SHALL read it from the redirect of `https://github.com/<repo>/releases/latest`. Every request SHALL start at `github.com`, and the wrapper SHALL NOT address one to `api.github.com`. A response with a text content type SHALL count as a failed download. The wrapper SHALL ignore `~/.curlrc`. A wrapper that finds another one's live download lock SHALL wait up to 20 seconds for it and, when it becomes free in that time, take it and decide again.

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
- **THEN** every request starts at `github.com`, and none goes to `api.github.com`

##### Example: no case asks api.github.com

- **GIVEN** every case of `scripts/tests/plugin-wrapper-test.sh`, whose `curl` stand-in logs each URL
- **WHEN** the cases have run
- **THEN** no logged URL contains `api.github.com`, and an upgrade to a pinned release that exists made one request, for the pinned asset
