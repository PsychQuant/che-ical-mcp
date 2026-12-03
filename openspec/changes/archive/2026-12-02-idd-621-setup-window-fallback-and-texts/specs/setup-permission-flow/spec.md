## MODIFIED Requirements

### Requirement: Interactive --setup presents TCC dialogs from a foreground app context

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the binary SHALL run a foreground `NSApplication` (regular activation policy with a running main run loop) that presents the setup window of "Interactive --setup presents a window showing live Calendar and Reminders status", and SHALL issue Calendar and Reminders full-access requests only from that window's grant controls (see "The window grants access directly and surfaces the authorization target binary"), so that macOS EventKit can present its system permission dialogs. On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context, because on macOS 14+ the first such request returns denied without ever presenting a dialog. The interactive run SHALL end when its window is closed. Before the window opens, the binary SHALL print that the setup window is opening, that nothing is requested until a grant control is used, and that closing the window finishes the run; it SHALL NOT print the non-interactive path's `Requesting Calendar & Reminders permissions` line on this path. Every build of this package has AppKit and SwiftUI (the package targets macOS only): on a build without them the source SHALL NOT compile, because the setup window's entry point is a compile-time error there, so no interactive run without the window exists (#621).

#### Scenario: The interactive run opens the setup window and requests nothing on its own

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session on a build with AppKit and SwiftUI
- **THEN** the binary runs as a foreground app and presents the setup window
- **AND** it issues no full-access request until the user activates a grant control in that window
- **AND** the run ends when the user closes the window

#### Scenario: The interactive run's opening lines describe the window

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session
- **THEN** before the window opens the binary prints `CheICalMCP Setup — opening the setup window...` and a line saying that nothing is requested until a Grant button is clicked and that closing the window finishes
- **AND** it does not print `CheICalMCP Setup — Requesting Calendar & Reminders permissions...`, which only the non-interactive path prints

#### Scenario: Framework error during a window request is sanitized

- **WHEN** an EventKit request issued from the window's grant control throws an error
- **THEN** the window shows that entity in an error state, whose text has passed through control-character sanitization, until the next re-check

#### Scenario: A build without AppKit or SwiftUI does not compile

- **GIVEN** the package's sources compiled where AppKit or SwiftUI cannot be imported
- **WHEN** the compiler reaches the setup window's entry point
- **THEN** it stops at a compile-time error that says the interactive `--setup` window needs AppKit and SwiftUI
- **AND** no binary with a headless interactive `--setup` path is produced

### Requirement: The window grants access directly and surfaces the authorization target binary

The window SHALL provide, for each entity that is not granted, a control that requests full access directly (triggering the system permission dialog when status is not yet determined), and SHALL re-read the statuses when the request returns normally. The window SHALL display the resolved absolute path of the binary being authorized and SHALL provide an action to copy that path. For each entity whose status is denied, write-only or an error, the window SHALL provide in that entity's row a control that opens that entity's own System Settings privacy pane (Calendars for Calendar, Reminders for Reminders): the fallback path after a denial, where the request API no longer re-prompts. A granted or not-yet-determined entity's row SHALL have no such control. Whether System Settings opens the Reminders pane from its link has not been checked on a device (#622).

#### Scenario: Grant button triggers the system dialog

- **WHEN** the user activates the grant control for an entity whose status is not yet determined
- **THEN** the binary issues a full-access request for that entity, presenting the system permission dialog

#### Scenario: Window surfaces the resolved binary path

- **WHEN** the window is open
- **THEN** it displays the resolved absolute path of the running binary
- **AND** provides a control to copy that path

#### Scenario: A denied entity's row opens its own settings pane

- **WHEN** the window is open with Calendar granted and Reminders denied
- **THEN** the Reminders row has a control that opens the Reminders privacy pane of System Settings
- **AND** the Calendar row has no settings control
