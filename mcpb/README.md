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

1. Download the latest `che-ical-mcp-<VERSION>.mcpb` from the [GitHub release page](https://github.com/PsychQuant/che-ical-mcp/releases/latest).
2. Open the `.mcpb` file. Claude Desktop will recognize it and prompt to install.
3. Restart Claude Desktop after installation.

The binary lives under `~/Library/Application Support/Claude/Claude Extensions/local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP`.

## Post-install / Upgrade (TCC permissions)

**Why this is needed** (corrected #114; original cdhash framing was disproved by #108 Phase 1 smoke test): macOS Calendar / Reminders access is gated by TCC (Transparency, Consent & Control). TCC entries are keyed by a designated requirement (csreq) — for our notarized, Developer-ID-signed binary the csreq survives cdhash changes across releases, so a previously-granted permission keeps working on upgrade as long as the binary's signing identity stays stable. (Verified empirically: TCC grants for `~/bin/CheICalMCP` survived 5 consecutive binary swaps in #108 Phase 1.)

The silent-failure mode users hit pre-v1.9.0 was instead an in-process cache anti-pattern: `EventKitManager` used to short-circuit on actor-private `hasCalendarAccess` / `hasReminderAccess` booleans set on first successful access. If TCC state later changed (manual revoke in System Settings, fresh install in a parallel context, or any state shift outside the running process), the cached booleans stayed `true` and the next call returned a stale-grant `accessDenied` from EventKit — without re-prompting and without surfacing the underlying revocation. This violated Apple's documented "call `authorizationStatus(for:)` every time" pattern (TN3153 + `EKEventStore.authorizationStatus(for:)` API docs).

**v1.9.0 (#108 Phase 2) replaced the cache with a per-call `AuthorizationGate.ensureAccess(...)`** — every Calendar/Reminders operation now reads fresh TCC state via `EKEventStore.authorizationStatus(for:)` before the underlying call. Any subsequent state change surfaces as an immediate `accessDenied` with the appropriate `EventKitError.accessDenied` workaround text (SSH / launchd / interactive variants).

For **first install** on a machine that has never granted TCC to this binary, the steps below are still required — you'll see `notDetermined` from the diagnostic query and need to trigger the initial prompt via Terminal. Subsequent upgrades from v1.9.0+ generally don't need re-running `--setup` unless the system surfaces `denied` (manual revoke or framework-layer reset). The che-ical-mcp startup banner (#122) prints current TCC state on every spawn so you can verify without manual SQL, and since v1.14.0 (#155) it also flags a `csreq` mismatch — the specific silent-denial class where a TCC row pins a signature the running binary no longer satisfies.

### Step 1 — verify current TCC state

```bash
sqlite3 ~/Library/Application\ Support/com.apple.TCC/TCC.db \
  "SELECT service, client, auth_value, datetime(last_modified,'unixepoch','localtime') FROM access WHERE client LIKE '%CheICalMCP%'"
```

Interpret the result:

| `auth_value` | Meaning | Action |
|---|---|---|
| `2` | Granted | No action needed — calendar tools should work. If they don't, the v1.9.0 per-call gate (#108 Phase 2) will surface the underlying reason as an explicit `accessDenied` error in tool output rather than silently masking it. |
| `0` | Denied | See [Dialog doesn't appear at all](#dialog-doesnt-appear-at-all) below. |
| _(empty / no row)_ | Never asked | Proceed to Step 2 to trigger the dialog. |

### Step 2 — locate the installed binary

```bash
find ~/Library/Application\ Support/Claude -name CheICalMCP 2>/dev/null
```

This should print one path under `local.mcpb.che-cheng.che-ical-mcp/server/CheICalMCP`. Copy that path for Step 3.

If `find` returns nothing, the bundle hasn't been installed correctly — re-do the `.mcpb` install via Claude Desktop.

### Step 3 — run `--setup` from Terminal

> **Important**: Run this from `Terminal.app` directly, **not** over SSH. macOS TCC cannot show dialogs in SSH sessions.

```bash
BINARY=$(find ~/Library/Application\ Support/Claude -name CheICalMCP 2>/dev/null | head -1)
"$BINARY" --setup
```

Terminal prints these two lines, then a line naming the process macOS records the grant for: `Authorization target: …`, or a `WARNING:` line when the grant will be recorded for another app:

```
CheICalMCP Setup — opening the setup window...
(Nothing is requested until you click a Grant button there; macOS shows its permission dialog for a row that is not yet determined, and a denied row gets none and has its own Open System Settings button. Close the window to finish.)
```

A window titled **CheICalMCP — Calendar & Reminders Setup** opens. It lists Calendar and Reminders with their current status and shows the path of the binary being authorized ([#164](https://github.com/PsychQuant/che-ical-mcp/issues/164)).

1. Click **Grant Calendar access**. macOS shows its permission dialog; click **Allow**. Do the same with **Grant Reminders access**. A row that is already granted has no Grant button.
2. A row that shows denied, write-only or an error has its own **Open System Settings** button, which opens that entity's pane in System Settings → Privacy & Security; switch CheICalMCP on there ([#622](https://github.com/PsychQuant/che-ical-mcp/issues/622)). macOS does not show the dialog again after a denial.
3. When both rows are granted, the window says **Both granted — Calendar & Reminders ready.** Close the window; that ends `--setup`.

### Step 4 — restart Claude Desktop

Quit and reopen Claude Desktop. Calendar tool calls should now succeed.

## Troubleshooting

### Dialog doesn't appear at all

TCC may have a stale `denied` record blocking the new prompt. Switch CheICalMCP on, or off and on, in System Settings → Privacy & Security → Calendar / Reminders ([#382](https://github.com/PsychQuant/che-ical-mcp/issues/382)). Then re-run Step 3.

**Last resort**, only on CheICalMCP v1.11.0 or later: `tccutil reset Calendar` (or `tccutil reset Reminders`) without a bundle id clears that permission for **every app** on the Mac, and command-line tools or hosts recorded by version number may not ask again. The user decides and runs it; an agent must not.

> Never `tccutil reset <service> com.checheng.CheICalMCP`: it fails with `OSStatus error -10814` for this bare binary, which has no LaunchServices registration (#357).

### Alt method — manually toggle in System Settings

If `--setup` keeps failing, you can grant access manually:

1. Open **System Settings → Privacy & Security → Calendar**
2. Look for **CheICalMCP** in the list; toggle it on. If it's not listed, run `"$BINARY" --setup` (Step 3) and click that entity's Grant button in the setup window (**Grant Calendar access** here, **Grant Reminders access** in the Reminders pane): a request is what macOS needs before it lists an app in this pane, and opening the window alone sends none (read from the code; not checked on a device). Find the line that starts with `Authorization target:` or `WARNING: macOS will record this grant for` (lines on stderr may come before it). `Authorization target: CheICalMCP …` means the grant is CheICalMCP's. The `WARNING:` line means it goes to the app named there; it lists the possible causes without saying which: `CHE_ICAL_MCP_NO_DISCLAIM` set or `CHE_ICAL_MCP_DISCLAIMED` inherited (unset both and run `--setup` again), or a failed re-exec, which also writes a `could not re-exec` line to stderr and which unsetting them does not change. If that app already has full access to both Calendar and Reminders, both rows show granted and there is nothing to click.
3. Repeat for **Privacy & Security → Reminders**.
4. Restart Claude Desktop.

### Symptom: tool calls fail with `accessDenied` after upgrade

> **Corrected #114**: pre-v1.9.0 this section claimed cdhash invalidation was the cause. That hypothesis was disproved by #108 Phase 1 smoke (TCC grants survived 5 binary swaps because csreq is stable across cdhash for the same Developer-ID identity). The real silent-failure mode was the in-process `has*Access` cache anti-pattern, structurally fixed in v1.9.0 (#108 Phase 2): every Calendar/Reminders call now reads fresh TCC state instead of trusting a cached boolean.

If you see `accessDenied` after upgrade on v1.9.0+, the underlying TCC state actually IS denied (System Settings toggle, framework-layer reset, etc.). Run the Step 1 SQL query to confirm `auth_value` — if `0`, follow [Dialog doesn't appear at all](#dialog-doesnt-appear-at-all). Stale-cache silent failures cannot happen with the per-call gate.

If you're on **v1.8.x or earlier** AND seeing this symptom, upgrading to v1.9.0+ is the structural fix; the manual Steps 1–4 remediation is a stopgap for that older release line. See [#108](https://github.com/PsychQuant/che-ical-mcp/issues/108) for the full root-cause analysis and the disproved-hypothesis audit trail.

### A second, unnamed entry (e.g. `2.1.202`) in the permission list

You may see an extra entry in **System Settings → Privacy & Security → Calendar / Reminders** showing a bare version-number string (e.g. `2.1.202`) with a question-mark icon, next to `CheICalMCP`. That is **not** part of this `.mcpb` — it's the **Claude Code CLI's native binary** (`~/.local/share/claude/versions/<version>`), which macOS TCC lists as the *responsible process* for calendar access made from Claude Code sessions ([#168](https://github.com/PsychQuant/che-ical-mcp/issues/168)).

- **Claude Desktop users**: this entry is irrelevant to the `.mcpb`. Desktop launches MCP servers through its `Helpers/disclaimer`, which makes the `.mcpb` binary its own TCC client — the `CheICalMCP` entry alone is what matters here.
- **If you also use Claude Code**: from v1.23.0 the plugin install uses that version-number entry only while it has full Calendar and Reminders access, or while a policy restricts it ([#367](https://github.com/PsychQuant/che-ical-mcp/issues/367)); otherwise it re-execs as its own responsible process ([#343](https://github.com/PsychQuant/che-ical-mcp/issues/343)) and the grant is CheICalMCP's own (allow its prompt once, or run `CheICalMCP --setup` in the foreground; once allowed, any process that runs this binary from a context without full access of its own, `--cli` included and a host you denied included, though not a host a policy restricts, uses it without a separate consent; `CHE_ICAL_MCP_NO_DISCLAIM=1` only affects the environment that sets it). On v1.21.0 and earlier or with `CHE_ICAL_MCP_NO_DISCLAIM=1`, keep it toggled ON too, and note it can go stale after Claude Code updates (the versioned path rotates, [#170](https://github.com/PsychQuant/che-ical-mcp/issues/170)). Full two-layer walkthrough: the `troubleshoot-tcc` skill in the plugin.

### Verifying the fix worked

After Step 4, run the Step 1 SQL query again. You should now see two rows with `auth_value=2` and a recent `last_modified` timestamp matching today's date. If the timestamp didn't update, Step 3 didn't actually trigger the prompt — follow [Dialog doesn't appear at all](#dialog-doesnt-appear-at-all) and retry.

## See also

- [`PRIVACY.md`](PRIVACY.md) — what data this extension accesses and how
- [Repo README](../README.md) — full feature list, tool reference, development setup
- [Issue #108](https://github.com/PsychQuant/che-ical-mcp/issues/108) — RCA of the upgrade-time TCC behavior this guide addresses
