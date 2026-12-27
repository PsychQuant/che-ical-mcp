# ci-test-workflow Specification

## Purpose

What the test workflow of the repository runs on a push or a pull request, in which jobs, and within which limits.

## Requirements

### Requirement: The test workflow runs every test of the repository in jobs that do not wait for each other

On every push to `main` and every pull request against it, `.github/workflows/test.yml` SHALL run every shell test script of the repository (`scripts/tests/*.sh` and `plugin/bin/tests/*.sh`), the whole Swift suite, the classes its filter names again under `TZ=America/Havana` (at least every class with a test that needs such a process), and the whole Swift suite again under a Buddhist launch locale. The shell tests, the Swift suite and the Buddhist pass SHALL be in jobs of their own, and no job SHALL wait for another. Within a job the steps run in order, and a failing step keeps the ones after it from running. Every step that runs a command SHALL have a time limit.

#### Scenario: A test script or a Swift pass

- **WHEN** a pull request is opened against `main`
- **THEN** each shell test script and each of the three Swift passes is run in one of the jobs, and a failure in one job does not stop the others

##### Example: what each job runs

| Job | Runs |
|---|---|
| `shell` | every `scripts/tests/*.sh` and `plugin/bin/tests/*.sh`, each once |
| `test` | `swift build`, `swift test`, and the filtered pass with `TZ: America/Havana` |
| `buddhist` | `swift build --build-tests` and `xcrun xctest -AppleLocale "en_US@calendar=buddhist" -XCTest All` |
