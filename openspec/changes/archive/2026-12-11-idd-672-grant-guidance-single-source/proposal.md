## Why

Guidance on whose Calendar and Reminders grant macOS checks, and on what to click or switch on, was written in eight documents. Six verify rounds of #651 kept finding one of two things: a copy that had not been brought along, or a sentence that said more than the printed lines establish. A file plus pointers removes the first kind only, so the file's own tables also need a check against the code (#672).

## What Changes

- One source, `plugin/skills/troubleshoot-tcc/references/grant-attribution.md`, holds the start-up decision, what the printed lines cannot tell, the table for the server's stderr, the table for `--setup`, the checklists per install and what applied before v1.23.0.
- Its three tables are rendered from `grant-attribution.rows.json`. Each row carries a signature (the printed lines that must and must not appear), a conclusion and the cell texts.
- A test runs the starts of a model of the start-up (empty TCC records and process list; its limits are stated in the model), through `SelfDisclaim.decide`, the drift detector, `formatBanner` and `setupTargetLine`, and checks that each falls on a row whose conclusion the code establishes, and that the cells quote the lines the signature names.
- Every other document points to the source with one fixed sentence. A second test scans the user-facing documents and fails on a sentence about whose grant is checked or what to click that is neither a pointer nor on a list of allowed sentences with reasons.
- The maintainer confirmed the five choices of the Diagnosis on 2026-12-10.

## Non-Goals

- The strings the binary prints (#671). The source quotes them; a test holds the quotes to the code.
- Translating the source: `README_zh-TW.md` points to the English file.
- A sentence phrased outside the scanner's patterns, prose errors inside the source, and what a re-exec does on a device: none of these is checked.

## Capabilities

### New Capabilities

- `grant-guidance-single-source`: where guidance on grant attribution may be written, how the source's tables are kept true to the code, and how copies elsewhere are refused.

### Modified Capabilities

(none)

## Impact

- New: the source and its rows file; `GrantGuidanceSingleSourceTests`, `GrantGuidanceTripwireTests`, `Helpers/GrantStartModel.swift`.
- Changed to point to the source: `README.md`, `README_zh-TW.md`, `mcpb/README.md`, `plugin/README.md`, `plugin/CLAUDE.md`, `plugin/commands/check-tcc.md`, `plugin/rules/eventkit-error-debugging.md`, `plugin/skills/troubleshoot-tcc/SKILL.md`.
- `.gitignore`: a plugin skill's `references/` directory is tracked.
- Pins of `SetupTextsDocsTests` and `SetupWindowDocsTests` follow the sentences to the source.
- No change to `Sources/`.
