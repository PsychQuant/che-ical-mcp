## MODIFIED Requirements

### Requirement: The binary's printed texts say what the run read and link to the source

The texts the binary prints or returns about missing Calendar or Reminders access (the access-denied, insufficient-access and unknown-state responses, the banner's lines, the `--print-tcc-path` section and the `--setup` lines) SHALL say what that run read: a status, the process its own lookup named, what it detected about its session, its own `--setup` command. For what to do they SHALL give the URL on GitHub of a section, or a named part of a section, of `plugin/skills/troubleshoot-tcc/references/grant-attribution.md`, built from one constant in the code; a tool error SHALL link to the part of section 3 that is about tool errors, because its reader does not have a start's stderr. The setup window gives no URL: its sentence points to the line the run printed, and the run's opening lines hold the link. `--help` says what `--setup` and `--print-tcc-path` do and holds no step. None of these texts SHALL hold a step of its own: no control to click, no entry to switch on, no variable to remove, no client to restart. A test SHALL scan the string literals of the sources that hold these texts and fail on a literal that gives such a step and is not on a list of allowed literals with reasons. A test SHALL fail when an anchor the code links to is not a heading of the source (#671). The allowed literals name whoever manages the Mac for a policy restriction, an install that does not depend on this server's access, the step for processes still running an older binary, and two texts that are not about access.

#### Scenario: A step is added to a printed text

- **WHEN** a string literal of one of these sources is changed to tell the reader to switch CheICalMCP on in System Settings
- **THEN** the scan of the sources' literals fails and names the literal

#### Scenario: A linked section is renamed

- **WHEN** the heading of section 3, of its part about tool errors or of section 4 is changed so that its anchor differs from the one in the code
- **THEN** the anchor test fails

##### Example: the three links the code holds

| Constant | Anchor | Printed by |
|---|---|---|
| `GrantGuidance.readingURL` | `#3-reading-the-servers-stderr` | the banner, its lines for another install's record included |
| `GrantGuidance.toolErrorURL` | `#from-a-tool-error` | access-denied, insufficient-access and unknown-state responses |
| `GrantGuidance.setupURL` | `#4-giving-cheicalmcp-its-own-access` | `--setup`, `--print-tcc-path`, the banner's lines for Reminders beside a restricted Calendar |
