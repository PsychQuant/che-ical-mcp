## Problem

The CI job takes about 20 minutes, up from 4 in November (#643).

## Root Cause

Everything runs one after another, and the Swift suite runs twice.

## Proposed Solution

Three jobs side by side: the shell and plugin tests, the Swift suite with the America/Havana pass, and the Buddhist pass with a build of its own.

## Non-Goals

- Filtering the Buddhist pass: which classes need it is not known.
- Making single tests faster.

## Success Criteria

- Nothing that ran before is missing; a test reads the workflow.
- The pull request's run is shorter than the ones before it.

## Impact

- Affected specs: ci-test-workflow
- Affected code: .github/workflows/test.yml, Tests/CheICalMCPTests/TestWorkflowJobsTests.swift
