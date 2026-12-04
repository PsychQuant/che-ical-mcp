## MODIFIED Requirements

### Requirement: Interactive --setup presents TCC dialogs from a foreground app context

When `--setup` runs in an interactive session on a build with AppKit and SwiftUI, the binary SHALL run a foreground `NSApplication` (regular activation policy with a running main run loop) that presents the setup window of "Interactive --setup presents a window showing live Calendar and Reminders status", and SHALL issue Calendar and Reminders full-access requests only from that window's grant controls (see "The window grants access directly and surfaces the authorization target binary"), so that macOS EventKit can present its system permission dialogs. On such a build the binary SHALL NOT issue the interactive requests from a bare CLI async context, because on macOS 14+ the first such request returns denied without ever presenting a dialog. The interactive run SHALL end when its window is closed. Before the window opens, the binary SHALL print that the setup window is opening, that nothing is requested until a grant control is used, and that closing the window finishes the run; it SHALL NOT print the non-interactive path's opening lines on this path. Every build of this package has AppKit and SwiftUI (the package targets macOS only): on a build without them the source SHALL NOT compile, because the setup window's entry point is a compile-time error there, so no interactive run without the window exists (#621).

#### Scenario: The interactive run opens the setup window and requests nothing on its own

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session on a build with AppKit and SwiftUI
- **THEN** the binary runs as a foreground app and presents the setup window
- **AND** it issues no full-access request until the user activates a grant control in that window
- **AND** the run ends when the user closes the window

#### Scenario: The interactive run's opening lines describe the window

- **WHEN** a user runs `<binary> --setup` from Terminal in an interactive session
- **THEN** before the window opens the binary prints `CheICalMCP Setup — opening the setup window...` and a line saying that nothing is requested until a Grant button is clicked and that closing the window finishes
- **AND** it does not print the non-interactive path's opening lines, which say that the session is non-interactive and nothing is requested

#### Scenario: Framework error during a window request is sanitized

- **WHEN** an EventKit request issued from the window's grant control throws an error
- **THEN** the window shows that entity in an error state, whose text has passed through control-character sanitization, until the next re-check

#### Scenario: A build without AppKit or SwiftUI does not compile

- **GIVEN** the package's sources compiled where AppKit or SwiftUI cannot be imported
- **WHEN** the compiler reaches the setup window's entry point
- **THEN** it stops at a compile-time error that says the interactive `--setup` window needs AppKit and SwiftUI
- **AND** no binary with a headless interactive `--setup` path is produced

### Requirement: Non-interactive --setup reports status without blocking on a dialog

When `--setup` runs in a session detected as non-interactive, the binary SHALL report each entity's authorization status headlessly and exit, and SHALL NOT enter the foreground `NSApplication` run loop or attempt a request that would block waiting for a dialog that cannot appear. Non-interactive detection for `--setup` SHALL treat `CI=1` alone as still interactive (a person in Terminal may have `CI` exported), matching the established `--setup` detection policy. Before the status lines, the binary SHALL print that the session is non-interactive and nothing is requested, that no permission dialog can appear there, and how to grant access: run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and, in the setup window, use the grant control of an entity not yet determined; for an entity that is denied or write-only, the window's settings control only opens its System Settings pane, where access is switched on or upgraded to full access unless a policy restricts it. It SHALL NOT print that it is requesting permissions or that it triggers permission dialogs, because this path issues no request (#143, #625). After the status lines, for each entity that is not granted, the binary SHALL print what to do for its state: for one not yet determined, run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and use the grant control; for one denied or restricted, switch access on in its System Settings pane, which a policy restriction does not allow; for one write-only, upgrade its access to full access there. It SHALL refer to the app the grant belongs to through the `Authorization target:` or `WARNING:` line printed before the status lines instead of naming CheICalMCP (#625).

#### Scenario: Non-interactive session skips the would-block request

- **WHEN** `--setup` runs in a non-interactive session and Calendar access is not yet determined
- **THEN** the binary prints a warning that dialogs cannot appear here
- **AND** the binary prints a skipped status for the entity rather than blocking on a dialog
- **AND** the binary exits without entering the run loop

#### Scenario: The non-interactive run's opening lines say nothing is requested

- **WHEN** `--setup` runs in a non-interactive session
- **THEN** before the status lines the binary prints `CheICalMCP Setup — non-interactive session: reporting Calendar & Reminders access; nothing is requested.`
- **AND** then `(No permission dialog can appear here. To grant access, run this same binary with --setup from Terminal.app in this user's logged-in desktop session on the Mac; in the window that opens, click Grant for an entity not yet decided. For one that is denied or write-only, its Open System Settings button only opens the System Settings pane, where access is switched on or upgraded to full access (unless a policy restricts it).)`
- **AND** it prints no line saying that it is requesting permissions or that it triggers permission dialogs

#### Scenario: The non-interactive run says what to do for each entity not granted

- **WHEN** `--setup` runs in a non-interactive session, Calendar access is not yet determined and Reminders access is denied
- **THEN** after the status lines the binary prints `What to do (the grant belongs to the app named on the Authorization target or WARNING line above):`
- **AND** for Calendar, a line saying that nothing was requested and to run the same binary with `--setup` from Terminal.app in the user's logged-in desktop session and click Grant Calendar access in the window
- **AND** for Reminders, a line saying to switch access on for that app in System Settings → Privacy & Security → Reminders, which a policy restriction does not allow
- **AND** no line tells the user to enable CheICalMCP

#### Scenario: Already-granted entity reports without prompting

- **WHEN** `--setup` runs in a non-interactive session and an entity already has full access
- **THEN** the binary prints `<entity> access: ✓ already granted` for that entity and issues no request for it
