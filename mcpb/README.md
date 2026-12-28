# che-ical-mcp — `.mcpb` Installation Guide

> ## ✅ `.mcpb` on Claude Desktop — working end-to-end as of v1.14.0 (2026-07-03)
>
> Two separate Claude Desktop regressions previously broke this install path. **Both are now fixed** — install the latest `.mcpb` (below) and the read + write + tool-injection path works end-to-end.
>
> | Past symptom | Cause | Fixed in |
> |--------------|-------|----------|
> | Write tools returned `Calendar access denied` (reads still worked) on Desktop 1.6608.2+ | the hardened-runtime binary shipped **no** `com.apple.security.personal-information.*` entitlements, so macOS blocked the TCC re-prompt | **v1.11.0** ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)) |
> | The **entire** 29-tool server silently dropped from every conversation on Desktop 1.18286.0 | a literal `&` in the manifest `display_name` (`"macOS Calendar & Reminders"`) tripped Desktop's tool-injection layer — the handshake + `tools/list` completed but no tool was ever injected | **v1.14.0** ([#166](https://github.com/PsychQuant/che-ical-mcp/issues/166)) |
>
> Empirically confirmed on the previously-failing Desktop install 2026-07-03 (removing only the `&` flipped the server from dropped → injecting real EventKit data). Historical detail: [`#132`](https://github.com/PsychQuant/che-ical-mcp/issues/132) / [`#166`](https://github.com/PsychQuant/che-ical-mcp/issues/166) / upstream [`anthropics/claude-code#58239`](https://github.com/anthropics/claude-code/issues/58239). The Claude Code plugin path (`claude plugin install che-ical-mcp@psychquant-claude-plugins`) was unaffected throughout and remains an alternative.

---

This directory ships the Claude Desktop `.mcpb` bundle for che-ical-mcp (macOS Calendar & Reminders MCP server). The bundle contains a signed, notarized binary that runs as a local subprocess of Claude Desktop and accesses Calendar / Reminders via Apple's EventKit framework.

## Install

1. Download the latest `che-ical-mcp-<VERSION>.mcpb` from the [GitHub release page](https://github.com/PsychQuant/che-ical-mcp/releases/latest). On macOS 14, take the one of [v1.25.0](https://github.com/PsychQuant/che-ical-mcp/releases/tag/v1.25.0): later versions need macOS 15.
2. Open the `.mcpb` file. Claude Desktop will recognize it and prompt to install.
3. Restart Claude Desktop after installation.

The binary lives under `~/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP`.

## Post-install / Upgrade (TCC permissions)

**Why this is needed** (corrected #114; original cdhash framing was disproved by #108 Phase 1 smoke test): macOS Calendar / Reminders access is gated by TCC (Transparency, Consent & Control). TCC entries are keyed by a designated requirement (csreq) — for our notarized, Developer-ID-signed binary the csreq survives cdhash changes across releases, so a previously-granted permission keeps working on upgrade as long as the binary's signing identity stays stable. (Verified empirically: TCC grants for `~/bin/CheICalMCP` survived 5 consecutive binary swaps in #108 Phase 1.)

The silent-failure mode users hit pre-v1.9.0 was instead an in-process cache anti-pattern: `EventKitManager` used to short-circuit on actor-private `hasCalendarAccess` / `hasReminderAccess` booleans set on first successful access. If TCC state later changed (manual revoke in System Settings, fresh install in a parallel context, or any state shift outside the running process), the cached booleans stayed `true` and the next call returned a stale-grant `accessDenied` from EventKit — without re-prompting and without surfacing the underlying revocation. This violated Apple's documented "call `authorizationStatus(for:)` every time" pattern (TN3153 + `EKEventStore.authorizationStatus(for:)` API docs).

**v1.9.0 (#108 Phase 2) replaced the cache with a per-call `AuthorizationGate.ensureAccess(...)`** — every Calendar/Reminders operation now reads fresh TCC state via `EKEventStore.authorizationStatus(for:)` before the underlying call. Any subsequent state change surfaces as an immediate `accessDenied` with the appropriate `EventKitError.accessDenied` workaround text (SSH / launchd / interactive variants).

**First install**: ask Claude Desktop for something on a calendar, then for something in a reminder list. macOS can ask for each of the two at its first call: approve it. The steps below are for a call that is refused, whether or not macOS asked. An upgrade from v1.9.0 or later normally needs none of this: access given to an earlier version stays when both are signed with the same Developer ID, as the released ones are.

### Step 1 — name the installed binary

This bundle's binary is at one fixed place. Use that path, and no other `CheICalMCP` that a search may find: an older copy or the Claude Code plugin's binary has its own record.

```bash
ls "$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP"
```

If there is no such file, install the `.mcpb` again through Claude Desktop.

### Step 2 — read what the server printed

The tool's error or the server's log of one start can say which process is missing the access. How to read them: [section 3 of grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#3-reading-the-servers-stderr). When they do not tell, collect what section 2 of that file lists and report it. Go on with Step 3 only when section 3 sends you to section 4. A query of the TCC database does not replace this: it lists the records of every install and every host, and does not say which one macOS uses.

### Step 3 — run `--setup` from Terminal

> **Important**: run this from `Terminal.app` on the Mac itself, **not** over SSH.

```bash
"$HOME/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP" --setup
```

Terminal prints these two lines, then the line that section 4 of grant-attribution (linked below) is about:

```
CheICalMCP Setup — opening the setup window...
(Nothing is requested until a Grant button is clicked there. Before using the window, read the next line: https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access. Close the window to finish.)
```

A window titled **CheICalMCP — Calendar & Reminders Setup** opens. It lists Calendar and Reminders with their current status and shows the path of the binary that runs it, labelled `This binary:` ([#164](https://github.com/PsychQuant/che-ical-mcp/issues/164)). That path is the binary that runs, which is not always the one a grant is recorded for: the line in Terminal says that.

What to read in Terminal before pressing anything, and what to do for each row of the window: [section 4 of grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#4-giving-cheicalmcp-its-own-access). This archive does not contain that file; the link opens it on GitHub.

When both rows are granted, the window says **Both granted — Calendar & Reminders ready.** Close the window; that ends `--setup`.

### Step 4 — restart Claude Desktop

Quit Claude Desktop (Cmd+Q) and open it again: a running server does not decide again. If one of the two services still works, read the restart caution in [section 1 of grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#1-the-start-up-decision) first: a restart can stop it.

## Troubleshooting

### Dialog doesn't appear at all

TCC may hold a `denied` record that blocks the prompt ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154), [#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)). Since #671 the binary prints no switch to change for it; the reference linked under the next heading says what its output tells and what to collect.

**Last resort**, only on CheICalMCP v1.11.0 or later: `tccutil reset Calendar` (or `tccutil reset Reminders`) without a bundle id clears that permission for **every app** on the Mac, and command-line tools or hosts recorded by version number may not ask again. The user decides and runs it; an agent must not.

> Never `tccutil reset <service> com.checheng.CheICalMCP`: it fails with `OSStatus error -10814` for this bare binary, which has no LaunchServices registration (#357).

### Alt method — System Settings

Which grant macOS checks, and what to click or switch on: [grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md).

Restart Claude Desktop afterwards.

### Symptom: tool calls fail with `accessDenied` after upgrade

> **Corrected #114**: pre-v1.9.0 this section claimed cdhash invalidation was the cause. That hypothesis was disproved by #108 Phase 1 smoke (TCC grants survived 5 binary swaps because csreq is stable across cdhash for the same Developer-ID identity). The real silent-failure mode was the in-process `has*Access` cache anti-pattern, structurally fixed in v1.9.0 (#108 Phase 2): every Calendar/Reminders call now reads fresh TCC state instead of trusting a cached boolean.

If you see `accessDenied` after an upgrade on v1.9.0+, the access really is missing at that moment (changed in System Settings, a policy, a reset). Go through Steps 1 to 4; when the error does not say which process is missing it, Step 2 says what to collect. Stale-cache silent failures cannot happen with the per-call gate.

If you're on **v1.8.x or earlier** AND seeing this symptom, upgrading to v1.9.0+ is the structural fix; the manual Steps 1–4 remediation is a stopgap for that older release line. See [#108](https://github.com/PsychQuant/che-ical-mcp/issues/108) for the full root-cause analysis and the disproved-hypothesis audit trail.

### A second, unnamed entry (e.g. `2.1.202`) in the permission list

You may see an extra line in **System Settings → Privacy & Security → Calendar / Reminders** showing a bare version number (e.g. `2.1.202`) with a question-mark icon, next to `CheICalMCP`. It is not part of this `.mcpb`: it is the **Claude Code CLI's native binary** (`~/.local/share/claude/versions/<version>`), which macOS lists by its file name ([#168](https://github.com/PsychQuant/che-ical-mcp/issues/168)); the path changes with every Claude Code update ([#170](https://github.com/PsychQuant/che-ical-mcp/issues/170)).

Whether it matters for the server you use: 

Which grant macOS checks, and what to click or switch on: [grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md).

### Verifying the fix worked

After Step 4, or after another change that section 3 of the reference named and a restart, call the tool that failed once more, and only that one. When that call was already made after the change, do not make it again: a call that writes would write twice. The setup window's **Both granted** is a status, not a proof: a record can read as granted and still be refused at use ([#154](https://github.com/PsychQuant/che-ical-mcp/issues/154)). If the call is still refused, do not go through the steps again: collect what [section 2 of grant-attribution](https://github.com/PsychQuant/che-ical-mcp/blob/main/plugin/skills/troubleshoot-tcc/references/grant-attribution.md#2-what-the-printed-lines-cannot-tell-and-what-to-collect) lists and report it.

## See also

- [`PRIVACY.md`](PRIVACY.md) — what data this extension accesses and how
- [Repo README](../README.md) — full feature list, tool reference, development setup
- [Issue #108](https://github.com/PsychQuant/che-ical-mcp/issues/108) — RCA of the upgrade-time TCC behavior this guide addresses
