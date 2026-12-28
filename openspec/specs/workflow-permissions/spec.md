# workflow-permissions Specification

## Purpose

TBD - created by archiving change 'idd-728-workflow-permissions'. Update Purpose after archive.

## Requirements

### Requirement: The permissions of every workflow are written in a test

For every file under `.github/workflows`, a test SHALL hold the lines the file has on `permissions`, whole and as written: each line with the word in it, in any case, and the lines indented under it. The test SHALL NOT decide which forms are safe: a change of those lines, wider, narrower or only in form, SHALL turn it red until its list is changed, and so SHALL a workflow that is added or removed. A line that writes a character as an escape, or a quoted string that goes on over the end of its line, SHALL count as one of those lines, since the word can be spelled that way. The failure message SHALL say that the lines differ from the ones in the test and SHALL NOT say what the token gets.

#### Scenario: A workflow's permissions change

- **WHEN** a change adds, removes or rewrites a line on `permissions` in a workflow
- **THEN** the test fails until somebody has changed the list in it

##### Example: the permissions of every workflow are written in the test

- **GIVEN** the workflows of this repository
- **WHEN** the test reads them
- **THEN** their names and their lines on `permissions` are the ones in its list

##### Example: each way to change what the token gets is seen

- **GIVEN** the text of `test.yml`
- **WHEN** its block is removed, emptied, doubled, or given `write-all` or a write scope in either form; when a job gets a block of its own, with the key plain, quoted, with a space before the colon, with an escaped letter or after `?`; and when a job is written on one line with `permissions` in it
- **THEN** the lines differ from the ones in the list each time; with a comment that names `permissions` they do not
