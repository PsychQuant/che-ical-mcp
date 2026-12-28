## MODIFIED Requirements

### Requirement: Documents promise no access that was not seen to work

A document outside the source that speaks of Calendar or Reminders access SHALL say only what follows from the code or was measured, and otherwise SHALL say that it is not known and point to the source.

- The SSH sections of both READMEs SHALL give one thing to try, access for CheICalMCP made at the Mac itself, SHALL say that it was not measured whether macOS accepts it over SSH (#382), and SHALL NOT recommend Full Disk Access for `sshd` or a local start of the server.
- The first-use lines SHALL say that the first calendar call and the first reminder call can each make macOS ask, and that a refused call's error links to what to do. They SHALL NOT promise a prompt for both services at once.
- The `.mcpb` guide, the `/check-tcc` command and the `troubleshoot-tcc` skill SHALL name a binary by its install's path and SHALL NOT take the first one a search finds. The command and the skill SHALL ask which server fails when the user has not said it or the client has more than one, SHALL run nothing for another server, SHALL ask the user for the binary of a server written into a configuration by hand (its `command` can be a program that starts it) and put it in single quotes, SHALL write the whole path in each command and not a variable, SHALL call an installation missing only when `ls` finds no file at its place, and SHALL read no status from an output that does not start with the diagnostic's first line but report it. The skill SHALL run `--setup` by the path that the diagnostic printed. The guide and the skill SHALL test success with one more call of the tool that failed, and of no other tool, not with a record of the TCC database, SHALL NOT send the reader through the same steps again when that call is refused but to collect and report, and the guide SHALL say what to do when the error does not name the process.
- The launchd section SHALL name the conditions under which CheICalMCP asks for nothing as the code has them: a parent process that is `launchd`, no login session at the screen, and, except in `--setup`, the variable `CI`.
- The bundle's privacy text SHALL say of the prompts, and of a refused call, what the first-use lines say. The guide's steps SHALL be for every refused call, whether or not macOS asked.
- The plugin's rule on access errors SHALL test a repair by the tool call that failed, not by `--print-tcc-path`, once the access has changed, whoever changed it; a call already made after the change, by the user, by the guide's reader or under the skill, SHALL count as that test, so that a write is not made twice. A call that still fails SHALL be treated as a possible bug and reported with everything that is the user's own replaced by placeholders, filed on the public page only after the user has seen the text and agreed.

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
- **THEN** the visible paragraph at each first-use place is, whole, the one written in the test

##### Example: one binary, by its fixed path

- **GIVEN** `mcpb/README.md`, `plugin/commands/check-tcc.md` and `plugin/skills/troubleshoot-tcc/SKILL.md`
- **WHEN** they are read
- **THEN** the command blocks and the rows with a command of each file, all of them, are the ones written in the test, so none searches for a binary or queries the TCC database, and the guide and the skill end with one more call of the tool that failed

##### Example: the retry after an access error

- **GIVEN** `plugin/rules/eventkit-error-debugging.md` and the launchd section of `README.md`
- **WHEN** they are read
- **THEN** the rule's steps are, whole, the ones written in the test, and so is the launchd section's first sentence
