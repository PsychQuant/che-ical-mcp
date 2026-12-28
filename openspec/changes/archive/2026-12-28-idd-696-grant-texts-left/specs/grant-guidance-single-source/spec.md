## ADDED Requirements

### Requirement: Documents promise no access that was not seen to work

A document outside the source that speaks of Calendar or Reminders access SHALL say only what follows from the code or was measured, and otherwise SHALL say that it is not known and point to the source.

- The SSH sections of both READMEs SHALL give one thing to try, access for CheICalMCP made at the Mac itself, SHALL say that it was not measured whether macOS accepts it over SSH (#382), and SHALL NOT recommend Full Disk Access for `sshd` or a local start of the server.
- The first-use lines SHALL say that the first calendar call and the first reminder call can each make macOS ask, and that a refused call's error links to what to do. They SHALL NOT promise a prompt for both services at once.
- The `.mcpb` guide, the `/check-tcc` command and the `troubleshoot-tcc` skill SHALL name a binary by its install's path, for Claude Desktop also the one written into its configuration by hand in the command and the skill, and SHALL NOT take the first one a search finds. The guide and the skill SHALL test success with the tool call that failed, not with a record of the TCC database, and the guide SHALL say what to do when the error does not name the process.
- The launchd section SHALL name the conditions under which CheICalMCP asks for nothing as the code has them: a parent process that is `launchd`, no login session at the screen, and, except in `--setup`, the variable `CI`.
- The bundle's privacy text SHALL say of the prompts what the first-use lines say.
- The plugin's rule on access errors SHALL test a repair by the tool call that failed, not by `--print-tcc-path`.

#### Scenario: A user is refused over SSH

- **WHEN** a tool call over SSH is refused and the user reads the README
- **THEN** the README gives one thing to try, says that it may not work, and says what to collect

##### Example: the texts on SSH

- **GIVEN** `README.md` and `README_zh-TW.md`
- **WHEN** their SSH sections are read
- **THEN** each is, whole, the text written in the test

##### Example: the first-use lines

- **GIVEN** both READMEs, the plugin's README and the bundle's privacy text
- **WHEN** they are read
- **THEN** each first-use place has, whole, the sentence written in the test, and none has one of the earlier sentences, in English or in Chinese

##### Example: one binary, by its fixed path

- **GIVEN** `mcpb/README.md`, `plugin/commands/check-tcc.md` and `plugin/skills/troubleshoot-tcc/SKILL.md`
- **WHEN** they are read
- **THEN** the commands that find the binary are, whole, the ones written in the test, none of the three searches for a binary or queries the TCC database, and the guide and the skill end with the tool call that failed

##### Example: the retry after an access error

- **GIVEN** `plugin/rules/eventkit-error-debugging.md` and the launchd section of `README.md`
- **WHEN** they are read
- **THEN** the rule retries the tool call itself, and the launchd section's first sentence is, whole, the one written in the test
