## Why

After v1.24.0 the plugin was updated and a restarted session kept running the 1.23.0 binary (#703). The wrapper found the asset to download only through `api.github.com`, unauthenticated; an answer without an asset URL made it print one warning and start the old binary. The maintainer decided on 2026-12-11 that the server starts only once the binary is at least the plugin's version; the two exceptions are in the spec.

## What Changes

- The wrapper downloads the pinned release from its fixed address and reads the newest release from the redirect of `releases/latest`. No request goes to `api.github.com`.
- An installed binary older than the pin is not started when the pinned release could not be installed here; the wrapper ends with exit 1 and names the pin, the installed version and the cause.
- The wait for another wrapper's download goes from 5 s to 20 s, and the waiting wrapper decides again when the lock is free.
- The download runs in a background process that a signal to the wrapper does not end. Measured on 2026-12-12: the 27 MB asset took 2 min 15 s, longer than the client's 30 s connection timeout.
- The asset is downloaded in 8 parts at once and checked against its published SHA-256 (38 s in the same measurement).

## Non-Goals

- Looking for a release newer than the pin: the plugin and the binary carry one version.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `self-hosted-plugin-marketplace`: what the wrapper installs and when it starts the server.

## Impact

- `plugin/bin/che-ical-mcp-wrapper.sh`, `scripts/tests/plugin-wrapper-test.sh`
- `.claude/rules/mcp-binary-version-testing.md`, `CHANGELOG.md`, `plugin/CHANGELOG.md`
