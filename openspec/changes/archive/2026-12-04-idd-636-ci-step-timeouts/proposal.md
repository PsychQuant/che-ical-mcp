## Why

The `swift build + swift test` CI job (`.github/workflows/test.yml`) has `timeout-minutes: 20`, and its healthy run time grew past it in November: since 2026-11-24 the sum of each step's longest time is 23.05 minutes. Ten job attempts between 2026-11-24 and 2026-12-03 were cancelled at 20.1 to 20.4 minutes with every finished step `success` (#636); none was a hang. The cap was a design default from PR #95, and the one real hang it caught (#131) was the `swift test` step hanging with no output.

## What Changes

- Every `run:` step of the job gets its own `timeout-minutes`: the smallest multiple of 5 that is at least 2.5 times the step's longest time since 2026-11-24, minimum 5; `swift build` is sized from the longest cold-cache build measured (2.8 minutes, 2026-11-04). `make install product check tests` 10, `plugin config and quota helper tests` 15, `swift build` 10, `swift test` 20, `swift test under a Buddhist launch locale` 15, the other `run:` steps 5.
- The job cap goes from 20 to 50: the smallest multiple of 5 that is at least twice the 23.05-minute sum. It bounds the two `uses:` steps (checkout, cache) and leaves room for growth.
- Comments that name the "20m job timeout" (`CLAUDE.md`, `Tests/CheICalMCPTests/TCCDriftDetectorBannerTests.swift`) name the step cap instead; a comment in the workflow states the sizing rule; `CHANGELOG.md` `[Unreleased]`.

## Non-Goals

- What the job runs does not change: same steps, commands, filters and environment.
- The jobs cancelled at 15 minutes without a runner ("not acquired by Runner of type hosted") are GitHub capacity; no `timeout-minutes` value reaches them.
- Shortening the run itself is #643.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

(none)

## Impact

- Affected specs: none (CI configuration; no spec covers the workflow)
- Affected code: `.github/workflows/test.yml`, `CLAUDE.md`, `Tests/CheICalMCPTests/TCCDriftDetectorBannerTests.swift` (comments only), `CHANGELOG.md`
