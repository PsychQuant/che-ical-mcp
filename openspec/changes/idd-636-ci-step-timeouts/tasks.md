## 1. Workflow

- [ ] 1.1 A `timeout-minutes` on every `run:` step of the test job, by the 2.5x rule; the job cap from 20 to 50; a comment with the rule and the measurements. Verify: the PR's own CI run passes with the new YAML; no step's command, filter or environment changed (diff).

## 2. Texts

- [ ] 2.1 `CLAUDE.md` and `TCCDriftDetectorBannerTests.swift` comments that name the 20m job timeout; `CHANGELOG.md` `[Unreleased]`.

## 3. Checks

- [ ] 3.1 The full suite in three zones (host, `TZ=UTC`, `TZ=America/Los_Angeles`); removed-test check. No mutant applies: no test reads the workflow file and no code changes.
