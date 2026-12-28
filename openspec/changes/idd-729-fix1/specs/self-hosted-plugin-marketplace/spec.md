## MODIFIED Requirements

### Requirement: The texts say how an install is upgraded

The upgrade section of `README.md` and of `README_zh-TW.md` SHALL say, for an install with the plugin: to update the plugin and restart Claude Code; that a newer binary is kept; that the server does not start when the installed binary is older or missing and the new one is not in place 20 seconds after the wrapper began, and where the cause is given; that a slow download goes on in the background and only a start after it has finished finds the new binary, that a failed one is downloaded again on the next start, and so when to try again; and that the wrapper can start the installed binary with a warning. It SHALL leave the wrapper's other cases to the line the wrapper prints. `--help` and `plugin/CLAUDE.md` SHALL say that the wrapper installs the plugin's version and keeps a newer binary, and SHALL NOT say that it downloads on a first install only. No text the server prints or the plugin or the READMEs hold, their change lists apart, SHALL give a command that installs the plugin from a marketplace that does not list it; the server's answer to a refused access under a Claude Desktop extension SHALL name this repository's marketplace.

#### Scenario: A user looks up how to upgrade

- **WHEN** a user reads the upgrade section, `--help` or the install notes
- **THEN** each says what the wrapper does, and none installs from a marketplace that does not list the plugin

##### Example: the READMEs say how an install with the plugin is upgraded

- **GIVEN** the upgrade section of both READMEs
- **WHEN** it is read
- **THEN** it is, whole, the one in the test

##### Example: the help and the plugin's guide say the same

- **GIVEN** the text of `--help` and `plugin/CLAUDE.md`
- **WHEN** they are read
- **THEN** the help's entry on `--self-update` is, whole, the one in the test, and so are the guide's lines on the wrapper

##### Example: no text installs from the aggregator

- **GIVEN** both READMEs, the texts of the extension, and every file under `Sources` and `plugin` but the change list
- **WHEN** they are read
- **THEN** the plugin of `psychquant-claude-plugins` is named once in each README, in the command that uninstalls it, and nowhere else
