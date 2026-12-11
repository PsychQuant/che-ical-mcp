## ADDED Requirements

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
