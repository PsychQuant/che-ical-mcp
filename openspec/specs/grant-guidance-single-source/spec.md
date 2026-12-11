# grant-guidance-single-source Specification

## Purpose

Where guidance on whose Calendar and Reminders grant macOS checks may be written, how the one source's tables are kept true to the code, and how a copy elsewhere is refused (#672).

## Requirements

### Requirement: Guidance on grant attribution has one source

Statements about whose Calendar and Reminders grant macOS checks for CheICalMCP, and about what a reader clicks or switches on because of it, SHALL be written in `plugin/skills/troubleshoot-tcc/references/grant-attribution.md` and nowhere else in the user-facing documents. Every other document SHALL point to that file with the fixed pointer sentence, in English or in Chinese. The source SHALL say, for output that does not establish which process macOS checks, that it is not told, and SHALL give collecting and reporting as the action; it SHALL NOT tell a reader to switch on an entry that the lines do not establish.

#### Scenario: A document needs to say what to click

- **WHEN** a document outside the source needs to tell a reader whose grant is checked or what to click
- **THEN** it holds the pointer sentence with a link to the source, and no sentence of its own on the matter

#### Scenario: The printed lines do not tell

- **WHEN** a start's lines match a row whose conclusion is that they do not tell which process macOS checks
- **THEN** the row's action is to do nothing while the tools work, to collect and report, or to change the server's environment and read a new start, and it names no entry to switch on

##### Example: where each document points

| Document | Pointer link |
|---|---|
| `README.md`, `README_zh-TW.md` | the file's path in the repository |
| `mcpb/README.md` | the file's URL on GitHub, since the `.mcpb` archive does not contain it |
| `plugin/skills/troubleshoot-tcc/SKILL.md` | `references/grant-attribution.md` |
| `plugin/CLAUDE.md` | `skills/troubleshoot-tcc/references/grant-attribution.md` |
| `plugin/commands/check-tcc.md` | `../skills/troubleshoot-tcc/references/grant-attribution.md` |


<!-- @trace
source: idd-672-grant-guidance-single-source
updated: 2026-12-11
code:
  - plugin/README.md
  - Tests/CheICalMCPTests/SetupWindowDocsTests.swift
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - CHANGELOG.md
-->

---
### Requirement: The source's tables are rendered from rows that are checked against the code

The tables of the source SHALL be rendered from `grant-attribution.rows.json`, and a test SHALL fail when the committed tables differ from that rendering. A test SHALL run the starts of a model of the binary's start-up (its limits are stated in the model), taking the start-up decision from `SelfDisclaim.decide`, the start-up lines from `SelfDisclaimRecord.startLine` and the messages of `main.swift`, the banner from `TCCDriftDetector` and the `--setup` line from `ResponsibleProcessFormatter.setupTargetLine`, and SHALL assert: every start matches a row; a row that names CheICalMCP is the first match only when CheICalMCP is the process checked; a row that names a host only when a host is; every row is matched by some start. The cells a reader matches on SHALL quote the line kinds the row's signature names and no other, and every quoted line SHALL be the start of a line the code prints.

#### Scenario: A row's conclusion is changed to say more

- **WHEN** a row that the code leaves undecided is given the conclusion that macOS checks CheICalMCP
- **THEN** the row-truth test fails for each start that matches the row while a host is checked

#### Scenario: A row is removed

- **WHEN** a row is removed from the rows file
- **THEN** the test fails with the starts that no longer match any row

##### Example: mutations of the rows, each turning the tests red (2026-12-11)

| Row | Mutation |
|---|---|
| S10, S9, S6 | conclusion set to CheICalMCP |
| S8 | conclusion set to a host |
| S11 | removed |
| S4 | signature emptied |
| T2 | conclusion set to CheICalMCP |
| T2b | removed |

<!-- @trace
source: idd-672-grant-guidance-single-source
updated: 2026-12-11
code:
  - plugin/README.md
  - Tests/CheICalMCPTests/SetupWindowDocsTests.swift
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - CHANGELOG.md
-->

---
### Requirement: A copy of the guidance outside the source fails a test

A test SHALL scan the user-facing documents by sentence, line and table cell, and SHALL fail on a unit that matches one of its patterns unless the unit is the pointer sentence or is on the list of allowed units, each of which carries its reason. The test SHALL fail on an allowed unit that is no longer in its file. Records of past changes (the changelogs and the version histories of the READMEs), the behaviour specs under `openspec/`, the maintainer's device-check procedures and the source itself SHALL NOT be scanned, and the test SHALL state each exclusion with its reason. Every pointer's link SHALL resolve to the source, and its anchor to a heading the source has.

#### Scenario: A sentence about a host entry is added to a README

- **WHEN** a sentence that tells a reader to switch on a host's entry is added to `README.md` outside its version history
- **THEN** the scan fails and names the file and the sentence

#### Scenario: A pointer names a heading that was renamed

- **WHEN** a heading of the source is renamed and a pointer still carries the old anchor
- **THEN** the pointer check fails and names the document and the anchor

##### Example: what the scan found on the default branch before this change

| Scan | Units flagged |
|---|---|
| The Python scan of the Diagnosis, at `d2ef89d8` and again at `64d426a0` | 146 in 10 files |
| The Swift scan of this change, version histories of the three READMEs left out | 133 in 10 files |
| After this change | 0 outside the pointers and the 11 allowed units |

<!-- @trace
source: idd-672-grant-guidance-single-source
updated: 2026-12-11
code:
  - plugin/README.md
  - Tests/CheICalMCPTests/SetupWindowDocsTests.swift
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - CHANGELOG.md
-->

---
### Requirement: The binary's printed texts say what the run read and link to the source

The texts the binary prints or returns about missing Calendar or Reminders access (the access-denied, insufficient-access and unknown-state responses, the banner's lines, the `--print-tcc-path` section, the `--setup` lines and the setup window) SHALL say what that run read: a status, the process its own lookup named, the session it detected, its own `--setup` command. For what to do they SHALL give the URL on GitHub of a section of `plugin/skills/troubleshoot-tcc/references/grant-attribution.md`, built from one constant in the code, and SHALL hold no step of their own: no control to click, no entry to switch on, no variable to remove, no client to restart. A test SHALL scan the string literals of the sources that hold these texts and fail on a literal that gives such a step and is not on a list of allowed literals with reasons. A test SHALL fail when a section anchor the code links to is not a heading of the source (#671).

#### Scenario: A step is added to a printed text

- **WHEN** a string literal of one of these sources is changed to tell the reader to switch CheICalMCP on in System Settings
- **THEN** the scan of the sources' literals fails and names the literal

#### Scenario: A linked section is renamed

- **WHEN** the heading of section 3 or section 4 of the source is changed so that its anchor differs from the one in the code
- **THEN** the anchor test fails

##### Example: the two links the code holds

| Constant | Anchor | Printed by |
|---|---|---|
| `GrantGuidance.readingURL` | `#3-reading-the-servers-stderr` | access-denied responses, the banner |
| `GrantGuidance.setupURL` | `#4-giving-cheicalmcp-its-own-access` | `--setup`, `--print-tcc-path` |

<!-- @trace
source: idd-671-printed-grant-texts
updated: 2026-12-11
code:
  - CHANGELOG.md
  - plugin/CHANGELOG.md
  - Tests/CheICalMCPTests/SetupTextsDocsTests.swift
  - Tests/CheICalMCPTests/TCCDriftCsreqMismatchTests.swift
-->