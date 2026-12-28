# workflow-permissions Specification

## Purpose

How a change of what the token of a GitHub workflow may do is noticed (#709, #728).

## Requirements

### Requirement: The permissions of every workflow are written in a test

For every file under `.github/workflows`, a test SHALL hold what the workflow gives its token: the scopes and levels of its own `permissions` and of each job's, or the value as it is when that is no list of scopes. It SHALL read the workflow with a YAML parser, so how a key or value is spelled does not matter and the word `permissions` elsewhere (an environment variable, a script, a comment) counts for nothing. Any difference, wider or narrower, SHALL turn the test red until its list is changed, and so SHALL a workflow that is added or removed. A failure SHALL show the permissions only, not other text of the workflow. The test does not judge whether a workflow still needs a scope in the list: each entry SHALL say what the scope is for, and the person who changes the workflow judges it.

#### Scenario: A workflow's permissions change

- **WHEN** a change gives a workflow or a job of it other permissions
- **THEN** the test fails until somebody has changed the list in it

##### Example: the permissions of every workflow are written in the test

- **GIVEN** the workflows of this repository
- **WHEN** the test reads them
- **THEN** their names, and what each gives its token, are the ones in its list

##### Example: each way to change what the token gets is seen

- **GIVEN** a workflow that gives `contents: read` and names `permissions` in a comment, in `env:` and in a script
- **WHEN** its block is removed, emptied, `{}`, `write-all` or given a write scope in either form; when a job gets a block of its own, with the key plain, quoted, with a space before the colon, with an escaped letter or after `?`; and when a job is written on one line
- **THEN** the test reads exactly what is given each time, by place; the other uses of the word are never among it
