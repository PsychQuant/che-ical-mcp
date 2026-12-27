#!/bin/bash
# Multi-day guard (#743). PreToolUse hook for create_event, create_events_batch and update_event: refuses a
# period of days that is about to be written as a timed event, and tells Claude how to send it as an all-day
# event. All logic is in multi_day_guard.py; without a working python3 the hook does nothing.
# A refusal is one JSON object on stdout with exit 0. Every failure is silent and exits 0, so a broken hook
# never blocks a call (exit 2 would).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
py="$(command -v python3 2>/dev/null)" || exit 0
# /usr/bin/python3 is a stub that opens the Command Line Tools installer when they are missing;
# `xcode-select -p` answers without a dialog, so the stub is never run (as in itinerary-reminder.sh).
if [ "$py" = /usr/bin/python3 ] && ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
  exit 0
fi
# exec: a timeout that ends the hook ends python too. -c loads the module inside a catch-all and always exits 0:
# a file python cannot open would make it exit 2 by itself. A failed exec exits 126 or 127, which does not block.
exec "$py" -I -c '
import runpy, sys
try:
    runpy.run_path(sys.argv[1], run_name="__main__")
except BaseException:
    pass
sys.exit(0)
' "$here/multi_day_guard.py" 2>/dev/null
