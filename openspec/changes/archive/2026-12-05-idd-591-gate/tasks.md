## 1. Gate

- [x] 1.1 Rows 13 (shape O) and 14 (shape D on a host other than +08:00) in the #544 release gate, in the section's format; the row count and the record line. Verify: `ExclusionRetryGateDocsTests` passes, and is red with the rows reverted.

## 2. Checks

- [x] 2.1 The full suite in three zones (host, `TZ=UTC`, `TZ=America/Los_Angeles`); removed-test check; mutants on the pinned phrases.
