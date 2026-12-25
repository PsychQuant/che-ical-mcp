## MODIFIED Requirements

### Requirement: Config lookup walks up and the closest file wins

The plugin SHALL look for `.claude/.ical/config.yaml` starting in the current working directory and moving to each parent directory in turn, and SHALL use the first file found. It SHALL NOT merge the contents of more than one config file. The walk SHALL stop at the user's home directory, at the filesystem root, or at a git repository boundary, whichever comes first, where a directory holding a `.git` entry is the last directory searched. A config file SHALL be ignored with a warning, and the walk SHALL continue, when the file, its `.ical` directory or its `.claude` directory (each judged at its physical path) is not owned by the current user or is writable by group or others, so that a file planted in or swapped within a shared directory cannot redirect events. A candidate the walk sees but cannot use SHALL also be ignored with a warning naming it, and the walk SHALL continue: a `config.yaml` that is not a regular file or is a symbolic link whose target is missing or cannot be reached, or a `.ical` or `.claude` entry that cannot be entered: a regular file, a symbolic link whose target is missing or cannot be reached, or a directory without search permission, also an empty one, since what it holds cannot be seen. A directory with no `.claude` entry, a `.claude` directory that can be entered and has no `.ical` entry, or a `.ical` directory that can be entered and has no `config.yaml` entry, has no candidate and SHALL produce no warning. If no file is found, the plugin SHALL look for `~/.claude/.ical/config.yaml`. If that is also absent, the plugin SHALL keep today's behavior, in which the caller names the calendar.

#### Scenario: A parent folder's config covers a subfolder

- **GIVEN** `~/Conf/.claude/.ical/config.yaml` exists, `~/Conf/2026-jscs/` has no `.claude/.ical/` directory, and the working directory is `~/Conf/2026-jscs/`
- **WHEN** an event is created
- **THEN** the config at `~/Conf/.claude/.ical/config.yaml` is used

#### Scenario: The closest config replaces the parent's without merging

- **GIVEN** `~/Conf/.claude/.ical/config.yaml` defines kinds `conference_schedule` and `travel`, and `~/Conf/2026-jscs/.claude/.ical/config.yaml` defines only kind `talk`
- **WHEN** an event is created with the working directory `~/Conf/2026-jscs/`
- **THEN** only kind `talk` is used, and the parent's kinds are not

#### Scenario: The walk stops at a repository boundary

- **GIVEN** the working directory is inside a git repository whose root has no `.claude/.ical/config.yaml`, and a parent of that repository has one
- **WHEN** an event is created
- **THEN** the parent's config is not used, and the lookup continues with `~/.claude/.ical/config.yaml`

#### Scenario: A config owned by another user is ignored

- **GIVEN** the nearest `.claude/.ical/config.yaml` is owned by a different user, and a parent directory has one owned by the current user
- **WHEN** an event is created
- **THEN** the foreign file is ignored with a warning naming it, and the parent's file is used

#### Scenario: A config in a directory others can write to is ignored

- **GIVEN** the nearest `.claude/.ical/config.yaml` is owned by the current user but its `.ical` directory is writable by group or others, and the user-level config exists
- **WHEN** an event is created
- **THEN** the file is ignored with a warning naming it, and the lookup continues

#### Scenario: A candidate the finder cannot use is ignored with a warning

- **GIVEN** the nearest `.claude/.ical/config.yaml` is a directory, or a symbolic link whose target is missing or cannot be reached, or its `.ical` or `.claude` is a regular file, a symbolic link that leads nowhere, or a directory without search permission, and a farther config exists
- **WHEN** an event is created
- **THEN** the candidate is ignored with a warning naming it, and the lookup continues to the farther config

#### Scenario: A `.claude` without search permission is reported whatever it holds

- **GIVEN** the nearest `.claude` is a directory without search permission that holds nothing, and the user-level config exists
- **WHEN** an event is created
- **THEN** the candidate inside it is ignored with a warning naming it, since the finder cannot see that no `.ical` is there, and the lookup continues

#### Scenario: The user-level config is the fallback

- **GIVEN** no `.claude/.ical/config.yaml` exists from the working directory up to its boundary, and `~/.claude/.ical/config.yaml` exists
- **WHEN** an event is created
- **THEN** the user-level config is used

#### Scenario: No config anywhere

- **GIVEN** neither a project config nor `~/.claude/.ical/config.yaml` exists
- **WHEN** an event is created
- **THEN** the caller names the calendar as it does today, and no error is raised
