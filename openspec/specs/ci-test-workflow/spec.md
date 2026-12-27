# ci-test-workflow Specification

## Purpose

What the test workflow of the repository runs on a push or a pull request, in which jobs, and within which limits.

## Requirements

### Requirement: The test workflow runs every test of the repository in jobs that do not wait for each other

On every push to `main` and every pull request against it, unless another run for the same branch or pull request starts and cancels it, `.github/workflows/test.yml` SHALL run every shell test script of the repository (`scripts/tests/*.sh` and `plugin/bin/tests/*.sh`), the whole Swift suite, the classes its filter names again under `TZ=America/Havana` (at least every class with a test that needs such a process), and the whole Swift suite again under a Buddhist launch locale. The shell tests, the Swift suite and the Buddhist pass SHALL be in jobs of their own, and no job SHALL wait for another. Within a job the steps run in order, and a failing step keeps the ones after it from running.

#### Scenario: A test script or a Swift pass

- **WHEN** a pull request is opened against `main`
- **THEN** each shell test script and each of the three Swift passes is run in one of the jobs, and a failure in one job does not stop the others

##### Example: what each job runs

| Job | Runs |
|---|---|
| `shell` | every `scripts/tests/*.sh` and `plugin/bin/tests/*.sh`, each once, and nothing else |
| `test` | the versions of the toolchain, `swift build`, `swift test`, and the filtered pass with `TZ: America/Havana` |
| `buddhist` | the versions of the toolchain, `swift build --build-tests`, and `xcrun xctest -AppleLocale "en_US@calendar=buddhist" -XCTest All` on the bundle that build made |

---
### Requirement: Each job of the test workflow has its own limits and builds for itself

Each job and each step that runs a command SHALL have the time limit the example gives. A job's limit replaces the one limit of 50 minutes that all steps shared before, so a run is stopped by the job that is slow. Each of the two Swift jobs SHALL print the versions of its toolchain, restore the build cache under the one key made from `Package.resolved`, or, when there is none, the newest cache of the same system with another key, and build what it runs. When there is no cache under the key, the first of them to finish without a failure stores its own. The Buddhist job SHALL remove every test bundle the cache brought before it builds, so the bundle it runs is the one it built. The shell job SHALL use neither. When the Buddhist job finds no test bundle, it SHALL fail with a message that names the places it looked in and its build step by name.

The test of this specification compares the lines of the workflow, not the parsed YAML, so the workflow SHALL be written in the form it reads, and the same YAML in another form fails the test: every value is written plain, without quotes around it or a mapping on one line, a step starts with its name, a command is on the line of `run:` or in a block that begins with `run: |`, and jobs and steps have no key but `name`, `runs-on`, `timeout-minutes`, `steps`, `uses`, `with`, `env` and `run`. So no job waits for another, is skipped, or passes with a failed step.

#### Scenario: The limits and the cache

- **WHEN** a command of a job hangs
- **THEN** the limit of its step or the limit of its job, whichever is reached first, stops it, and the other jobs go on

##### Example: the limits of each job

| Job | Limit in minutes | Limits of its commands, in order | Build cache |
|---|---|---|---|
| `shell` | 30 | 5, 10, 5, 5, 15, 5 | no |
| `test` | 45 | 5, 10, 20, 5 | yes |
| `buddhist` | 35 | 5, 15, 15 | yes |
